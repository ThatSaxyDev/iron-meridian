part of 'operation.dart';

const interceptorWindup = 1.9;
const _lockRange = 248.0;
const _releaseRange = 81.0;
const _flightTurnRate = 1.55;
const _flightTurnAcceleration = 4.1;
const _interceptorAirSpeedScale = 1.45;

enum _PassPhase { approach, flyThrough, bank }

class _RearBurst {
  _RearBurst(this.gun, this.damage);

  static const shots = 5;
  static const interval = .075;
  final Tower? gun;
  final int damage;
  int fired = 0;
  double next = 0;
}

class _InterceptorFlight {
  _InterceptorFlight(this.id, {double? scoutHeading})
    : scoutHeading = scoutHeading ?? 0 {
    if (scoutHeading != null) scoutRemaining = scoutDuration;
  }

  final int id;
  final double scoutHeading;
  double get scoutDuration => 6 + 2.5 * ((id * 547) % 997) / 997;
  double scoutRemaining = 0;
  _RearBurst? burst;
  _PassPhase phase = _PassPhase.approach;
  int pass = 0;
  double turnSpeed = 0;
  double speedScale = 1;
  double remaining = 0;
  double exitHeading = 0;
  double bankHeading = 0;
  double evasionRemaining = 0;
  double evasionHeading = 0;
  bool evaded = false;

  // Stable per pass. A replay follows the same route, while successive
  // contacts and passes use different sides, offsets and extension lengths.
  double get variation => ((id * 547 + pass * 233) % 997) / 997;
  double get side => variation < .5 ? -1 : 1;

  void extend(double heading) {
    phase = _PassPhase.flyThrough;
    exitHeading = heading;
    remaining = 2.55 + .85 * variation;
  }

  void bank(double heading) {
    phase = _PassPhase.bank;
    bankHeading = heading + side * (2.3 + .57 * variation);
  }
}

extension _InterceptorEngagement on Operation {
  bool get _interceptorLockInProgress => contacts.any(
    (unit) =>
        unit.alive &&
        unit.fliesAttackPass &&
        unit.demolitionTarget == null &&
        unit.windup > 0,
  );

  double _aircraftSpeedScale(Bogey unit) =>
      unit.type == Contact.interceptor ? _interceptorAirSpeedScale : 1;

  double _aircraftLockRange(double pace, double airSpeedScale) =>
      _lockRange + (pace - pace / airSpeedScale) * interceptorWindup;

  void _flyInterceptor(Bogey unit, double dt) {
    final flight = unit._flight ??= _InterceptorFlight(unit.id);
    final at = unit.at;
    final yaw = unit.pursuitHeading;
    final forward = Offset.fromDirection(yaw);
    final throttle = switch (flight.phase) {
      _PassPhase.approach => 1.18,
      _PassPhase.flyThrough => 1.48,
      _PassPhase.bank => 1.08,
    };
    flight.speedScale += (throttle - flight.speedScale).clamp(
      -.55 * dt,
      .55 * dt,
    );
    final airSpeedScale = _aircraftSpeedScale(unit);
    final pace =
        unit.type.speed * flight.speedScale * unit.driveFactor * airSpeedScale;
    final lockRange = _aircraftLockRange(pace, airSpeedScale);
    final target = pursuitTarget(unit);
    final delta = target - at;
    final range = delta.distance;
    unit.reload = math.max(0, unit.reload - dt);

    if (docked) {
      _flyToTerminal(unit, flight, pace, dt);
      return;
    }

    double desired;
    final error = Tower._shortAngle(delta.direction - yaw).abs();
    switch (flight.phase) {
      case _PassPhase.approach:
        if (!unit.disabled &&
            unit.tetherRemaining == 0 &&
            unit.windup == 0 &&
            !flight.evaded &&
            flight.variation < .72) {
          _checkInterceptorEvasion(unit, flight, forward, pace);
        }
        if (flight.evasionRemaining > 0 &&
            !unit.disabled &&
            unit.tetherRemaining == 0) {
          flight.evasionRemaining = math.max(0, flight.evasionRemaining - dt);
          desired = flight.evasionHeading;
          break;
        }
        flight.evasionRemaining = 0;
        final lead = (range / pace).clamp(0.0, 2.7);
        final (point, heading) = _trainPose(
          math.min(
            berthEnd,
            distance - Operation.coachOffsets.first + speed * lead,
          ),
        );
        final flyPast =
            point +
            Offset.fromDirection(
              heading + math.pi / 2,
              flight.side * (10 + 23 * flight.variation),
            );
        desired = (flyPast - at).direction;
        if (unit.windup > 0) {
          unit.windup = math.min(interceptorWindup, unit.windup + dt);
        } else if (unit.reload == 0 &&
            range <= lockRange &&
            error <= .65 &&
            elapsed >= _nextInterceptorLock &&
            !_interceptorLockInProgress) {
          unit.windup = dt;
        }
        if (unit.windup >= interceptorWindup &&
            range <= _releaseRange &&
            error <= .47) {
          final damage = mission.usesSaltlandTerrain
              ? (unit.disabled ? 8 : unit.type.breach)
              : (unit.disabled ? 2 : 4);
          _hitTrain(
            damage,
            0,
            at,
            slowFor: mission.usesSaltlandTerrain ? .55 : 0,
          );
          _nextInterceptorLock = elapsed + 2.4;
          unit.reload = mission.usesSaltlandTerrain
              ? (unit.disabled ? 5.6 : 3.7)
              : (unit.disabled ? 11.0 : 7.0);
          unit.windup = 0;
          flight.extend(yaw);
          desired = yaw;
        } else if (range > lockRange + 48) {
          // Release the run if the train moved out of the pass entirely.
          unit.windup = 0;
        } else if (range <= 70 && error > math.pi * .57) {
          // An approach can miss. Keep flying and set up another pass.
          unit.windup = 0;
          flight.extend(yaw);
          desired = yaw;
        }
      case _PassPhase.flyThrough:
        flight.remaining -= dt;
        desired = flight.exitHeading;
        if (flight.remaining <= 0) flight.bank(yaw);
      case _PassPhase.bank:
        desired = flight.bankHeading;
        if (Tower._shortAngle(desired - yaw).abs() < .16) {
          flight.pass++;
          flight.evaded = false;
          flight.phase = _PassPhase.approach;
        }
    }

    _steerAircraft(unit, flight, desired, pace, dt);
  }

  void _steerAircraft(
    Bogey unit,
    _InterceptorFlight flight,
    double desired,
    double pace,
    double dt, {
    bool terminalApproach = false,
  }) {
    final at = unit.at;
    final yaw = unit.pursuitHeading;
    final forward = Offset.fromDirection(yaw);
    // Room for the bank before the chart edge. The same steering limits
    // apply at the boundary as on an ordinary approach.
    final inner = mission.chart.deflate(65);
    final projected = at + forward * (58 * _aircraftSpeedScale(unit));
    if (!terminalApproach && !mission.chart.deflate(10).contains(projected)) {
      final safe = Offset(
        projected.dx.clamp(inner.left, inner.right),
        projected.dy.clamp(inner.top, inner.bottom),
      );
      desired = (safe - at).direction;
      if (flight.phase == _PassPhase.flyThrough) flight.bank(yaw);
    } else if (!terminalApproach &&
        !unit.evading &&
        !unit.strafing &&
        unit.windup == 0 &&
        _airborneContacts.length > 1) {
      desired += _aircraftSpacing(unit, at, forward);
    }

    final difference = Tower._shortAngle(desired - yaw);
    final turnRate = unit.evading ? 2.35 : _flightTurnRate;
    final turn = (difference * 3.5).clamp(-turnRate, turnRate);
    final acceleration = (unit.evading ? 6.6 : _flightTurnAcceleration) * dt;
    flight.turnSpeed += (turn - flight.turnSpeed).clamp(
      -acceleration,
      acceleration,
    );
    final nextYaw = Tower._shortAngle(yaw + flight.turnSpeed * dt);
    final next = at + Offset.fromDirection(nextYaw, pace * dt);
    unit.pursuit = next;
    unit.pursuitHeading = nextYaw;
    unit.motionSpeed = pace;
  }

  double _aircraftSpacing(Bogey unit, Offset at, Offset forward) {
    var closest = double.infinity;
    var turn = 0.0;
    for (final other in _airborneContacts) {
      if (identical(unit, other) || !other.alive) continue;
      final delta = other.at - at;
      final distanceSquared = delta.distanceSquared;
      final clearance = unit.type.radius + other.type.radius + 10;
      final notice = clearance + 32;
      if (distanceSquared >= closest || distanceSquared >= notice * notice) {
        continue;
      }
      final ahead = delta.dx * forward.dx + delta.dy * forward.dy;
      // The following aircraft gives way before it catches the leader.
      if (ahead < 0 && distanceSquared > clearance * clearance) continue;
      final lateral = forward.dx * delta.dy - forward.dy * delta.dx;
      final side = lateral.abs() > 2
          ? (lateral > 0 ? -1 : 1)
          : _aircraftPassingSide(unit, other);
      final strength = ((notice - math.sqrt(distanceSquared)) / 32).clamp(
        0.0,
        1.0,
      );
      closest = distanceSquared;
      turn = side * .85 * strength;
    }
    return turn;
  }

  int _aircraftPassingSide(Bogey unit, Bogey other) {
    final angle = Tower._shortAngle(other.pursuitHeading - unit.pursuitHeading)
        .abs();
    // Opposing aircraft both bank right. Aircraft on the same course diverge.
    return angle > math.pi / 2 || unit.id > other.id ? 1 : -1;
  }

  void _flyToTerminal(
    Bogey unit,
    _InterceptorFlight flight,
    double pace,
    double dt,
  ) {
    flight.evasionRemaining = 0;
    if (flight.burst != null) _endRearBurst(unit, flight);
    unit.demolitionTarget = null;
    unit.windup = 0;
    final delta = mission.exit - unit.at;
    final range = delta.distance;
    if (range <= 15) {
      _breachGate(unit);
      return;
    }

    // Slow into the turn so a close or poorly aligned aircraft can't orbit
    // indefinitely. The final approach may use the airspace at the chart edge.
    _steerAircraft(
      unit,
      flight,
      delta.direction,
      math.min(pace, range * .85),
      dt,
      terminalApproach: true,
    );
  }

  void _flyRearScout(Bogey unit, double dt) {
    final flight = unit._flight ??= _InterceptorFlight(
      unit.id,
      scoutHeading: unit.pursuitHeading,
    );
    final at = unit.at;
    final yaw = unit.pursuitHeading;
    final trainAt = coachPose(1).$1;
    final trainRange = (trainAt - at).distance;
    final throttle = switch (flight.phase) {
      _PassPhase.flyThrough => 1.88,
      _PassPhase.bank => 1.34,
      _PassPhase.approach when unit.windup > 0 => 1.06,
      _PassPhase.approach when unit.demolitionTarget != null => 1.22,
      _PassPhase.approach when unit.scouting => 1.58,
      _PassPhase.approach when trainRange > 270 => 1.90,
      _PassPhase.approach => 1.35,
    };
    // Come off the throttle to line up a strafe, then accelerate out.
    final jetBoost = unit.windup > 0 || flight.burst != null
        ? 1.0
        : _aircraftSpeedScale(unit);
    flight.speedScale += (throttle * jetBoost - flight.speedScale).clamp(
      -1.15 * dt,
      .75 * dt,
    );
    final pace = unit.type.speed * flight.speedScale * unit.driveFactor;
    unit.reload = math.max(0, unit.reload - dt);
    if (docked) {
      _flyToTerminal(unit, flight, pace, dt);
      return;
    }

    if (unit.scouting) {
      flight.scoutRemaining = math.max(0, flight.scoutRemaining - dt);
      if (!unit.scouting && unit.demolitionTarget == null) {
        _notify('Rear scout turning toward the train', null, at);
      }
    }
    double desired;
    switch (flight.phase) {
      case _PassPhase.approach:
        desired = _rearApproach(unit, flight, trainAt, pace, dt);
      case _PassPhase.flyThrough:
        desired = flight.exitHeading;
        flight.remaining -= dt;
        if (flight.remaining <= 0) flight.bank(yaw);
      case _PassPhase.bank:
        desired = flight.bankHeading;
        if (Tower._shortAngle(desired - yaw).abs() < .16) {
          flight.pass++;
          flight.phase = _PassPhase.approach;
        }
    }
    _fireRearBurst(unit, flight, dt);
    _steerAircraft(unit, flight, desired, pace, dt);
  }

  void _fireRearBurst(Bogey unit, _InterceptorFlight flight, double dt) {
    final burst = flight.burst;
    if (burst == null) return;
    final gun = burst.gun;
    final target = gun?.at ?? coachPose(1).$1;
    final delta = target - unit.at;
    if (unit.tetherRemaining > 0 ||
        gun != null && (unit.disabled || !identical(towers[gun.pad], gun)) ||
        delta.distanceSquared > 150 * 150 ||
        Tower._shortAngle(delta.direction - unit.pursuitHeading).abs() > .82) {
      _endRearBurst(unit, flight);
      return;
    }
    burst.next -= dt;
    while (burst.next <= 0 && burst.fired < _RearBurst.shots) {
      final index = burst.fired++;
      burst.next += _RearBurst.interval;
      final damage =
          ((index + 1) * burst.damage / _RearBurst.shots).ceil() -
          (index * burst.damage / _RearBurst.shots).ceil();
      final spread = index.isEven ? 1.0 : -1.0;
      final lateral = Offset.fromDirection(delta.direction + math.pi / 2);
      final muzzle = unit.at + Offset.fromDirection(unit.pursuitHeading, 10);
      _emit(
        Cue.rearStrafe,
        target + lateral * spread * (damage == 0 ? 10 : 2),
        from: muzzle,
      );
      if (damage == 0) continue;
      if (gun != null) {
        if (_hitPad(gun, damage, muzzle, tracer: false)) {
          _endRearBurst(unit, flight);
          return;
        }
      } else {
        _hitTrain(
          damage,
          1,
          muzzle,
          slowFor: index == 0 ? .55 : 0,
          tracer: false,
        );
      }
    }
    if (burst.fired == _RearBurst.shots) _endRearBurst(unit, flight);
  }

  void _endRearBurst(Bogey unit, _InterceptorFlight flight) {
    flight.burst = null;
    unit.demolitionTarget = null;
  }

  double _rearApproach(
    Bogey unit,
    _InterceptorFlight flight,
    Offset trainAt,
    double pace,
    double dt,
  ) {
    final at = unit.at;
    final yaw = unit.pursuitHeading;
    final canStrafe = !unit.disabled && unit.tetherRemaining == 0;
    var gun = unit.demolitionTarget;
    if (gun != null &&
        (!canStrafe ||
            !identical(towers[gun.pad], gun) ||
            gun.recovering ||
            (gun.at - at).distanceSquared > 330 * 330 ||
            (!unit.scouting && unit.windup == 0))) {
      gun = null;
      unit.windup = 0;
    }
    if (gun == null && flight.scoutRemaining > interceptorWindup && canStrafe) {
      var best = double.infinity;
      for (final tower in towers.values) {
        if (tower.recovering || tower.assembling) continue;
        final delta = tower.at - at;
        final distance = delta.distanceSquared;
        if (distance > 280 * 280 || distance < 65 * 65) continue;
        final angle = Tower._shortAngle(delta.direction - yaw).abs();
        if (angle > 1.38) continue;
        final score =
            math.sqrt(distance) + angle * 75 - (tower.refitting ? 18 : 0);
        if (score >= best) continue;
        gun = tower;
        best = score;
      }
      if (gun != null) {
        _notify('Rear scout lining up on a gun', Cue.intercept, gun.at);
      }
    }
    unit.demolitionTarget = gun;

    if (gun == null && unit.scouting) {
      final sweep = 1 - flight.scoutRemaining / flight.scoutDuration;
      final side = unit.lane == Lane.upper ? -1 : 1;
      // Sweep along the cleared district, then curve back across it. Keeping
      // the course tied to the entry heading avoids circling the spawn point.
      final bend =
          (1.12 + .42 * flight.variation) * math.sin(math.pi * sweep).abs();
      return flight.scoutHeading + side * bend;
    }

    final target = gun?.at ?? trainAt;
    final delta = target - at;
    final range = delta.distance;
    final error = Tower._shortAngle(delta.direction - yaw).abs();
    final aim = gun != null ? target : _rearFlyPast(flight, range, pace);
    final lockRange = _aircraftLockRange(pace, _aircraftSpeedScale(unit));
    if (unit.tetherRemaining > 0) {
      unit.windup = 0;
    } else if (unit.windup > 0) {
      unit.windup = math.min(interceptorWindup, unit.windup + dt);
    } else if (unit.reload == 0 &&
        range <= lockRange &&
        error <= .65 &&
        (gun != null ||
            elapsed >= _nextInterceptorLock && !_interceptorLockInProgress)) {
      unit.windup = dt;
    }
    if (unit.windup >= interceptorWindup &&
        range <= _releaseRange &&
        error <= .47) {
      final damage = unit.type == Contact.scout ? 2 : 6;
      if (gun != null) {
        flight.burst = _RearBurst(gun, unit.type == Contact.scout ? 9 : 14);
        flight.scoutRemaining = 0;
      } else {
        flight.burst = _RearBurst(
          null,
          unit.disabled ? (damage / 2).ceil() : damage,
        );
        _nextInterceptorLock = elapsed + 3.4;
      }
      unit.reload = unit.disabled ? 15 : 11;
      unit.windup = 0;
      flight.extend(yaw);
      return yaw;
    }
    if (range > lockRange + 48) unit.windup = 0;
    if (range <= 70 && error > math.pi * .57) {
      unit.windup = 0;
      unit.demolitionTarget = null;
      flight.extend(yaw);
      return yaw;
    }
    return (aim - at).direction;
  }

  Offset _rearFlyPast(_InterceptorFlight flight, double range, double pace) {
    final lead = (range / pace).clamp(0.0, 2.7);
    final (target, heading) = _trainPose(
      math.min(berthEnd, distance - Operation.coachOffsets.last + speed * lead),
    );
    return target +
        Offset.fromDirection(
          heading + math.pi / 2,
          flight.side * (12 + 20 * flight.variation),
        );
  }

  void _checkInterceptorEvasion(
    Bogey unit,
    _InterceptorFlight flight,
    Offset forward,
    double pace,
  ) {
    final at = unit.at;
    final lateral = Offset(-forward.dy, forward.dx);
    for (final round in rounds) {
      if (round.gun != Gun.mortar) continue;
      final untilImpact = round.duration - round.time;
      if (untilImpact < .30 || untilImpact > .76) continue;
      final projected = at + forward * (pace * untilImpact);
      final radius = mortarBlastRadius(round.mark) + unit.type.radius;
      if ((projected - round.endpoint).distanceSquared > radius * radius) {
        continue;
      }
      final delta = round.endpoint - at;
      final flank = delta.dx * lateral.dx + delta.dy * lateral.dy;
      final side = flank.abs() < 4 ? flight.side : (flank > 0 ? -1 : 1);
      flight.evaded = true;
      flight.evasionHeading = unit.pursuitHeading + side * 1.38;
      flight.evasionRemaining = .68 + .12 * flight.variation;
      return;
    }
  }
}
