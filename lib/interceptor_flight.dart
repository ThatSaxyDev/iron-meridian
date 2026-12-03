part of 'operation.dart';

const interceptorWindup = 1.9;
const _lockRange = 248.0;
const _releaseRange = 81.0;
const _flightTurnRate = 1.55;
const _flightTurnAcceleration = 4.1;

enum _PassPhase { approach, flyThrough, bank }

class _InterceptorFlight {
  _InterceptorFlight(this.id);

  final int id;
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
    (unit) => unit.alive && unit.fliesAttackPass && unit.windup > 0,
  );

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
    final pace = unit.type.speed * flight.speedScale * unit.driveFactor;
    final target = pursuitTarget(unit);
    final delta = target - at;
    final range = delta.distance;
    unit.reload = math.max(0, unit.reload - dt);

    double desired;
    if (docked) {
      flight.evasionRemaining = 0;
      unit.windup = 0;
      if (range <= 15) {
        _breachGate(unit);
        return;
      }
      desired = delta.direction;
    } else {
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
              range <= _lockRange &&
              error <= .65 &&
              elapsed >= _nextInterceptorLock &&
              !_interceptorLockInProgress) {
            unit.windup = dt;
          }
          if (unit.windup >= interceptorWindup &&
              range <= _releaseRange &&
              error <= .47) {
            final damage = mission == saltland
                ? (unit.disabled ? 8 : unit.type.breach)
                : (unit.disabled ? 2 : 4);
            _hitTrain(damage, 0, at, slowFor: mission == saltland ? .55 : 0);
            _nextInterceptorLock = elapsed + 2.4;
            unit.reload = mission == saltland
                ? (unit.disabled ? 5.6 : 3.7)
                : (unit.disabled ? 11.0 : 7.0);
            unit.windup = 0;
            flight.extend(yaw);
            desired = yaw;
          } else if (range > _lockRange + 48) {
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
    }

    // Room for the bank before the chart edge. The same steering limits
    // apply at the boundary as on an ordinary approach.
    final inner = mission.chart.deflate(65);
    final projected = at + forward * 58;
    if (!mission.chart.deflate(10).contains(projected)) {
      final safe = Offset(
        projected.dx.clamp(inner.left, inner.right),
        projected.dy.clamp(inner.top, inner.bottom),
      );
      desired = (safe - at).direction;
      if (flight.phase == _PassPhase.flyThrough) flight.bank(yaw);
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
