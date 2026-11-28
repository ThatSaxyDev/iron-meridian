part of 'operation.dart';

const _flechetteSpeed = 620.0;
const shieldRadius = 88.0;
const repairRadius = 76.0;

double rocketBlastRadius(int mark) => 34 + 3.0 * (mark - 1);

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

  void _latchTether(Round round, Bogey enemy) {
    _damage(enemy, 16 * round.damageScale, gun: Gun.tether, from: round.origin);
    if (!enemy.alive || enemy.disabled) return;
    final duration = 1.4 + .3 * (round.mark - 1);
    if (duration >= enemy.tetherRemaining) {
      enemy.tetherRemaining = duration;
      enemy.tetherPost = round.origin;
    }
    _emit(Cue.tetherLatch, enemy.at, from: round.origin, mark: round.mark);
  }

  void _stepFlight(Round round, double dt) {
    final rocket = round.gun == Gun.rocket;
    final step = math.min(dt, round.duration - round.time);
    final start = round.point;
    final speed = rocket ? 215 + 240 * round.fraction : _flechetteSpeed;
    if (rocket) {
      if (round.target.alive) round.guidance = round.target.at;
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
    var along = arrival;
    Bogey? hit;
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      final entry = _flightEntry(start, end, enemy.at, enemy.type.radius);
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
      final damage = victim.type == Contact.armor ? 5.0 : 13.0;
      _damage(victim, damage * round.damageScale, gun: round.gun, from: start);
      round.time = round.duration;
    }
  }

  void _rocketImpact(Round round, Bogey? direct) {
    final point = round.point;
    final radius = rocketBlastRadius(round.mark);
    _emit(Cue.rocketImpact, point, heavy: true, mark: round.mark);
    for (final enemy in contacts) {
      if (!enemy.alive) continue;
      final distance = math.max(
        0.0,
        (enemy.at - point).distance - enemy.type.radius,
      );
      if (distance > radius) continue;
      final damage = identical(enemy, direct)
          ? (enemy.type == Contact.armor ? 66.0 : 44.0)
          : 26 * (1 - .55 * distance / radius);
      _damage(
        enemy,
        damage * round.damageScale,
        gun: Gun.rocket,
        from: point,
        heavy: true,
      );
    }
  }
}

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
