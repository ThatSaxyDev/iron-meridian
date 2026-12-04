import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';

Mission railYard({
  bool fork = false,
  List<Wave>? waves,
  Offset pad = const Offset(391, 70),
  Rect chart = const Rect.fromLTRB(-85, -220, 1600, 220),
  Facility? facility,
  Offset? facilityPoint,
}) {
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
    chart: chart,
    facility: facility,
    facilityPoint: facilityPoint,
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
    pads: [pad, const Offset(100, -100)],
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
  test('carriage positions follow progress and route changes', () {
    final mission = railYard(fork: true);
    var track = mission.track;
    final unit = Bogey(
      1,
      Lane.upper,
      Contact.railBattery,
      path: track,
      railRoute: () => track,
    )..progress = 420;
    final offset = RailStock.battery.carOffsets.last;

    Offset lastCar() => unit.bodies.last.$1;
    final first = lastCar();
    expect(first, track.sample(unit.progress - offset).$1);
    expect(unit.hitPointFrom(first), first);
    expect(
      unit.hitPointFrom(first, advance: 15),
      track.sample(unit.progress - offset + 15).$1,
    );

    track = mission.bypass!;
    final switched = lastCar();
    expect(switched, isNot(first));
    expect(switched, track.sample(unit.progress - offset).$1);
    expect(unit.hitPointFrom(switched), switched);

    unit.progress += 30;
    expect(lastCar(), isNot(switched));
    expect(lastCar(), track.sample(unit.progress - offset).$1);
  });

  test('a surviving Aster pursuit gun can rearm and hit twice', () {
    final finale = campaignMissions.singleWhere(
      (mission) => mission.id == 'aster-station',
    );
    final run = Operation(mission: finale)
      ..dispatch()
      ..distance = 370;
    railUnit(run, Contact.railPursuit, 286);
    for (var tick = 0; tick < 8 * 90; tick++) {
      run.tick(1 / 90);
    }
    expect(
      run.audioEvents.where((event) => event.cue == Cue.railFire),
      hasLength(2),
    );
    expect(run.trainHull, 82);
    expect(run.railReloadTime(RailStock.pursuit), 4.5);
    expect(
      Operation(mission: switchyard).railReloadTime(RailStock.pursuit),
      6.4,
    );
  });

  test('each campaign leg ramps its depot wave toward the finale', () {
    for (final mission in campaignMissions) {
      expect(mission.waves.first.rail, isEmpty, reason: mission.id);
      expect(
        mission.waves[1].rail.map((column) => column.formation.length),
        orderedEquals([7, 5]),
        reason: mission.id,
      );
      final totals = [
        for (final wave in mission.waves.skip(1))
          wave.rail.fold(0, (sum, column) => sum + column.formation.length),
      ];
      expect(totals.first, 12, reason: mission.id);
      expect(totals.last, 50, reason: mission.id);
      for (var i = 1; i < totals.length; i++) {
        expect(
          totals[i],
          greaterThan(totals[i - 1]),
          reason: '${mission.id} raid ${i + 1}',
        );
      }
      for (final wave in mission.waves.skip(2)) {
        final reason = '${mission.id} / ${wave.name}';
        expect(wave.rail, hasLength(3), reason: reason);
        expect(
          wave.rail.map((column) => column.ahead),
          orderedEquals([0, .25, .50]),
          reason: reason,
        );
      }
    }
  });

  test('Switchyard releases the second raid groups from the depot in order', () {
    final run = Operation(mission: switchyard)..dispatch();
    final entrants = <int, double>{};
    final releaseTimes = <double>[];
    final types = <Contact>[];
    final groups = switchyard.waves[1].rail;
    final expected = groups.expand((group) => group.formation).toList();
    var overlapsRoads = false;
    var pursuesBetweenRaids = false;
    for (
      var step = 0;
      step < 175 * 90 && entrants.length < expected.length;
      step++
    ) {
      run.tick(1 / 90);
      if (run.wave < 2) {
        expect(run.railArrivals, isEmpty);
      } else if (run.railArrivals.firstOrNull case final arrival?) {
        expect(arrival.at, switchyard.track.points.first);
      }
      final newUnits = run.contacts
          .where((unit) => unit.onRails && !entrants.containsKey(unit.id))
          .toList();
      for (final unit in newUnits) {
        expect(run.wave, 2);
        expect(run.distance, greaterThanOrEqualTo(switchyard.waves[1].at));
        entrants[unit.id] = unit.progress;
        releaseTimes.add(run.elapsed);
        types.add(unit.type);
        final roads = run.contacts.any((contact) => !contact.onRails);
        overlapsRoads |= roads;
        pursuesBetweenRaids |= !roads;
      }
      // Clear contacts to model a defense that finishes each road column early.
      run.contacts.removeWhere(
        (unit) =>
            unit.onRails ||
            run.wave < 2 ||
            releaseTimes.isNotEmpty && run.elapsed > releaseTimes.first + 12,
      );
    }
    expect(entrants, hasLength(expected.length));
    expect(entrants.values, everyElement(inInclusiveRange(0, 1)));
    expect(types, expected);
    expect(releaseTimes[7] - releaseTimes[6], greaterThan(4));
    expect(overlapsRoads, isTrue);
    expect(pursuesBetweenRaids, isTrue);
  });

  test('a depot ram can reach the rear coach before the third raid', () {
    for (final mission in [switchyard, campaignMissions[1]]) {
      final run = Operation(mission: mission)..dispatch();
      for (
        var step = 0;
        step < 100 * 90 && run.trainHull == maxTrainHull;
        step++
      ) {
        run.tick(1 / 90);
        run.contacts.removeWhere((unit) => !unit.onRails);
      }
      expect(run.wave, 2, reason: mission.name);
      expect(run.trainHull, maxTrainHull - 9, reason: mission.name);
    }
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

  test(
    'a fast engine passes living stock and wrecks retain their position',
    () {
      final run = Operation(mission: railYard())
        ..dispatch()
        ..distance = 1100;
      final lead = railUnit(run, Contact.railBreaker, 300);
      final following = railUnit(run, Contact.railRam, 244, id: 101);
      advance(run, 2);
      expect(following.progress, closeTo(360, .02));
      expect(following.at.dy, lead.at.dy);
      expect((following.at - lead.at).distance, lessThan(lead.type.radius));

      run.rounds.add(
        Round(lead.at, following, Gun.lance, Order.hull, .01, damageScale: 8),
      );
      advance(run, .02);
      expect(run.railWrecks, hasLength(1));
      final wreck = run.railWrecks.single;
      expect(wreck.kind, Contact.railRam);
      expect(wreck.at, following.at);
      expect(wreck.at.dy, 0);
      final moving = lead.progress;
      run.paused = true;
      advance(run, 2);
      expect(lead.progress, moving);
      expect(run.railWrecks, hasLength(1));
      run.paused = false;
      advance(run, .3);
      expect(run.railWrecks, hasLength(1));
      expect(lead.progress, closeTo(moving + 10.5, .02));
      advance(run, .5);
      expect(run.railWrecks, isEmpty);
      expect(lead.progress, closeTo(moving + 28, .02));
    },
  );

  test('two engines overlap and pass an aiming battery on the rail', () {
    final run = Operation(mission: railYard(), supplies: 150)
      ..place(0, Gun.repeater)
      ..dispatch()
      ..distance = 1000;
    final battery = railUnit(run, Contact.railBattery, 420);
    final first = railUnit(run, Contact.railRam, 421, id: 101);
    final second = railUnit(run, Contact.railRam, 416, id: 102);
    advance(run, .2);
    expect(battery.demolitionTarget, same(run.towers[0]));
    expect(battery.progress, closeTo(420 + 41 * .85 * .2, .02));
    expect(first.at.dy, battery.at.dy);
    expect(second.at.dy, battery.at.dy);
    expect(first.progress, greaterThan(battery.progress));
    expect((second.at - battery.at).distance, lessThan(1));
    advance(run, 1.8);
    expect(second.progress, closeTo(532, .02));
    expect(run.towers[0]!.hull, Tower.maxHull - 22);
  });

  test('ready depot groups share a departure timer', () {
    final run =
        Operation(
            mission: railYard(
              waves: const [
                Wave(
                  0,
                  'Depot assault',
                  [],
                  rail: [
                    RailColumn(0, [Contact.railRam], headway: 1.65),
                    RailColumn(0, [Contact.railPursuit]),
                  ],
                ),
              ],
            ),
          )
          ..dispatch()
          ..distance = 500;
    advance(run, .02);
    expect(run.contacts.single.type, Contact.railRam);
    final next = run.railArrivals.single;
    expect(next.opensIn(run.elapsed), closeTo(1.65, .02));
    advance(run, 1.5);
    expect(run.contacts, hasLength(1));
    advance(run, .2);
    expect(run.contacts.last.type, Contact.railPursuit);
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
      expect(mortars.$2 / mortars.$1, greaterThan(mixed.$2 / mixed.$1));
      expect(mixed.$3, greaterThan(mortars.$3));
    },
  );

  test('powered roof gun stops two rams and takes hits from four', () {
    for (final count in [2, 4]) {
      final run = Operation(mission: railYard())
        ..dispatch()
        ..distance = 750
        ..transfer(Power.guns);
      for (var i = 0; i < count; i++) {
        railUnit(run, Contact.railRam, 320.0 - i * 85, id: 100 + i);
      }

      advance(run, 34);

      expect(run.contacts, isEmpty);
      expect(run.destroyed, 2);
      final hits = run.audioEvents.where((event) => event.cue == Cue.trainHit);
      expect(hits, hasLength(count - 2));
      expect(run.trainHull, count == 2 ? maxTrainHull : maxTrainHull - 18);
    }
  });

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
    expect(battery.motionSpeed, closeTo(Contact.railBattery.speed * .85, .02));
    expect(lead.progress, greaterThan(500));
    expect(tower.hull, Tower.maxHull);
    advance(run, 1.7);
    expect(tower.hull, Tower.maxHull - 22);
    expect(battery.reload, greaterThan(0));
    expect(battery.motionSpeed, closeTo(Contact.railBattery.speed, .02));
    expect(run.trainHull, maxTrainHull);
  });

  test('the lead gun train winds up, and a tether interrupts its shot', () {
    final run = Operation(mission: railYard())
      ..dispatch()
      ..distance = 600;
    final gun = railUnit(run, Contact.railPursuit, 480);
    advance(run, .6);
    expect(gun.railAttackingTrain, isTrue);
    expect(gun.windup, greaterThan(0));
    expect(gun.motionSpeed, closeTo(Contact.railPursuit.speed * .85, .02));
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

  test('both branches can enter the shared rail and breach early', () {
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
    expect(cutoff.progress, closeTo(altJoin - 32 + 58 * 41 / 90, .02));
    expect(cutoff.progress + cutoff.railStock!.nose, greaterThan(altJoin));
    expect(cutoff.pose, alt.sample(cutoff.progress));
    expect(mainLead.progress, greaterThan(mainJoin + 20));
    advance(run, 35);
    expect(run.trainHull, maxTrainHull);
    expect(
      run.integrity,
      maxGate - Contact.railRam.breach - Contact.railBreaker.breach,
    );
    expect(run.docked, isFalse);
  });
}
