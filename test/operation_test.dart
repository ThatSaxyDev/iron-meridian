import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'package:iron_freight/gameplay/simulation/operation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'rail_combat_test.dart' show railYard;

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
    final run = Operation(mission: railYard(), supplies: 180);
    expect(run.place(0, Gun.repeater), isTrue);
    expect(run.upgrade(0), isTrue);
    run.dispatch();
    run.tick(10);
    run.recover(0);
    expect(run.audioEvents.map((event) => event.cue), [
      Cue.build,
      Cue.dispatch,
      Cue.upgrade,
      Cue.recover,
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
      final run = Operation(mission: railYard(), supplies: 1000)
        ..place(0, gun)
        ..dispatch();
      final tower = run.towers[0]!;
      expect(run.upgrade(0), isTrue);
      run.tick(10);
      expect(run.upgrade(0), isTrue);
      run.tick(15);
      final thirdDamage = tower.damageScale;
      final fourthCost = (gun.cost * 1.5).ceil();
      expect(tower.upgradeCost, fourthCost);
      final balance = run.salvage;
      expect(run.upgrade(0), isTrue);
      expect(tower.level, 3);
      run.tick(19.5);
      expect(tower.level, 3);
      run.tick(.5);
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

  test('a refit silences the mount and preserves shots already fired', () {
    final run = Operation(mission: railYard(), supplies: 150)
      ..place(0, Gun.repeater)
      ..dispatch();
    final tower = run.towers[0]!;
    final position = tower.at + const Offset(100, 0);
    Bogey target(int id) => Bogey(
      id,
      Lane.upper,
      Contact.armor,
      path: RailPath([position, position + const Offset(0, 100)]),
    );
    final first = target(812);
    run.contacts.add(first);
    tower.charge = 1;
    run.tick(.001);
    expect(run.rounds.single.mark, 1);
    expect(run.upgrade(0), isTrue);
    expect(run.upgrade(0), isFalse);
    expect(run.salvage, 96);
    step(run, .25);
    expect(first.hp, Contact.armor.hp - 3);

    run.contacts.remove(first);
    step(run, 9.7);
    final next = target(813);
    run.contacts.add(next);
    tower.charge = 1;
    run.tick(.001);
    expect(tower.level, 1);
    expect(run.rounds, isEmpty);
    expect(run.effects.where((effect) => effect.cue == Cue.repeater), isEmpty);

    run.tick(.09);
    expect(tower.level, 2);
    expect(tower.refitting, isFalse);
    expect(run.rounds.single.mark, 2);
    expect(run.upgrade(0), isTrue);
    expect(tower.refitRemaining, 15);
  });

  test('each gun refits independently on the running simulation clock', () {
    final run = Operation(mission: railYard(), supplies: 150)
      ..place(0, Gun.repeater)
      ..place(1, Gun.repeater);
    expect(run.upgrade(0), isTrue);
    run.tick(30);
    expect(run.towers[0]!.refitRemaining, 10);
    run.dispatch();
    run.tick(3);
    expect(run.upgrade(1), isTrue);
    run.paused = true;
    run.tick(10);
    expect(run.towers[0]!.refitRemaining, 7);
    expect(run.towers[1]!.refitRemaining, 10);
    run.paused = false;
    run.tick(7);
    expect(run.towers[0]!.level, 2);
    expect(run.towers[1]!.level, 1);
    run.tick(3);
    expect(run.towers[1]!.level, 2);
    expect(run.salvage, 42);
  });

  test('starting a Phalanx refit stops its continuous fire', () {
    final run = Operation(mission: railYard(), supplies: 150)
      ..place(0, Gun.phalanx)
      ..dispatch();
    final tower = run.towers[0]!;
    final position = tower.at + const Offset(80, 0);
    run.contacts.add(
      Bogey(
        814,
        Lane.upper,
        Contact.armor,
        path: RailPath([position, position + const Offset(50, 0)]),
      ),
    );
    run.tick(.01);
    final round = run.rounds.single;
    expect(tower.phalanxFiring, isTrue);
    expect(run.upgrade(0), isTrue);
    run.tick(.1);
    expect(tower.phalanxFiring, isFalse);
    expect(run.rounds.every((shot) => identical(shot, round)), isTrue);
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
        if (gun == Gun.phalanx) {
          expect(unit.driveWear, greaterThan(0));
          expect(unit.hullFraction, 1);
        } else {
          expect(unit.hullFraction, lessThan(1));
        }
      }
    }
  });

  test('upgrading a rail lance crosses light and heavy hull breakpoints', () {
    int shotsToDestroy(Contact type, int mark, {double? hull}) {
      final run = Operation(mission: railYard(), supplies: 220)..dispatch();
      expect(run.place(0, Gun.lance), isTrue);
      for (var level = 1; level < mark; level++) {
        expect(run.upgrade(0), isTrue);
        run.tick(run.towers[0]!.refitRemaining);
      }
      final tower = run.towers[0]!;
      final unit = Bogey(900, Lane.upper, type, hull: hull);
      run.contacts.add(unit);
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
        final run = Operation(mission: railYard())
          ..place(0, Gun.repeater)
          ..transfer(power)
          ..dispatch();
        if (upgraded) {
          expect(run.upgrade(0), isTrue);
          run.tick(10);
        }
        final tower = run.towers[0]!..charge = 0;
        run.tick(.1);
        return tower.charge;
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
    var peakExitSpeed = 0.0;
    var firstHeading = tangent;
    for (var frame = 0; frame < 30 * 90 && shots.length < 2; frame++) {
      final at = hunter.at;
      final heading = hunter.pose.$2;
      final airborne = hunter.pursuit != null;
      final warning = hunter.windup;
      run.tick(tick);
      // Keep the flight path test independent of roof-gun hits.
      run.rounds.removeWhere((round) => round.roofMounted);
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
      if (shots.length == 1) {
        travelledAfterFirst += (hunter.at - at).distance;
        peakExitSpeed = math.max(peakExitSpeed, hunter.motionSpeed);
      }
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
    expect(peakExitSpeed, greaterThan(90));
    expect(bearings.last, isNot(closeTo(bearings.first, .12)));
    expect(
      shots.every((shot) => shot.from != null && shot.coachIndex == 0),
      isTrue,
    );
    expect(run.trainHull, maxTrainHull - 2 * Contact.interceptor.breach);
    expect(run.integrity, maxGate);
  });

  test('the roof repeater fires faster and hits trains harder in Weapons', () {
    (List<double>, double, Set<double>) simulate(Power power) {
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
      final shots = <double>[];
      final shotScales = <double>{};
      for (var i = 0; i < 260; i++) {
        run.tick(1 / 90);
        if (run.audioEvents.any((event) => event.cue == Cue.trainRepeater)) {
          shots.add(run.elapsed);
          shotScales.add(
            run.rounds.lastWhere((round) => round.roofMounted).damageScale,
          );
        }
        run.audioEvents.clear();
      }
      expect(attacker.alive, isTrue);
      expect(attacker.disabled, isFalse);
      expect(attacker.driveStress, 0);
      return (shots, attacker.maxHp - attacker.hp, shotScales);
    }

    final (driveShots, driveDamage, driveScales) = simulate(Power.drive);
    final (weaponsShots, weaponsDamage, weaponsScales) = simulate(Power.guns);
    expect(driveScales.single, .50);
    expect(weaponsScales.single, 1.08);
    expect(driveShots.length, greaterThan(1));
    expect(weaponsShots.length, greaterThan(driveShots.length));
    expect(driveShots[1] - driveShots[0], closeTo(.65, 1 / 90));
    expect(weaponsShots[1] - weaponsShots[0], closeTo(.29, 1 / 90));
    expect(driveDamage, greaterThan(0));
    expect(weaponsDamage, greaterThan(driveDamage));
  });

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

  for (final type in [Contact.interceptor, Contact.scout]) {
    test('rear ${type.label} scouts, strafes and attacks the last coach', () {
      final run = Operation(mission: railYard(pad: const Offset(310, 80)))
        ..place(0, Gun.lance)
        ..dispatch()
        ..distance = 500;
      const origin = Offset(165, 80);
      final plane = Bogey(816, Lane.upper, type, rearPursuit: true, hull: 500)
        ..pursuit = origin;
      run.contacts.add(plane);
      final gun = run.towers[0]!;
      final impacts = <Signal>[];
      final burstTimes = <double>[];
      var turned = false;
      var previousYaw = plane.pursuitHeading;

      for (var i = 0; i < 60 * 45 && burstTimes.length < 10; i++) {
        final previous = plane.at;
        run.tick(1 / 60);
        final turn = plane.pursuitHeading - previousYaw;
        final bounded = math.atan2(math.sin(turn), math.cos(turn)).abs();
        expect(bounded, lessThan(.03));
        expect((plane.at - previous).distance, greaterThan(.1));
        if (bounded > .01) turned = true;
        previousYaw = plane.pursuitHeading;
        if (i < 60) {
          expect(run.huntsTrain(plane), isFalse);
          expect(run.track.distanceTo(plane.at), greaterThan(40));
        }
        if (run.effects.any((e) => e.cue == Cue.rearStrafe && e.age == 0)) {
          burstTimes.add(run.elapsed);
        }
        impacts.addAll(
          run.effects.where(
            (effect) =>
                effect.age == 0 &&
                (effect.cue == Cue.gunHit || effect.cue == Cue.trainHit),
          ),
        );
      }

      expect(plane.onRails, isFalse);
      expect(plane.progress, 0);
      expect(turned, isTrue);
      expect(gun.hull, Tower.maxHull - (type == Contact.scout ? 9 : 14));
      expect(burstTimes, hasLength(10));
      for (final start in [0, 5]) {
        for (var i = start + 1; i < start + 5; i++) {
          expect(burstTimes[i] - burstTimes[i - 1], closeTo(.075, .02));
        }
      }
      expect(impacts.first.cue, Cue.gunHit);
      final trainHits = impacts.where((effect) => effect.cue == Cue.trainHit);
      expect(trainHits.length, greaterThan(1));
      expect(trainHits.map((effect) => effect.coachIndex), everyElement(1));
      expect(run.trainHull, maxTrainHull - (type == Contact.scout ? 2 : 6));
    });
  }

  test('a pursuit reserve enters with room between its two aircraft', () {
    final run = Operation(mission: switchyard)..dispatch();
    final quietDistrict = (switchyard.waves[1].at + switchyard.waves[2].at) / 2;
    var pair = <Bogey>[];
    for (var frame = 0; frame < 60 * 125 && pair.isEmpty; frame++) {
      // Hold in the quiet district behind the third wave marker.
      run.distance = quietDistrict;
      run.tick(1 / 60);
      pair = run.contacts.where((unit) => unit.rearPursuit).toList();
      run.contacts.clear();
      run.audioEvents.clear();
    }
    expect(pair, hasLength(2));
    expect((pair[0].at - pair[1].at).distance, greaterThan(35));
    expect(pair.map((unit) => unit.progress), everyElement(0));
  });

  test('scouts on the same heading bank apart instead of sharing a track', () {
    final run =
        Operation(
            mission: railYard(chart: const Rect.fromLTRB(-85, -400, 1600, 450)),
          )
          ..dispatch()
          ..distance = 480;
    const origin = Offset(170, 98);
    final first = Bogey(816, Lane.lower, Contact.scout, rearPursuit: true)
      ..pursuit = origin;
    final second = Bogey(817, Lane.lower, Contact.scout, rearPursuit: true)
      ..pursuit = origin;
    run.contacts.addAll([first, second]);
    step(run, 1.15);
    expect((first.at - second.at).distance, greaterThan(26));
    expect(first.pursuitHeading, lessThan(second.pursuitHeading));
    expect(first.motionSpeed, greaterThan(50));
    expect(second.motionSpeed, greaterThan(50));
  });

  test('a rear scout sweeps the district before finding the train', () {
    final run = Operation(mission: railYard())
      ..dispatch()
      ..distance = 480;
    final plane = Bogey(29, Lane.lower, Contact.scout, rearPursuit: true)
      ..pursuit = const Offset(170, 98);
    run.contacts.add(plane);
    var lastHeading = plane.pursuitHeading;
    for (var i = 0; i < 5 * 60; i++) {
      run.tick(1 / 60);
      expect(run.huntsTrain(plane), isFalse);
      expect(plane.windup, 0);
      expect(run.track.distanceTo(plane.at), greaterThan(45));
      final turn = plane.pursuitHeading - lastHeading;
      expect(math.atan2(math.sin(turn), math.cos(turn)).abs(), lessThan(.027));
      lastHeading = plane.pursuitHeading;
      if (i == 32) {
        expect(
          plane.pursuitHeading.abs(),
          inInclusiveRange(.08, .26),
          reason: 'the patrol begins turning before the old branch point',
        );
      }
    }
    expect((plane.at - const Offset(170, 98)).distance, greaterThan(215));
    expect(plane.motionSpeed, greaterThan(Contact.scout.speed * 1.5));
    step(run, 4);
    expect(run.huntsTrain(plane), isTrue);
    expect(run.trainHull, maxTrainHull);
    expect(plane.progress, 0);
  });

  test('rear aircraft can divert to a gun beyond their old approach cone', () {
    final run =
        Operation(
            mission: railYard(
              pad: const Offset(315, 215),
              chart: const Rect.fromLTRB(-85, -280, 1600, 370),
            ),
          )
          ..place(0, Gun.lance)
          ..dispatch()
          ..distance = 480;
    final plane = Bogey(29, Lane.lower, Contact.scout, rearPursuit: true)
      ..pursuit = const Offset(152, 49);
    run.contacts.add(plane);
    run.tick(1 / 60);
    final gun = run.towers[0]!;
    expect(plane.demolitionTarget, same(gun));
    expect(plane.windup, 0);

    var armed = 0.0;
    var approachSpeed = 0.0;
    for (var i = 0; i < 600 && gun.hull == Tower.maxHull; i++) {
      run.tick(1 / 60);
      if (plane.windup == 0 && armed == 0) {
        approachSpeed = math.max(approachSpeed, plane.motionSpeed);
      } else if (plane.windup > 0) {
        armed = math.max(armed, plane.windup);
      }
    }
    expect(armed, greaterThan(1.8));
    expect(gun.hull, lessThan(Tower.maxHull));
    expect(plane.motionSpeed, lessThan(approachSpeed));
    expect(run.trainHull, maxTrainHull);
  });

  test(
    'the final aircraft can clear the round at a terminal near the map edge',
    () {
      final mission = railYard(
        chart: const Rect.fromLTRB(-85, -220, 1418, 220),
        waves: const [Wave(0, 'Clear', [])],
      );
      for (final (type, rear) in [
        (Contact.interceptor, false),
        (Contact.interceptor, true),
        (Contact.scout, true),
      ]) {
        for (final (offset, heading) in [
          (const Offset(-100, 0), 0.0),
          (const Offset(-20, 30), math.pi / 2),
        ]) {
          final run = Operation(mission: mission)..dispatch();
          run.distance = run.berthEnd;
          run.contacts.add(
            Bogey(22, Lane.upper, type, rearPursuit: rear)
              ..pursuit = mission.exit + offset
              ..pursuitHeading = heading,
          );

          run.tick(1 / 60);
          expect(run.phase, Phase.running);
          expect(run.imminentBreach, isNotNull);
          step(run, 15);
          expect(run.contacts, isEmpty, reason: '$type at $offset');
          expect(run.integrity, maxGate - type.breach);
          expect(run.phase, Phase.won);
        }
      }
    },
  );

  test(
    'a required relay can be powered after docking to finish a clear round',
    () {
      final mission = railYard(
        waves: const [Wave(0, 'Clear', [])],
        facility: Facility.requiredScan,
        facilityPoint: const Offset(620, 0),
      );
      final run = Operation(mission: mission)..dispatch();
      expect(run.canUseFacility, isFalse);
      run.distance = run.berthEnd;
      run.tick(1 / 60);
      expect(run.phase, Phase.running);
      expect(run.contacts, isEmpty);
      expect(run.canUseFacility, isTrue);
      run.useFacility();
      run.tick(1 / 60);
      expect(run.relayOnline, isTrue);
      expect(run.phase, Phase.won);
    },
  );

  test('a damaged train without trackside guns can be disabled first', () {
    final run = Operation(hull: 70)..dispatch();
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
