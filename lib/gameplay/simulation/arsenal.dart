part of 'operation.dart';

const _flechetteSpeed = 620.0;
const _phalanxSpeed = 690.0;
const _phalanxHitsToMaxWear = 16;
const _phalanxFireAngle = .055;
const shieldRadius = 88.0;
const repairRadius = 76.0;

double rocketBlastRadius(int mark) => 34 + 3 * _refitSteps(mark);

extension ArsenalCombat on Operation {
  bool isScreening(Bogey unit) =>
      unit.type == Contact.ward &&
      unit.alive &&
      !unit.disabled &&
      unit.suppressed == 0 &&
      unit.tetherRemaining == 0;

  Bogey? _screenFor(Bogey enemy, Gun gun) {
    if (enemy.type == Contact.ward ||
        gun == Gun.lance ||
        gun == Gun.tether ||
        gun == Gun.arc) {
      return null;
    }
    Bogey? guardian;
    var closest = shieldRadius * shieldRadius;
    for (final unit in contacts) {
      if (!isScreening(unit)) continue;
      final distance = (unit.at - enemy.at).distanceSquared;
      if (distance > closest) continue;
      guardian = unit;
      closest = distance;
    }
    return guardian;
  }

  void _repairAlly(Bogey tender, double dt) {
    tender.repairDelay = math.max(0, tender.repairDelay - dt);
    if (tender.disabled ||
        tender.tetherRemaining > 0 ||
        tender.repairReserve <= 0 ||
        tender.repairDelay > 0) {
      return;
    }
    Bogey? ally;
    var lowest = 1.0;
    for (final unit in contacts) {
      if (!unit.alive ||
          unit.type == Contact.tender ||
          unit.hullFraction >= lowest ||
          (unit.at - tender.at).distanceSquared > repairRadius * repairRadius) {
        continue;
      }
      ally = unit;
      lowest = unit.hullFraction;
    }
    if (ally == null) return;
    final repaired = math.min(
      math.min(4.0, tender.repairReserve),
      ally.maxHp - ally.hp,
    );
    ally.hp += repaired;
    tender.repairReserve -= repaired;
    tender.repairDelay = 1.15;
    _emit(Cue.repairLink, ally.at, from: tender.at, value: repaired.ceil());
  }

  void _pressureDrive(Bogey enemy, Offset origin, {double pressure = 1}) {
    if (!enemy.alive || enemy.disabled || enemy.driveRecovery > 0) return;
    enemy.driveStress += pressure;
    if (enemy.driveStress < 3.2) return;
    enemy.driveStress = 0;
    enemy.driveStagger = .62;
    enemy.driveRecovery = 2.4;
    _emit(Cue.hit, enemy.drivePoint, from: origin, heavy: true);
  }

  void _latchTether(Round round, Bogey enemy) {
    final owner = round.mount;
    if (owner != null &&
        (!identical(towers[owner.pad], owner) || owner.recovering)) {
      return;
    }
    if (owner != null && (enemy.disabled || enemy.tetherRemaining > 0)) return;
    final drive = round.order == Order.drive;
    final impact = drive ? enemy.drivePoint : enemy.at;
    _damage(
      enemy,
      16 * round.damageScale,
      gun: Gun.tether,
      mark: round.mark,
      from: round.origin,
      impact: impact,
    );
    if (!enemy.alive || enemy.disabled) return;
    final duration =
        (round.mark == 4 ? 2.1 : 1.4 + .3 * (round.mark - 1)) *
        (drive ? .90 : 1);
    if (duration >= enemy.tetherRemaining) {
      enemy.tetherRemaining = duration;
      enemy.tetherOwner = owner;
      enemy.tetherPost = round.origin;
      enemy.tetherDrive = drive;
    }
    _emit(Cue.tetherLatch, impact, from: round.origin, mark: round.mark);
  }

  void _updatePhalanx(Tower tower, double dt) {
    final rate = tower.jammed ? .34 : 1.0;
    bool eligible(Bogey unit) => unit.alive && _inRange(tower, unit);

    final preferred = priority;
    final tracked = tower.tracking;
    final target = tower.assembling
        ? null
        : preferred != null && eligible(preferred)
        ? preferred
        : tracked != null && eligible(tracked)
        ? tracked
        : _findTarget(tower, eligible);
    tower.tracking = target;

    final aimPoint = target == null ? null : _phalanxLead(tower, target);
    final error = tower.slewToward(
      aimPoint == null ? null : (aimPoint - tower.at).direction,
      dt,
    );
    if (tower._phalanxReloadRemaining > 0) {
      tower._phalanxReloadRemaining = math.max(
        0,
        tower._phalanxReloadRemaining - dt * rate,
      );
      tower.charge = 1 - tower._phalanxReloadRemaining / Gun.phalanxReloadTime;
      if (tower._phalanxReloadRemaining == 0) {
        tower._phalanxRoundsLeft = Gun.phalanxMagazine;
      }
    }
    tower._phalanxCooldown -= dt * rate;
    if (target == null ||
        error > _phalanxFireAngle ||
        tower._phalanxReloadRemaining > 0) {
      tower._phalanxCooldown = math.max(0, tower._phalanxCooldown);
      tower._phalanxFiring = false;
      return;
    }

    tower._phalanxFiring = true;
    tower._phalanxRotation =
        (tower._phalanxRotation + dt * rate * 31) % (2 * math.pi);
    if (tower._phalanxCooldown > 0) return;
    tower._phalanxCooldown = math.max(
      0,
      tower._phalanxCooldown + Gun.phalanxShotInterval,
    );
    tower.kick = .075;
    if (tower._phalanxRoundsLeft % 4 == 0) {
      _emit(
        Cue.phalanx,
        tower.at,
        gun: Gun.phalanx,
        heading: tower.aim,
        mark: tower.level,
      );
    }
    rounds.add(
      Round(
        tower.at,
        target,
        Gun.phalanx,
        Order.drive,
        tower.range / _phalanxSpeed,
        landing: aimPoint,
        bearing: tower.aim,
        launchHeading: tower.aim,
        damageScale: tower.damageScale,
        mark: tower.level,
      ),
    );
    tower._phalanxRoundsLeft--;
    tower.charge = tower._phalanxRoundsLeft / Gun.phalanxMagazine;
    if (tower._phalanxRoundsLeft == 0) {
      tower._phalanxReloadRemaining = Gun.phalanxReloadTime;
    }
  }

  Offset _phalanxLead(Tower tower, Bogey target) {
    // Rail cars can be within reach before their locomotive is. Lead the
    // running gear on the nearest part of the consist.
    final rail = target.onRails;
    final drive = rail ? target.hitPointFrom(tower.at) : target.drivePoint;
    final flight =
        math.min(tower.range, (drive - tower.at).distance) / _phalanxSpeed;
    final advance = flight * target.motionSpeed;
    if (rail) {
      return target.hitPointFrom(tower.at, advance: advance, drive: true);
    }
    if (target.pursuit != null) {
      return drive + Offset.fromDirection(target.pursuitHeading, advance);
    }
    final (point, heading) = target.route.sample(target.progress + advance);
    return point - Offset.fromDirection(heading, target.type.radius * .58);
  }

  void _wearDrive(Bogey unit, Round round, Offset from) {
    _emit(Cue.hit, round.point, gun: Gun.phalanx, mark: round.mark, from: from);
    if (unit.disabled || unit.driveWear >= unit._driveWearLimit) return;
    final screen = _screenFor(unit, Gun.phalanx);
    final wear =
        unit._driveWearLimit /
        _phalanxHitsToMaxWear *
        round.damageScale *
        (screen == null ? 1 : .72);
    unit._driveWear = math.min(unit._driveWearLimit, unit.driveWear + wear);
    if (screen != null) _emit(Cue.screenHit, unit.at, from: screen.at);
  }

  void _stepFlight(Round round, double dt) {
    final rocket = round.gun == Gun.rocket;
    final step = math.min(dt, round.duration - round.time);
    final start = round.point;
    final speed = rocket
        ? 215 + 240 * round.fraction
        : round.gun == Gun.phalanx
        ? _phalanxSpeed
        : _flechetteSpeed;
    if (rocket) {
      if (round.target.alive) round.guidance = round.target.hitPointFrom(start);
      final turn = Tower._shortAngle(
        (round.guidance - start).direction - round.course,
      );
      round.course += turn.clamp(-8 * step, 8 * step);
    }
    final end = start + Offset.fromDirection(round.course, speed * step);
    round.time += step;
    final arrival = rocket && !round.target.alive
        ? _flightEntry(start, end, round.guidance, 7)
        : double.infinity;
    final sweep = Rect.fromPoints(start, end);
    var along = arrival;
    Bogey? hit;
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      final entry = enemy._sweptBodyEntry(start, end, sweep);
      if (entry >= along) continue;
      along = entry;
      hit = enemy;
    }
    final victim = hit;
    round.point = along.isFinite ? Offset.lerp(start, end, along)! : end;
    if (rocket) {
      if (along.isFinite || round.time >= round.duration) {
        _rocketImpact(round, victim);
        round.time = round.duration;
      }
    } else if (victim != null) {
      if (round.gun == Gun.phalanx) {
        _wearDrive(victim, round, start);
        round.time = round.duration;
        return;
      }
      final damage = victim.type.heavyArmor ? 5.0 : 13.0;
      _damage(
        victim,
        damage * round.damageScale,
        gun: round.gun,
        mark: round.mark,
        from: start,
        impact: round.point,
      );
      if (round.dartHits case final hits?
          when identical(round.target, victim)) {
        final count = (hits[victim] ?? 0) + 1;
        hits[victim] = count;
        if (count == 2) _pressureDrive(victim, start, pressure: 3.2);
      }
      round.time = round.duration;
    }
  }

  void _rocketImpact(Round round, Bogey? direct) {
    final point = round.point;
    final radius = rocketBlastRadius(round.mark);
    _emit(Cue.rocketImpact, point, heavy: true, mark: round.mark);
    if (direct != null || (point - round.guidance).distanceSquared <= 49) {
      _ignite(round, point);
    }
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      var distance = double.infinity;
      for (final (center, bodyRadius) in enemy.bodies) {
        distance = math.min(
          distance,
          math.max(0.0, (center - point).distance - bodyRadius),
        );
      }
      if (distance > radius) continue;
      final damage = identical(enemy, direct)
          ? (enemy.type.heavyArmor ? 66.0 : 44.0)
          : 26 * (1 - .55 * distance / radius);
      _damage(
        enemy,
        damage * round.damageScale,
        gun: Gun.rocket,
        mark: round.mark,
        from: point,
        heavy: true,
      );
    }
  }
}

bool _mayReachBody(Rect sweep, Offset center, double radius) =>
    center.dx >= sweep.left - radius &&
    center.dx <= sweep.right + radius &&
    center.dy >= sweep.top - radius &&
    center.dy <= sweep.bottom + radius;

// Earliest intersection on the swept segment. A dart stops at the first hull.
double _flightEntry(Offset start, Offset end, Offset center, double radius) {
  final relative = start - center;
  final velocity = end - start;
  final outside = relative.distanceSquared - radius * radius;
  if (outside <= 0) return 0;
  final extent = velocity.distanceSquared;
  if (extent == 0) return double.infinity;
  final projection = relative.dx * velocity.dx + relative.dy * velocity.dy;
  final discriminant = projection * projection - extent * outside;
  if (discriminant < 0) return double.infinity;
  final entry = (-projection - math.sqrt(discriminant)) / extent;
  return entry >= 0 && entry <= 1 ? entry : double.infinity;
}
