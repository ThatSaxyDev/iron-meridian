import 'dart:math' as math;

import 'package:iron_freight/operation.dart';
import 'package:flutter_test/flutter_test.dart';

void step(Operation run, double duration) {
  for (var i = 0; i < (duration * 60).round(); i++) {
    run.tick(1 / 60);
    run.audioEvents.clear();
  }
}

void main() {
  test('terminal warning tracks the next attacker and damage reflects integrity lost', () {
    final run = Operation()..dispatch();
    final scout = Bogey(900, Lane.upper, Contact.scout);
    scout.progress = scout.route.total - scout.type.speed * 7;
    final hunter = Bogey(901, Lane.upper, Contact.interceptor);
    hunter.progress = hunter.route.total - 1;
    run.contacts.addAll([scout, hunter]);
    expect(run.imminentBreach, isNull);

    scout.progress = scout.route.total - scout.type.speed * 4;
    expect(run.imminentBreach?.contact, same(scout));
    expect(run.imminentBreach?.seconds, closeTo(4, .001));

    scout.disabled = true;
    expect(run.imminentBreach, isNull);

    scout.progress = scout.route.total - .1;
    run.integrity = 2;
    run.tick(.02);
    expect(run.phase, Phase.lost);
    expect(run.imminentBreach, isNull);
    expect(
      run.effects.singleWhere((event) => event.cue == Cue.breach).value,
      -2,
    );
  });

  test('both approaches lead to the same gate', () {
    expect(approaches[0].sample(approaches[0].total).$1, gate);
    expect(approaches[1].sample(approaches[1].total).$1, gate);
    expect(transit.sample(transit.total).$1, gate);
  });

  test(
    'placement spends salvage once and recovery refunds only a fraction',
    () {
      final run = Operation(supplies: 95);
      expect(run.place(0, Gun.repeater), isTrue);
      expect(run.place(0, Gun.repeater), isFalse);
      expect(run.place(1, Gun.lance), isTrue);
      expect(run.place(2, Gun.repeater), isFalse);
      expect(run.salvage, 5);
      run.recover(1);
      expect(run.salvage, 47);
    },
  );

  test('construction, refit and recovery emit distinct field cues', () {
    final run = Operation(supplies: 180);
    expect(run.place(0, Gun.repeater), isTrue);
    expect(run.upgrade(0), isTrue);
    run.recover(0);
    run.dispatch();
    expect(run.audioEvents.map((event) => event.cue), [
      Cue.build,
      Cue.upgrade,
      Cue.recover,
      Cue.dispatch,
    ]);
    final exposed = Operation(hull: 1)..dispatch();
    exposed.trainHull = 0;
    exposed.tick(.02);
    exposed.tick(.02);
    expect(
      exposed.audioEvents.where((event) => event.cue == Cue.defeat),
      hasLength(1),
    );
  });

  test('all gun types can buy a fourth mark with a small final stat step', () {
    for (final gun in Gun.values) {
      final run = Operation(supplies: 1000)..place(0, gun);
      final tower = run.towers[0]!;
      expect(run.upgrade(0), isTrue);
      expect(run.upgrade(0), isTrue);
      final thirdDamage = tower.damageScale;
      final fourthCost = (gun.cost * 1.5).ceil();
      expect(tower.upgradeCost, fourthCost);
      final balance = run.salvage;
      expect(run.upgrade(0), isTrue);
      expect(tower.level, 4);
      expect(run.salvage, balance - fourthCost);
      expect(tower.range, closeTo(gun.range * 1.20, .001));
      expect(tower.damageScale, closeTo(thirdDamage * 1.08, .001));
      expect(run.upgrade(0), isFalse);
    }
    expect(mortarBlastRadius(4), 67);
    expect(rocketBlastRadius(4), 41.5);
    expect(
      Gun.tether.cycle(powered: true, mark: 4),
      Gun.tether.cycle(powered: true, mark: 3),
    );
  });

  test('upgrades spend salvage and affect the shot at firing time', () {
    final run = Operation(supplies: 150)
      ..place(0, Gun.repeater)
      ..dispatch();
    final tower = run.towers[0]!;
    expect(run.upgrade(0), isTrue);
    expect(tower.level, 2);
    final position = tower.at + const Offset(153, 0);
    final target = Bogey(
      812,
      Lane.upper,
      Contact.armor,
      path: RailPath([position, position + const Offset(0, 100)]),
    );
    run.contacts.add(target);
    tower.charge = 1;
    run.tick(.001);
    final shot = run.rounds.single;
    expect(shot.damageScale, 1.25);
    expect(shot.mark, 2);
    final fire = run.effects.singleWhere(
      (effect) => effect.cue == Cue.repeater,
    );
    expect(fire.mark, 2);
    expect(fire.heading, shot.bearing);
    expect(run.upgrade(0), isTrue);
    expect(run.upgrade(0), isTrue);
    expect(run.upgrade(0), isFalse);
    expect(tower.range, closeTo(145 * 1.20, .001));
    expect(shot.mark, 2);
    step(run, .25);
    expect(target.hp, Contact.armor.hp - 3 * 1.25);
    final impact = run.effects.singleWhere((effect) => effect.cue == Cue.hit);
    expect(impact.gun, Gun.repeater);
    expect(impact.mark, 2);
    expect(impact.from, tower.at);
    expect(run.salvage, 15);
    run.recover(0);
    expect(run.salvage, 15 + tower.resale);
  });

  test(
    'field assembly and recovery are simulation-timed and pay only once',
    () {
      final run = Operation(mission: switchyard, supplies: 120)
        ..place(0, Gun.repeater);
      expect(run.towers[0]!.assembling, false);
      run.dispatch();
      expect(run.place(1, Gun.lance), true);
      final tower = run.towers[1]!;
      run.recover(1);
      expect(tower.recovering, false);
      expect(run.upgrade(1), false);
      step(run, 3);
      expect(tower.assembling, true);
      run.paused = true;
      final remaining = tower.setupRemaining;
      step(run, 5);
      expect(tower.setupRemaining, remaining);
      run.paused = false;
      step(run, 2.1);
      expect(tower.assembling, false);
      expect(tower.charge, 0);
      tower.hull = 60;
      final paid = run.salvage;
      run.recover(1);
      run.recover(1);
      step(run, 2.8);
      expect(run.salvage, paid);
      expect(tower.recovering, true);
      step(run, .25);
      expect(run.towers.containsKey(1), false);
      expect(run.salvage, paid + 28);
    },
  );

  test('demolition telegraphs a pad, then damages and destroys it', () {
    final run = Operation(mission: switchyard)
      ..place(0, Gun.lance)
      ..dispatch();
    final tower = run.towers[0]!;
    final at = tower.at + const Offset(30, 0);
    final enemy = Bogey(
      810,
      Lane.lower,
      Contact.demolition,
      path: RailPath([at, at + const Offset(500, 0)]),
    );
    run.contacts.add(enemy);
    step(run, 1);
    expect(enemy.demolitionTarget, same(tower));
    expect(tower.hull, Tower.maxHull);
    step(run, 1.3);
    expect(tower.hull, 60);
    step(run, 4.5);
    expect(run.towers.containsKey(0), false);
    expect(run.salvage, 120 - Gun.lance.cost);
  });

  test('transferring power brakes the train and enables the rail lance', () {
    final run = Operation()
      ..place(0, Gun.lance)
      ..dispatch();
    step(run, 3);
    expect(run.speed, greaterThan(7));
    expect(run.towers[0]!.charge, 0);
    run.transfer(Power.guns);
    final speed = run.speed;
    expect(speed, greaterThan(coastSpeed));
    step(run, 2);
    expect(run.speed, lessThan(speed));
    expect(run.speed, greaterThan(coastSpeed));
    expect(run.towers[0]!.charge, greaterThan(0));
    step(run, 2);
    expect(run.speed, closeTo(coastSpeed, .01));
    expect(run.contacts.any((enemy) => enemy.hp < enemy.maxHp), isTrue);
  });

  test('a disabled drive slows a surviving armored contact', () {
    final run = Operation()
      ..place(0, Gun.lance)
      ..railOrder = Order.drive
      ..transfer(Power.guns)
      ..dispatch();
    final armored = Bogey(992, Lane.upper, Contact.armor)..progress = 100;
    run.contacts.add(armored);
    run.designate(armored);
    step(run, 3.2);
    expect(armored.disabled, isTrue);
    expect(armored.hp, armored.maxHp - 37);
    final distance = armored.progress;
    step(run, .4);
    expect(armored.progress - distance, closeTo(27 * .4 * .38, .1));
  });

  test('every full-hull contact survives one Mk I shot from any gun', () {
    for (final type in Contact.values) {
      for (final gun in Gun.values) {
        final run = Operation()..dispatch();
        final unit = Bogey(900, Lane.upper, type);
        run.contacts.add(unit);
        run.rounds.add(Round(unit.at, unit, gun, Order.hull, .01));
        run.tick(.02);
        expect(
          unit.hp,
          greaterThan(0),
          reason: '${gun.label} vs ${type.label}',
        );
        expect(unit.hullFraction, lessThan(1));
      }
    }
  });

  test('upgrading a rail lance crosses light and heavy hull breakpoints', () {
    int shotsToDestroy(Contact type, int mark, {double? hull}) {
      final run = Operation(supplies: 220);
      expect(run.place(0, Gun.lance), isTrue);
      for (var level = 1; level < mark; level++) {
        expect(run.upgrade(0), isTrue);
      }
      final tower = run.towers[0]!;
      final unit = Bogey(900, Lane.upper, type, hull: hull);
      run
        ..dispatch()
        ..contacts.add(unit);
      var shots = 0;
      while (unit.alive && shots < 5) {
        run.rounds.add(
          Round(
            tower.at,
            unit,
            tower.kind,
            Order.hull,
            .01,
            damageScale: tower.damageScale,
          ),
        );
        run.tick(.02);
        shots++;
      }
      expect(unit.alive, isFalse);
      return shots;
    }

    expect(shotsToDestroy(Contact.scout, 1), 2);
    expect(shotsToDestroy(Contact.scout, 2), 1);
    expect(shotsToDestroy(Contact.scout, 3, hull: 76), 2);
    expect(shotsToDestroy(Contact.armor, 1, hull: 216), 3);
    expect(shotsToDestroy(Contact.armor, 3, hull: 216), 2);
    expect(shotsToDestroy(Contact.interceptor, 2, hull: 66), 2);
    expect(shotsToDestroy(Contact.interceptor, 3), 1);
    expect(shotsToDestroy(Contact.armor, 1, hull: 166), 3);
    expect(shotsToDestroy(Contact.armor, 2, hull: 166), 2);
  });

  test('a repeater refit charges faster in both power modes', () {
    for (final power in Power.values) {
      double charge({required bool upgraded}) {
        final run = Operation()
          ..place(0, Gun.repeater)
          ..transfer(power)
          ..dispatch();
        if (upgraded) expect(run.upgrade(0), isTrue);
        run.tick(.1);
        return run.towers[0]!.charge;
      }

      expect(charge(upgraded: true), greaterThan(charge(upgraded: false)));
    }
  });

  test('Mk II mortar and arc reach beyond the Mk I impact area', () {
    for (final gun in [Gun.mortar, Gun.arc]) {
      for (final mark in [1, 2]) {
        final run = Operation()..dispatch();
        final primary = Bogey(900, Lane.upper, Contact.scout);
        final delta = Offset(0, gun == Gun.mortar ? 55 : 74);
        final side = RailPath([
          primary.at + delta,
          primary.at + delta + const Offset(90, 0),
        ]);
        final secondary = Bogey(901, Lane.lower, Contact.jammer, path: side);
        run.contacts.addAll([primary, secondary]);
        run.rounds.add(
          Round(primary.at, primary, gun, Order.hull, .01, mark: mark),
        );
        run.tick(.02);
        expect(secondary.hp < secondary.maxHp, mark == 2, reason: gun.label);
        if (gun == Gun.arc && mark == 2) {
          expect(secondary.suppressed, greaterThan(3.6));
        }
        if (gun == Gun.mortar) {
          final impact = run.effects.singleWhere(
            (effect) => effect.cue == Cue.mortarImpact,
          );
          expect(impact.mark, mark);
        }
      }
    }
  });

  test(
    'the floodgate slows Spillway contacts and suppresses their jammers',
    () {
      final run = Operation()
        ..place(5, Gun.repeater)
        ..dispatch();
      final jammer = Bogey(92, Lane.lower, Contact.jammer)
        ..progress = approaches[Lane.lower.index].lengths[3];
      final scout = Bogey(93, Lane.upper, Contact.scout)
        ..progress = jammer.progress;
      run.contacts.addAll([jammer, scout]);
      run.releaseFlood();
      expect(run.floodRemaining, 0);
      step(run, .1);
      expect(run.towers[5]!.jammed, isTrue);

      run.transfer(Power.guns);
      run.releaseFlood();
      final lowerStart = jammer.progress;
      final upperStart = scout.progress;
      run.transfer(Power.drive);
      step(run, .5);
      expect(jammer.progress - lowerStart, closeTo(37 * .5 * .29, .1));
      expect(scout.progress - upperStart, closeTo(52 * .5, .1));
      expect(run.towers[5]!.jammed, isFalse);
      expect(run.floodRecharge, greaterThan(30));
      expect(run.canFlood, isFalse);
    },
  );

  test('undefended gate can be overrun', () {
    final run = Operation()..dispatch();
    final lane = approaches[Lane.lower.index];
    for (var i = 0; i < 4; i++) {
      run.contacts.add(
        Bogey(100 + i, Lane.lower, Contact.armor)..progress = lane.total - 8,
      );
    }
    step(run, 1);
    expect(run.phase, Phase.lost);
    expect(run.integrity, 0);
    expect(run.trainHull, maxTrainHull);
  });

  test('an interceptor banks off Knife Cut and fires on two moving passes', () {
    final run = Operation()..dispatch();
    final hunter = Bogey(
      100,
      Lane.upper,
      Contact.interceptor,
      interceptAfter: interceptFork,
    )..progress = interceptFork - 1;
    final tangent = hunter.pose.$2;
    run.contacts.add(hunter);
    const tick = 1 / 90;
    final shots = <Signal>[];
    final warnings = <double>[];
    final bearings = <double>[];
    var travelledAfterFirst = 0.0;
    var firstHeading = tangent;
    for (var frame = 0; frame < 30 * 90 && shots.length < 2; frame++) {
      final at = hunter.at;
      final heading = hunter.pose.$2;
      final airborne = hunter.pursuit != null;
      final warning = hunter.windup;
      run.tick(tick);
      run.contacts.removeWhere((contact) => !identical(contact, hunter));
      if (airborne) {
        final delta = hunter.pose.$2 - heading;
        expect(
          math.atan2(math.sin(delta), math.cos(delta)).abs(),
          lessThanOrEqualTo(1.56 * tick),
        );
        expect((hunter.at - at).distance, greaterThan(.49));
      } else if (hunter.pursuit != null) {
        firstHeading = hunter.pose.$2;
      }
      if (shots.length == 1) travelledAfterFirst += (hunter.at - at).distance;
      final impacts = run.audioEvents.where(
        (event) => event.cue == Cue.trainHit,
      );
      for (final event in impacts) {
        shots.add(event);
        warnings.add(warning);
        bearings.add(hunter.pose.$2);
      }
      run.audioEvents.clear();
    }
    expect(firstHeading, closeTo(tangent, .06));
    expect(shots, hasLength(2));
    expect(
      warnings,
      everyElement(greaterThanOrEqualTo(interceptorWindup - 2 * tick)),
    );
    expect(travelledAfterFirst, greaterThan(200));
    expect(bearings.last, isNot(closeTo(bearings.first, .12)));
    expect(
      shots.every((shot) => shot.from != null && shot.coachIndex == 0),
      isTrue,
    );
    expect(run.trainHull, maxTrainHull - 2 * Contact.interceptor.breach);
    expect(run.integrity, maxGate);
  });

  test(
    'a roof repeater protects the train in Drive and fires faster in Weapons',
    () {
      (int, double) simulate(Power power) {
        final run = Operation()
          ..dispatch()
          ..distance = 370
          ..transfer(power);
        final attacker = Bogey(
          810,
          Lane.upper,
          Contact.railPursuit,
          path: run.track,
        )..progress = 285;
        run.contacts.add(attacker);
        var shots = 0;
        for (var i = 0; i < 260; i++) {
          run.tick(1 / 90);
          shots += run.audioEvents
              .where((event) => event.cue == Cue.trainRepeater)
              .length;
          run.audioEvents.clear();
        }
        expect(attacker.alive, isTrue);
        expect(attacker.disabled, isFalse);
        expect(attacker.driveStress, 0);
        return (shots, attacker.maxHp - attacker.hp);
      }

      final (driveShots, driveDamage) = simulate(Power.drive);
      final (weaponsShots, weaponsDamage) = simulate(Power.guns);
      expect(driveShots, greaterThan(0));
      expect(weaponsShots, greaterThan(driveShots));
      expect(driveDamage, greaterThan(0));
      expect(weaponsDamage, greaterThan(driveDamage));
      expect(weaponsDamage, lessThan(25));
    },
  );

  test(
    'roof gun holds its last shot relative to the coach when the target leaves',
    () {
      final run = Operation()
        ..dispatch()
        ..distance = 230;
      final (rear, _) = run.coachPose(1);
      final spot = rear + const Offset(5, -70);
      final target = Bogey(810, Lane.upper, Contact.interceptor)
        ..pursuit = spot
        ..pursuitHeading = .8;
      run.contacts.add(target);
      Signal? shot;
      for (var i = 0; i < 120 && shot == null; i++) {
        run.tick(1 / 90);
        shot = run.audioEvents
            .where((event) => event.cue == Cue.trainRepeater)
            .firstOrNull;
      }
      expect(shot, isNotNull);
      final (firingPosition, firingCoachHeading) = run.coachPose(1);
      final relativeBearing = shot!.heading - firingCoachHeading;
      expect(
        (shot.at - firingPosition).distance,
        closeTo(run.trainDefense.muzzleAtRecoil, .0001),
      );

      run.contacts.clear();
      run.distance = 640;
      step(run, .45);
      final (_, laterCoachHeading) = run.coachPose(1);
      final resting =
          run.trainDefense.headingFor(laterCoachHeading) - laterCoachHeading;
      expect(laterCoachHeading, isNot(closeTo(firingCoachHeading, .025)));
      expect(resting, closeTo(relativeBearing, .0001));
      expect(resting.abs(), lessThan(2.8));
    },
  );

  test('Interceptors react to an imminent mortar blast before committing', () {
    Bogey simulate({required bool committed, required bool shell}) {
      final run = Operation()
        ..dispatch()
        ..distance = 340;
      final start = run.trainTarget + const Offset(120, -110);
      final heading = (run.trainTarget - start).direction;
      final attacker = Bogey(1, Lane.upper, Contact.interceptor)
        ..pursuit = start
        ..pursuitHeading = heading
        ..windup = committed ? .8 : 0;
      run.contacts.add(attacker);
      if (shell) {
        final predicted = start + Offset.fromDirection(heading, 24);
        run.rounds.add(
          Round(
            start + const Offset(100, 52),
            attacker,
            Gun.mortar,
            Order.hull,
            .54,
            landing: predicted,
          ),
        );
      }
      step(run, .24);
      return attacker;
    }

    final evader = simulate(committed: false, shell: true);
    final steady = simulate(committed: false, shell: false);
    final committed = simulate(committed: true, shell: true);
    expect(evader.evading, isTrue);
    expect(evader.windup, 0);
    expect((evader.at - steady.at).distance, greaterThan(1));
    expect(steady.evading, isFalse);
    expect(committed.evading, isFalse);
    expect(committed.windup, greaterThan(.8));
  });

  test('rear pursuit reports a hit on the last wagon', () {
    final run = Operation(mission: switchyard)..dispatch();
    run.distance = 325;
    final rear = run.coachPose(1).$1;
    final enemy =
        Bogey(
            816,
            Lane.upper,
            Contact.interceptor,
            rearRailDistance: run.distance - Operation.coachOffsets.last - 35,
          )
          ..pursuit = rear - const Offset(35, 0)
          ..windup = prefire - .005;
    run.contacts.add(enemy);
    run.tick(.016);
    final impact = run.effects.singleWhere(
      (effect) => effect.cue == Cue.trainHit,
    );
    expect(impact.coachIndex, 1);
    expect(impact.at, run.coachPose(1).$1);
    expect(run.trainHull, maxTrainHull - 8);
  });

  test('an undefended train can be disabled before the gate falls', () {
    final run = Operation()..dispatch();
    step(run, 110);
    expect(run.phase, Phase.lost);
    expect(run.trainHull, 0);
    expect(run.integrity, greaterThan(0));
  });

  test('train braking and docking send distinct audio cues', () {
    final run = Operation(mission: switchyard)..dispatch();
    run.speed = run.driveLimit;
    run.audioEvents.clear();
    run.transfer(Power.guns);
    expect(run.audioEvents.map((event) => event.cue), [Cue.railBrake]);

    run.distance = run.track.total - .1;
    run.tick(.02);
    run.tick(.02);
    expect(run.berthing, isTrue);
    expect(run.docked, isFalse);
    expect(run.visibleTrainMarker, run.coachPose(0).$1);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.railStop),
      isEmpty,
    );
    for (var frame = 0; frame < 480 && !run.docked; frame++) {
      run.tick(1 / 60);
    }
    expect(run.docked, isTrue);
    expect(run.visibleTrainMarker, isNull);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.railStop),
      hasLength(1),
    );
  });

  test('a turret takes the shortest swivel while Weapons is offline', () {
    final run = Operation(mission: switchyard)
      ..place(0, Gun.lance)
      ..dispatch();
    final tower = run.towers[0]!;
    tower.aim = math.pi - .06;
    final at = tower.at + Offset.fromDirection(-math.pi + .31, 108);
    final target = Bogey(
      814,
      Lane.upper,
      Contact.armor,
      path: RailPath([at, at + const Offset(-200, -48)]),
    );
    run.contacts.add(target);
    step(run, .08);
    expect(tower.tracking, same(target));
    expect(tower.swivelSpeed, greaterThan(0));
    expect(tower.charge, 0);
    expect(run.rounds, isEmpty);
    step(run, .6);
    expect(tower.aim, closeTo(-math.pi + .31, .08));
    run.paused = true;
    final angle = tower.aim;
    step(run, 2);
    expect(tower.aim, angle);
  });

  test('a repeater keeps tracking a moving contact between volleys', () {
    final run = Operation(mission: switchyard)
      ..place(0, Gun.repeater)
      ..dispatch();
    final tower = run.towers[0]!;
    final target = Bogey(
      815,
      Lane.upper,
      Contact.interceptor,
      interceptAfter: 999,
      path: RailPath([
        tower.at + const Offset(82, 0),
        tower.at + const Offset(82, 400),
      ]),
    );
    run.contacts.add(target);
    tower.charge = 1;
    step(run, .12);
    final first = tower.aim;
    expect(tower.charge, lessThan(1));
    step(run, .2);
    expect(tower.charge, lessThan(1));
    expect(tower.aim, greaterThan(first + .035));
    expect(tower.tracking, same(target));
  });

  test('a mortar lands on its marked point after its target is lost', () {
    final run = Operation()..dispatch();
    final lane = approaches[Lane.upper.index];
    final leader = Bogey(120, Lane.upper, Contact.armor)
      ..progress = lane.lengths[2] + 12;
    final wing = Bogey(121, Lane.upper, Contact.scout)
      ..progress = leader.progress - 25;
    run.contacts.addAll([leader, wing]);
    run.designate(leader);
    expect(run.place(2, Gun.mortar), isTrue);
    run.towers[2]!.charge = 1;
    step(run, .1);
    expect(run.rounds, isEmpty);
    for (var frame = 0; frame < 60 && run.rounds.isEmpty; frame++) {
      run.tick(1 / 60);
    }
    final round = run.rounds.single;
    expect(round.gun, Gun.mortar);
    expect(wing.hp, Contact.scout.hp);
    leader.alive = false;
    step(run, .8);
    expect(wing.hp, lessThan(Contact.scout.hp));
    expect(
      run.effects.any(
        (cue) => cue.cue == Cue.mortarImpact && cue.at == round.endpoint,
      ),
      isTrue,
    );
  });

  test('an arc projector needs Weapons and suppresses a jammer on impact', () {
    final run = Operation()..dispatch();
    final jammer = Bogey(120, Lane.lower, Contact.jammer)
      ..progress = approaches[Lane.lower.index].lengths[2];
    final wing = Bogey(121, Lane.lower, Contact.scout)
      ..progress = jammer.progress - 32;
    run.contacts.addAll([jammer, wing]);
    expect(run.place(3, Gun.arc), isTrue);
    run.towers[3]!.charge = 1;
    step(run, .3);
    expect(run.towers[3]!.jammed, isTrue);
    expect(run.rounds, isEmpty);
    run.transfer(Power.guns);
    step(run, .3);
    expect(jammer.hp, Contact.jammer.hp - 25);
    expect(wing.hp, Contact.scout.hp - 15);
    expect(run.isJamming(jammer), isFalse);
    expect(run.towers[3]!.jammed, isFalse);
    run.transfer(Power.drive);
    step(run, 3.7);
    expect(run.isJamming(jammer), isTrue);
  });

  test('staging and pause leave route and assault clocks frozen', () {
    final run = Operation();
    step(run, 5);
    expect(run.contacts, isEmpty);
    expect(run.distance, 0);
    run.dispatch();
    step(run, 2);
    run.paused = true;
    final time = run.elapsed;
    final train = run.distance;
    step(run, 15);
    expect(run.elapsed, time);
    expect(run.distance, train);
  });

  test('a mixed defense completes an entire evacuation', () {
    final run = Operation()
      ..place(0, Gun.repeater)
      ..place(1, Gun.repeater)
      ..dispatch();
    const plan = [
      (3, Gun.lance),
      (2, Gun.lance),
      (8, Gun.repeater),
      (9, Gun.repeater),
      (6, Gun.lance),
      (7, Gun.lance),
      (10, Gun.repeater),
      (11, Gun.repeater),
      (4, Gun.repeater),
      (5, Gun.repeater),
    ];
    var built = 0;
    for (var t = 0; t < 2850 && !run.terminal; t++) {
      if (built < plan.length && run.salvage >= plan[built].$2.cost) {
        final (pad, gun) = plan[built++];
        run.place(pad, gun);
      }
      final heavyInRange = run.contacts.any(
        (enemy) =>
            enemy.type == Contact.armor &&
            run.towers.values.any(
              (tower) =>
                  tower.kind == Gun.lance &&
                  (tower.at - enemy.at).distance < tower.kind.range,
            ),
      );
      run.transfer(heavyInRange ? Power.guns : Power.drive);
      step(run, .1);
    }
    expect(
      run.phase,
      Phase.won,
      reason:
          'Gate ${run.integrity}, wave ${run.wave}, time ${run.elapsed.round()}, '
          'docked ${run.docked}, kills ${run.destroyed}, builds $built',
    );
    expect(run.docked, isTrue);
    expect(run.wave, waves.length);
    expect(run.weaponsTime, greaterThan(5));
  });
}
