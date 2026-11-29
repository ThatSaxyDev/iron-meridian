import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:iron_meridian/operation.dart';

Mission railYard({bool fork = false, List<Wave>? waves}) {
  final main = RailPath(
    const [
      Offset(0, 0),
      Offset(200, 0),
      Offset(460, 0),
      Offset(620, 0),
      Offset(900, 0),
      Offset(1400, 0),
    ],
    curved: true,
    switchNode: fork ? 1 : null,
  );
  return Mission(
    id: 'test-rail-yard',
    name: 'Test yard',
    from: 'Entry',
    to: 'Terminal',
    chart: const Rect.fromLTRB(-85, -220, 1600, 220),
    track: main,
    bypass: fork
        ? RailPath(
            const [
              Offset(0, 0),
              Offset(200, 0),
              Offset(460, 140),
              Offset(620, 0),
              Offset(900, 0),
              Offset(1400, 0),
            ],
            curved: true,
            switchNode: 1,
          )
        : null,
    switchNode: fork ? 1 : null,
    approaches: [
      for (final y in [-200.0, 200.0])
        RailPath([Offset(0, y), Offset(720, y), const Offset(1400, 0)]),
    ],
    pads: const [Offset(391, 70)],
    waves: waves ?? const [Wave(9999, 'No scheduled contacts', [])],
    sectors: const [],
  );
}

Bogey railUnit(
  Operation run,
  Contact type,
  double progress, {
  RailPath? track,
  int id = 100,
  bool cutoff = false,
}) {
  final unit = Bogey(
    id,
    Lane.upper,
    type,
    path: track ?? run.track,
    railCutoff: cutoff,
  )..progress = progress;
  run.contacts.add(unit);
  return unit;
}

void advance(Operation run, double time) {
  for (var i = 0; i < (time * 90).round(); i++) {
    run.tick(1 / 90);
  }
}

void main() {
  test(
    'each campaign leg starts depot waves in raid three and keeps sending them',
    () {
      for (final mission in campaignMissions) {
        expect(
          mission.waves.take(2).every((wave) => wave.rail.isEmpty),
          isTrue,
          reason: mission.id,
        );
        for (final wave in mission.waves.skip(2)) {
          final reason = '${mission.id} / ${wave.name}';
          expect(wave.rail, hasLength(3), reason: reason);
          final total = wave.rail.fold(
            0,
            (sum, column) => sum + column.formation.length,
          );
          expect(total, inInclusiveRange(20, 30), reason: reason);
          expect(
            wave.rail.map((column) => column.ahead),
            orderedEquals([0, .25, .50]),
            reason: reason,
          );
        }
      }
    },
  );

  test('Switchyard releases the third raid column from the depot in order', () {
    final run = Operation(mission: switchyard)..dispatch();
    final entrants = <int, double>{};
    final releaseTimes = <double>[];
    final types = <Contact>[];
    final groups = switchyard.waves[2].rail;
    final expected = groups.expand((group) => group.formation).toList();
    var overlapsRoads = false;
    var pursuesBetweenRaids = false;
    for (
      var step = 0;
      step < 175 * 90 && entrants.length < expected.length;
      step++
    ) {
      run.tick(1 / 90);
      if (run.wave < 3) {
        expect(run.railArrivals, isEmpty);
      } else if (run.railArrivals.firstOrNull case final arrival?) {
        expect(arrival.at, switchyard.track.points.first);
      }
      final newUnits = run.contacts
          .where((unit) => unit.onRails && !entrants.containsKey(unit.id))
          .toList();
      for (final unit in newUnits) {
        expect(run.wave, greaterThanOrEqualTo(3));
        expect(run.distance, greaterThanOrEqualTo(switchyard.waves[2].at));
        entrants[unit.id] = unit.progress;
        releaseTimes.add(run.elapsed);
        types.add(unit.type);
        final roads = run.contacts.any((contact) => !contact.onRails);
        overlapsRoads |= roads;
        pursuesBetweenRaids |= !roads && run.wave == 3;
      }
      // Clear contacts to model a defense that finishes each road column early.
      run.contacts.removeWhere(
        (unit) =>
            unit.onRails ||
            run.wave < 3 ||
            releaseTimes.isNotEmpty && run.elapsed > releaseTimes.first + 12,
      );
    }
    expect(entrants, hasLength(expected.length));
    expect(entrants.values, everyElement(inInclusiveRange(0, 1)));
    expect(types, expected);
    expect(releaseTimes[8] - releaseTimes[7], greaterThan(4));
    expect(releaseTimes[15] - releaseTimes[14], greaterThan(4));
    expect(overlapsRoads, isTrue);
    expect(pursuesBetweenRaids, isTrue);
  });

  for (final bypass in [false, true]) {
    test('a depot wave splits onto both branches (bypass: $bypass)', () {
      final run = Operation(
        mission: railYard(
          fork: true,
          waves: const [
            Wave(
              0,
              'Depot assault',
              [],
              rail: [
                RailColumn(0, [
                  Contact.railBreaker,
                  Contact.railRam,
                ], splitAfter: 1),
              ],
            ),
            Wave(9999, 'No further contacts', []),
          ],
        ),
      )..dispatch();
      // Open the track behind the coach with the switch still selectable.
      run.distance = 108;
      advance(run, .02);
      final leader = run.contacts.single;
      expect(leader.progress, lessThan(1));
      expect(run.canSwitch, isTrue);
      if (bypass) run.throwSwitch();
      expect(run.bypass, bypass);
      run.distance = 360;
      advance(run, 2.65);
      final cutoff = run.contacts.singleWhere((unit) => unit.railCutoff);
      expect(leader.route, same(run.track));
      expect(
        cutoff.route,
        same(bypass ? run.mission.track : run.mission.bypass),
      );
      expect(cutoff.progress, lessThan(run.mission.switchDistance));
      expect(
        leader.progress -
            leader.railStock!.tail -
            cutoff.progress -
            cutoff.railStock!.nose,
        greaterThanOrEqualTo(7.99),
      );
      expect(run.huntsTrain(cutoff), isFalse);
      while (run.integrity == maxGate && run.elapsed < 36) {
        run.tick(1 / 90);
      }
      expect(run.integrity, maxGate - Contact.railRam.breach);
      expect(run.docked, isFalse);
      expect(run.contacts.contains(cutoff), isFalse);
    });
  }

  test(
    'a cutoff behind the player holds for the berth and breaches the terminal',
    () {
      final run = Operation(mission: railYard(fork: true))..dispatch();
      final alternate = run.mission.bypass!;
      run.distance = run.track.total - 120;
      final cutoff = railUnit(
        run,
        Contact.railRam,
        alternate.total - 215,
        track: alternate,
        cutoff: true,
      );
      advance(run, 1.5);
      expect(run.integrity, maxGate);
      expect(run.trainHull, maxTrainHull);
      expect(run.contacts, contains(cutoff));
      advance(run, 20);
      expect(run.docked, isTrue);
      expect(run.trainHull, maxTrainHull);
      expect(run.integrity, maxGate - Contact.railRam.breach);
    },
  );

  test('a fast engine queues for living stock and moves through its wreck', () {
    final run = Operation(mission: railYard())
      ..dispatch()
      ..distance = 1100;
    final lead = railUnit(run, Contact.railBreaker, 300);
    final following = railUnit(run, Contact.railRam, 244, id: 101);
    advance(run, 1);
    final headway =
        lead.progress -
        lead.railStock!.tail -
        (following.progress + following.railStock!.nose);
    expect(headway, closeTo(8, .02));

    run.rounds.add(
      Round(following.at, lead, Gun.lance, Order.hull, .01, damageScale: 8),
    );
    advance(run, .02);
    expect(run.railWrecks, hasLength(1));
    final waiting = following.progress;
    run.paused = true;
    advance(run, 2);
    expect(following.progress, waiting);
    expect(run.railWrecks, hasLength(1));
    run.paused = false;
    advance(run, .3);
    expect(run.railWrecks, hasLength(1));
    expect(following.progress, greaterThan(waiting + 15));
    advance(run, .5);
    expect(run.railWrecks, isEmpty);
    expect(following.progress, greaterThan(waiting + 8));
  });

  test(
    'fortified trains cross an opening battery and mixed guns limit the leak',
    () {
      (int, int, int) defendDepot(List<Gun> guns) {
        final run = Operation(mission: switchyard, supplies: 140);
        final pads = [0, 1, run.mission.pads.length - 1];
        for (final (index, pad) in pads.indexed) {
          expect(run.place(pad, guns[index]), isTrue);
        }
        run.dispatch();
        final entrants = <int>{};
        final pastDepot = <int>{};
        var destroyed = 0;
        for (
          var step = 0;
          step < 190 * 60 && !run.terminal && run.wave < 4;
          step++
        ) {
          final defending = run.contacts.any(
            (unit) => unit.onRails && unit.progress < 390,
          );
          run.transfer(defending ? Power.guns : Power.drive);
          run.tick(1 / 60);
          // Exercise the same depot positions and power policy against just the
          // scheduled rail column. The campaign tests exercise both fronts.
          run.contacts.removeWhere((unit) => !unit.onRails);
          for (final unit in run.contacts) {
            entrants.add(unit.id);
            if (unit.progress > 500) pastDepot.add(unit.id);
          }
          destroyed += run.audioEvents
              .where(
                (event) =>
                    event.cue == Cue.kill && event.contact?.railStock != null,
              )
              .length;
          run.audioEvents.clear();
        }
        return (entrants.length, pastDepot.length, destroyed);
      }

      final mortars = defendDepot([Gun.mortar, Gun.mortar, Gun.mortar]);
      final mixed = defendDepot([Gun.lance, Gun.mortar, Gun.flechette]);
      expect(mortars.$1, greaterThanOrEqualTo(15));
      expect(mixed.$1, greaterThanOrEqualTo(15));
      expect(mortars.$2, greaterThanOrEqualTo(3));
      expect(mortars.$2, greaterThan(mixed.$2));
      expect(mixed.$3, greaterThan(mortars.$3));
    },
  );

  test('one ram damages the vulnerable last coach then retires', () {
    final run = Operation(mission: railYard(), hull: 20)
      ..dispatch()
      ..distance = 460;
    railUnit(run, Contact.railRam, 380);
    advance(run, .2);
    expect(run.trainHull, 11);
    expect(run.integrity, maxGate);
    expect(run.contacts, isEmpty);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.railCrash),
      hasLength(1),
    );
    final impact = run.audioEvents.singleWhere(
      (event) => event.cue == Cue.trainHit,
    );
    expect(impact.coachIndex, 1);
    expect(impact.value, -9);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.trainCritical),
      hasLength(1),
    );
    advance(run, .5);
    expect(run.trainHull, 11);
    railUnit(run, Contact.railRam, run.distance - 78, id: 101);
    advance(run, .3);
    expect(run.trainHull, 2);
    expect(
      run.audioEvents.where((event) => event.cue == Cue.trainCritical),
      hasLength(1),
    );
  });

  test('battery fire damages a pad to the side despite an engine ahead', () {
    final run = Operation(mission: railYard(), supplies: 150)
      ..place(0, Gun.repeater)
      ..dispatch()
      ..distance = 1000;
    final battery = railUnit(run, Contact.railBattery, 420);
    final lead = railUnit(run, Contact.railBreaker, 500, id: 101);
    final tower = run.towers[0]!;
    advance(run, .3);
    expect(battery.demolitionTarget, same(tower));
    expect(lead.progress, greaterThan(500));
    expect(tower.hull, Tower.maxHull);
    advance(run, 1.7);
    expect(tower.hull, Tower.maxHull - 22);
    expect(run.trainHull, maxTrainHull);
  });

  test('the lead gun train winds up, and a tether interrupts its shot', () {
    final run = Operation(mission: railYard())
      ..dispatch()
      ..distance = 600;
    final gun = railUnit(run, Contact.railPursuit, 495);
    advance(run, .7);
    expect(gun.railAttackingTrain, isTrue);
    expect(gun.windup, greaterThan(0));
    expect(run.trainHull, maxTrainHull);
    run.rounds.add(Round(gun.at, gun, Gun.tether, Order.hull, .01));
    advance(run, .8);
    expect(gun.railAttackingTrain, isFalse);
    expect(gun.windup, 0);
    expect(run.trainHull, maxTrainHull);
    advance(run, 2.5);
    expect(run.trainHull, maxTrainHull - 9);
  });

  test('the last coach clears the rail before a pursuer can breach', () {
    final run = Operation(mission: railYard())..dispatch();
    run.distance = run.track.total + 10;
    final pursuer = railUnit(run, Contact.railPursuit, run.track.total - 170)
      ..disabled = true;
    advance(run, 1);
    expect(run.berthing, isTrue);
    expect(run.docked, isFalse);
    expect(run.integrity, maxGate);
    expect(run.huntsTrain(pursuer), isTrue);
    advance(run, 17);
    expect(run.docked, isTrue);
    expect(
      run.distance - Operation.coachOffsets.last - 10.5,
      greaterThan(run.track.total),
    );
    expect(run.integrity, maxGate - (Contact.railPursuit.breach * .6).ceil());
    expect(run.trainHull, maxTrainHull);
  });

  test(
    'two branches merge in order and the leading cutoff can breach early',
    () {
      final run = Operation(mission: railYard(fork: true))
        ..dispatch()
        ..distance = 350;
      final alt = run.mission.bypass!;
      final mainJoin = run.mission.railJoinAt(run.track);
      final altJoin = run.mission.railJoinAt(alt);
      expect(mainJoin, lessThan(run.track.total - 300));
      final mainLead = railUnit(run, Contact.railBreaker, mainJoin + 20);
      final cutoff = railUnit(
        run,
        Contact.railRam,
        altJoin - 32,
        track: alt,
        id: 101,
      );
      advance(run, .45);
      expect(cutoff.progress + cutoff.railStock!.nose, lessThan(altJoin));
      expect(mainLead.progress, greaterThan(mainJoin + 20));
      advance(run, 35);
      expect(run.trainHull, maxTrainHull);
      expect(
        run.integrity,
        maxGate - Contact.railRam.breach - Contact.railBreaker.breach,
      );
      expect(run.docked, isFalse);
    },
  );
}
