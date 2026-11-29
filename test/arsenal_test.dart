import 'package:flutter_test/flutter_test.dart';
import 'package:iron_meridian/operation.dart';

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
