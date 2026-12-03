part of 'operation.dart';

class TrainDefense {
  static const muzzleReach = 14.5;
  static const recoilTravel = 17.0;
  static double damageScale({required bool weaponsOnline}) =>
      weaponsOnline ? .32 * 1.2 : .32;
  static double range({required bool weaponsOnline}) =>
      weaponsOnline ? 138.0 : 120.0;
  double _relativeHeading = math.pi;
  double headingFor(double coachHeading) => coachHeading + _relativeHeading;
  double get muzzleAtRecoil => muzzleReach - recoil * recoilTravel;
  double recoil = 0;
  double _cooldown = 0;
}

extension _OnboardRepeater on Operation {
  void _updateTrainDefense(double dt) {
    final defense = trainDefense;
    defense.recoil = math.max(0, defense.recoil - dt);
    defense._cooldown = math.max(0, defense._cooldown - dt);
    if (docked) return;

    final (position, rearHeading) = coachPose(1);
    final range = TrainDefense.range(weaponsOnline: weaponsOnline);
    final current = defense.headingFor(rearHeading);
    Bogey? target;
    var best = double.infinity;
    for (final unit in contacts) {
      if (!unit.alive ||
          !(unit.pursuit != null || unit.onRails) ||
          !(huntsTrain(unit) || unit.rearPursuit)) {
        continue;
      }
      final distance = (unit.hitPointFrom(position) - position).distance;
      if (distance > range) continue;
      final score = distance - (unit.windup > 0 ? 36 : 0);
      if (score < best) {
        target = unit;
        best = score;
      }
    }
    if (target == null || defense._cooldown > 0) return;
    final destination = target.hitPointFrom(position);
    final desired = (destination - position).direction;
    final offset = Tower._shortAngle(desired - current);
    final aim = Tower._shortAngle(current + offset.clamp(-7 * dt, 7 * dt));
    defense._relativeHeading = Tower._shortAngle(aim - rearHeading);
    if (Tower._shortAngle(desired - aim).abs() > .14) return;

    defense._cooldown = weaponsOnline ? .50 : .75;
    defense.recoil = .075;
    final origin = position + Offset.fromDirection(aim, defense.muzzleAtRecoil);
    rounds.add(
      Round(
        origin,
        target,
        Gun.repeater,
        Order.hull,
        .06 + (destination - origin).distance / 1100,
        bearing: aim,
        launchHeading: aim,
        damageScale: TrainDefense.damageScale(weaponsOnline: weaponsOnline),
        roofMounted: true,
      ),
    );
    _emit(Cue.trainRepeater, origin, heading: aim);
  }
}
