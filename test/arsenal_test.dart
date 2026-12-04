import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';

import 'rail_combat_test.dart' show railYard;

Bogey contact(int id, Contact type, Offset at) => Bogey(
  id,
  Lane.upper,
  type,
  path: RailPath([at, at + const Offset(3200, 0)]),
  interceptAfter: 3200,
);

void advance(Operation run, double seconds) {
  for (var i = 0; i < (seconds * 90).round(); i++) {
    run.tick(1 / 90);
  }
}

void fireAt(Operation run, Bogey target, Gun gun, {int mark = 1}) {
  run.rounds.add(
    Round(
      target.at - const Offset(15, 0),
      target,
      gun,
      Order.hull,
      .01,
      mark: mark,
    ),
  );
  run.tick(.02);
}

void main() {
  test('Phalanx leads a crossing target and each shot stays straight', () {
    final run = Operation()..place(0, Gun.phalanx);
    final gun = run.towers[0]!;
    final start = gun.at + const Offset(84, -32);
    final target = Bogey(
      90,
      Lane.upper,
      Contact.armor,
      path: RailPath([start, start + const Offset(0, 3200)]),
    );
    run
      ..contacts.add(target)
      ..dispatch()
      ..designate(target);
    for (var i = 0; i < 45 && run.rounds.isEmpty; i++) {
      run.tick(1 / 90);
    }
    final first = run.rounds.single;
    final initialAim = gun.aim;
    expect(first.order, Order.drive);
    expect(first.endpoint.dy, greaterThan(target.drivePoint.dy));
    expect(first.course, first.launchHeading);
    final before = first.point;
    advance(run, .06);
    final travel = first.point - before;
    expect(travel.distance, greaterThan(0));
    expect(travel.direction, closeTo(first.launchHeading, .0001));
    expect(first.course, first.launchHeading);
    advance(run, .34);
    expect(gun.aim, greaterThan(initialAim));
    advance(run, .56);
    expect(target.hp, target.maxHp);
    expect(target.driveWear, greaterThan(0));
  });

  test(
    'Phalanx leads the nearest rail car even when the engine is out of range',
    () {
      final run = Operation(mission: railYard())..place(0, Gun.phalanx);
      final gun = run.towers[0]!;
      final start = gun.at + const Offset(0, 18);
      final consist = contact(90, Contact.railPursuit, start)..progress = 141;
      run
        ..contacts.add(consist)
        ..dispatch();
      expect((consist.drivePoint - gun.at).distance, greaterThan(gun.range));
      for (var i = 0; i < 35 && run.rounds.isEmpty; i++) {
        run.tick(1 / 90);
      }
      final shot = run.rounds.single;
      expect(
        shot.endpoint.dx,
        greaterThan(consist.hitPointFrom(gun.at, drive: true).dx),
      );
      expect(shot.endpoint.dx, lessThan(consist.at.dx));
      expect(shot.course, shot.launchHeading);
      advance(run, .35);
      expect(consist.hp, consist.maxHp);
      expect(consist.driveWear, greaterThan(0));
    },
  );

  test('Phalanx fires until empty, reloads, and picks up the next target', () {
    final run = Operation(mission: railYard())..place(0, Gun.phalanx);
    final gun = run.towers[0]!;
    final front = contact(90, Contact.scout, gun.at + const Offset(48, 0));
    run
      ..contacts.add(front)
      ..dispatch();

    final shots = <Round, double>{};
    for (var frame = 0; frame < 450; frame++) {
      front.progress = 0;
      run.tick(1 / 90);
      for (final round in run.rounds.where(
        (round) => round.gun == Gun.phalanx,
      )) {
        shots.putIfAbsent(round, () => frame / 90);
      }
    }
    final times = shots.values.toList();
    expect(times.length, greaterThan(Gun.phalanxMagazine));
    for (var i = 1; i < Gun.phalanxMagazine; i++) {
      expect(times[i] - times[i - 1], closeTo(Gun.phalanxShotInterval, 1 / 90));
    }
    expect(
      times[Gun.phalanxMagazine] - times[Gun.phalanxMagazine - 1],
      closeTo(Gun.phalanxReloadTime, 1 / 90),
    );
    expect(front.driveWear, .30);
    expect(front.hp, front.maxHp);

    front.progress = 200;
    final side = contact(91, Contact.armor, gun.at + const Offset(47, 62));
    run.contacts.add(side);
    advance(run, .75);
    expect(gun.tracking, same(side));
    expect(gun.aim, greaterThan(.55));
    expect(side.driveWear, greaterThan(0));
  });

  test('Phalanx wear persists past its range and caps below Aim Drive', () {
    for (final (type, cap) in [(Contact.scout, .30), (Contact.armor, .20)]) {
      final run = Operation()..place(0, Gun.phalanx);
      final gun = run.towers[0]!;
      final target = contact(90, type, gun.at + const Offset(35, 0));
      run
        ..contacts.add(target)
        ..dispatch();
      advance(run, .45);
      final earlyWear = target.driveWear;
      expect(earlyWear, greaterThan(0));
      expect(earlyWear, lessThan(cap));
      advance(run, .45);
      expect(target.driveWear, greaterThan(earlyWear));
      expect(target.driveWear, lessThan(cap));
      advance(run, .75);
      expect(target.driveWear, cap);
      expect(target.hp, target.maxHp);
      expect(target.disabled, isFalse);
      run.railOrder = Order.drive;
      advance(run, 4);
      expect((target.at - gun.at).distance, greaterThan(gun.range));
      expect(target.motionSpeed, closeTo(type.speed * (1 - cap), 1e-8));
      expect(target.driveWear, cap);
      expect(target.driveFactor, greaterThan(.6));
    }
  });

  test('Mk III and IV artillery ignite and overlapping burns do not stack', () {
    final run = Operation()..dispatch();
    final target = contact(90, Contact.armor, const Offset(410, 360));
    target.hp = 500;
    run.contacts.add(target);
    fireAt(run, target, Gun.mortar, mark: 2);
    expect(run.incendiaryPatches, isEmpty);
    fireAt(run, target, Gun.mortar, mark: 3);
    final mortar = run.incendiaryPatches.single;
    expect(mortar.gun, Gun.mortar);
    fireAt(run, target, Gun.rocket, mark: 4);
    expect(run.incendiaryPatches, hasLength(2));
    final rocket = run.incendiaryPatches.last;
    expect(rocket.radius, lessThan(mortar.radius));
    expect(rocket.remaining, lessThan(mortar.remaining));
    final before = target.hp;
    run.paused = true;
    advance(run, .4);
    expect(target.hp, before);
    run.paused = false;
    advance(run, .26);
    expect(before - target.hp, closeTo(rocket.damage, .001));
    advance(run, 3.1);
    expect(run.incendiaryPatches, isEmpty);
  });

  test(
    'Flechette launches three distinct darts and stops on the first hull',
    () {
      final run = Operation()..place(0, Gun.flechette);
      final tower = run.towers[0]!;
      final front = contact(90, Contact.scout, tower.at + const Offset(45, 0));
      final rear = contact(91, Contact.scout, tower.at + const Offset(75, 0));
      run
        ..contacts.addAll([rear, front])
        ..dispatch()
        ..designate(rear);
      tower.charge = 1;
      run.tick(.01);
      expect(run.rounds, hasLength(3));
      expect(run.rounds.map((shot) => shot.course).toSet(), hasLength(3));
      expect(
        run.effects.where((event) => event.cue == Cue.flechette),
        hasLength(1),
      );
      advance(run, .22);
      expect(front.hp, front.maxHp - 39);
      expect(rear.hp, rear.maxHp);
      expect(run.rounds, isEmpty);
    },
  );

  test('a fast dart hits a trailing carriage before its intended target', () {
    final run = Operation()..dispatch();
    final rail = RailPath(const [Offset(0, 260), Offset(1300, 260)]);
    final train = Bogey(90, Lane.upper, Contact.railBattery, path: rail)
      ..progress = 500;
    final car = train.bodies.last.$1;
    final target = contact(91, Contact.scout, car + const Offset(0, 65));
    final origin = car - const Offset(0, 31);
    final shot = Round(origin, target, Gun.flechette, Order.hull, .4);
    run.contacts.addAll([target, train]);
    run.rounds.add(shot);

    run.tick(.08);

    expect(train.hp, train.maxHp - 13);
    expect(target.hp, target.maxHp);
    expect(run.rounds, isEmpty);
    expect(shot.point.dy, lessThan(car.dy));
  });

  test('rocket requires Weapons and resolves once at a lost target', () {
    final run = Operation()..place(0, Gun.rocket);
    final tower = run.towers[0]!;
    final target = contact(90, Contact.armor, tower.at + const Offset(130, 0));
    final other = contact(91, Contact.scout, tower.at + const Offset(190, 95));
    run
      ..contacts.addAll([target, other])
      ..dispatch()
      ..designate(target);
    tower.charge = 1;
    run.tick(.02);
    expect(run.rounds, isEmpty);
    run.transfer(Power.guns);
    run.tick(.02);
    final shot = run.rounds.single;
    final initialPoint = shot.point;
    run.paused = true;
    advance(run, .2);
    expect(shot.point, initialPoint);
    run.paused = false;
    target.alive = false;
    advance(run, 1.9);
    expect(run.rounds, isEmpty);
    final burst = run.audioEvents.singleWhere(
      (event) => event.cue == Cue.rocketImpact,
    );
    expect((burst.at - shot.guidance).distance, lessThanOrEqualTo(8));
    expect(other.hp, other.maxHp);
  });

  test('shield carrier protection does not stack and Arc cuts it', () {
    final run = Operation()..dispatch();
    final at = const Offset(350, 350);
    final ally = contact(90, Contact.ram, at);
    final ward = contact(91, Contact.ward, at + const Offset(0, 30));
    final second = contact(92, Contact.ward, at + const Offset(0, 55));
    run.contacts.addAll([ally, ward, second]);

    fireAt(run, ally, Gun.repeater);
    expect(ally.hp, closeTo(ally.maxHp - 7.2, .0001));
    fireAt(run, ward, Gun.arc);
    expect(run.isScreening(ward), isFalse);
    expect(run.isScreening(second), isFalse);
    final before = ally.hp;
    fireAt(run, ally, Gun.repeater);
    expect(ally.hp, before - 10);
  });

  test('tender uses a limited reserve and cannot heal a tender', () {
    final run = Operation()..dispatch();
    final at = const Offset(350, 350);
    final ally = contact(90, Contact.jammer, at)..hp = 10;
    final tender = contact(91, Contact.tender, at + const Offset(0, 15))
      ..hp = 5;
    run.contacts.addAll([ally, tender]);

    advance(run, 8);
    expect(ally.hp, 34);
    expect(tender.hp, 5);
    expect(tender.repairReserve, 0);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.repairLink),
      hasLength(6),
    );
  });

  for (final mark in [1, 2, 3]) {
    for (final order in Order.values) {
      test(
        'a Mk $mark winch holds $mark distinct contacts in ${order.name} aim',
        () {
          final run = Operation(supplies: 220)..place(0, Gun.tether);
          final tower = run.towers[0]!;
          tower.level = mark;
          final targets = [
            for (var i = 0; i < 4; i++)
              contact(
                90 + i,
                Contact.armor,
                tower.at + Offset(64.0, (i - 1) * 4.0),
              ),
          ];
          run.contacts.addAll(targets);
          run
            ..railOrder = order
            ..dispatch()
            ..designate(targets.first);
          tower.charge = 1;
          var peak = 0;
          for (var i = 0; i < 360; i++) {
            run.contacts.removeWhere((unit) => !targets.contains(unit));
            run.tick(1 / 90);
            final held = targets
                .where((unit) => unit.tetherOwner == tower)
                .length;
            if (held > peak) peak = held;
            final reserved = run.rounds
                .where((round) => round.mount == tower)
                .length;
            expect(held + reserved, lessThanOrEqualTo(mark));
          }
          expect(peak, mark);
          run.recover(tower.pad);
          run.tick(.02);
          expect(targets.every((unit) => unit.tetherPost == null), isTrue);
        },
      );
    }
  }

  test(
    'Repeater Drive aim retains damage and temporarily staggers a survivor',
    () {
      for (final order in Order.values) {
        final run = Operation()..dispatch();
        final survivor = contact(91, Contact.armor, const Offset(350, 350));
        run.contacts.add(survivor);
        for (var i = 0; i < 4; i++) {
          run.rounds.add(
            Round(
              survivor.at - const Offset(15, 0),
              survivor,
              Gun.repeater,
              order,
              .01,
            ),
          );
          run.tick(.02);
        }
        expect(survivor.hp, survivor.maxHp - 12);
        expect(survivor.disabled, isFalse);
        expect(survivor.driveFactor, order == Order.drive ? .60 : 1);
        advance(run, .7);
        expect(survivor.driveFactor, 1);
      }
    },
  );

  test('Flechette drive volleys can stagger without changing dart damage', () {
    for (final order in Order.values) {
      final run = Operation()..place(0, Gun.flechette);
      final tower = run.towers[0]!;
      final survivor = contact(
        91,
        Contact.armor,
        tower.at + const Offset(47, 0),
      );
      run.contacts.add(survivor);
      run
        ..railOrder = order
        ..dispatch()
        ..designate(survivor);
      tower.charge = 1;
      advance(run, .15);
      expect(survivor.hp, survivor.maxHp - 15);
      expect(survivor.driveStagger > 0, order == Order.drive);
    }
  });

  test('a tether slows a charging ram and a refit holds it longer', () {
    final run = Operation()..dispatch();
    final survivingRam = contact(91, Contact.ram, const Offset(350, 350))
      ..hp = 52;
    run.contacts.add(survivingRam);
    fireAt(run, survivingRam, Gun.repeater);
    expect(survivingRam.driveFactor, 1.65);
    fireAt(run, survivingRam, Gun.tether, mark: 3);
    expect(survivingRam.driveFactor, .48);
    expect(survivingRam.tetherRemaining, 2);
    advance(run, 2.1);
    expect(survivingRam.driveFactor, 1.65);
    expect(survivingRam.tetherPost, isNull);
  });
}
