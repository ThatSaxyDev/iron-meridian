import 'dart:math' as math;

import 'package:iron_freight/gameplay/chart/console_map.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'every chart has usable opening batteries and continuous rail geometry',
    () {
      final layouts = <List<Offset>>[];
      for (final mission in [saltland, ...campaignMissions]) {
        final origin = mission.track.points.first;
        final entry = mission.raidEntrances.first;
        expect(
          entry[Lane.upper]!.path.distanceTo(mission.pads[0]),
          lessThan(Gun.repeater.range),
          reason: mission.name,
        );
        expect(
          entry[Lane.lower]!.path.distanceTo(mission.pads[1]),
          lessThan(Gun.mortar.range),
          reason: mission.name,
        );
        expect(
          mission.pads.every(mission.chart.contains),
          isTrue,
          reason: mission.name,
        );
        if (mission != saltland) {
          expect(
            mission.pads.where((pad) => (pad - origin).distance < 270).length,
            lessThanOrEqualTo(2),
            reason: mission.name,
          );
        }
        for (final road in mission.raidEntrances.expand(
          (pair) => pair.values,
        )) {
          expect(mission.chart.contains(road.at), isTrue, reason: mission.name);
          expect(
            road.path.sample(road.path.total).$1,
            mission.exit,
            reason: mission.name,
          );
        }
        for (final route in [mission.track, ?mission.bypass]) {
          expect(route.sample(route.total).$1, mission.exit);
          for (var d = 1.0; d <= route.total; d += 1) {
            final (point, heading) = route.sample(d);
            final turn = heading - route.sample(d - 1).$2;
            final shortestTurn = math.atan2(math.sin(turn), math.cos(turn));
            expect(mission.chart.contains(point), isTrue, reason: mission.name);
            expect(shortestTurn.abs(), lessThan(.08), reason: mission.name);
          }
        }
        final shape = mission.track.points
            .map((point) => point - origin)
            .toList();
        expect(layouts, isNot(contains(equals(shape))), reason: mission.name);
        layouts.add(shape);
      }
    },
  );

  test(
    'the yard branches rejoin early and Harrow stays split across the ravine',
    () {
      expect(
        switchyard.sharedRailRunIn / switchyard.track.total,
        greaterThan(.36),
      );
      expect(
        viaduct.sharedRailRunIn / viaduct.track.total,
        inExclusiveRange(0, .15),
      );
    },
  );

  test('campaign silhouettes differ beyond translation and scale', () {
    final checked = <Mission>[];
    for (final mission in campaignMissions) {
      final layout = _shapeOf(mission);
      for (final previous in checked) {
        final other = _shapeOf(previous);
        final error = Iterable<int>.generate(
          layout.length,
        ).fold(0.0, (sum, i) => sum + (layout[i] - other[i]).distanceSquared);
        expect(
          math.sqrt(error / layout.length),
          greaterThan(.035),
          reason: '${mission.name} and ${previous.name}',
        );
      }
      checked.add(mission);
    }
  });

  test(
    'Salt Causeway leaves exposed runs and Freight Belt has yard coverage',
    () {
      final salt = campaignMissions.singleWhere((m) => m.id == 'salt-causeway');
      final freight = campaignMissions.singleWhere(
        (m) => m.id == 'freight-belt',
      );
      expect(_uncoveredDriveSeconds(salt, Gun.repeater), greaterThan(30));
      expect(_uncoveredDriveSeconds(freight, Gun.repeater), lessThan(14));
      expect(_uncoveredDriveSeconds(salt, Gun.mortar), greaterThan(16));
      expect(_uncoveredDriveSeconds(freight, Gun.mortar), lessThan(10));
    },
  );

  test('overview fits the full field and zoom preserves the cursor anchor', () {
    final map = ConsoleMap(() {})..onGameResize(Vector2(1440, 700));
    expect(map.visibleField, field);

    const cursor = Offset(465, 265);
    final anchor = map.toWorld(cursor);
    map.zoomAt(1.7, cursor);
    expect((map.toWorld(cursor) - anchor).distance, lessThan(.01));
    expect(map.visibleField.width, lessThan(field.width));

    final oldCenter = map.cameraCenter;
    map.pan(const Offset(-25, 17));
    expect(map.cameraCenter.dx, greaterThan(oldCenter.dx));
    map.pan(const Offset(-20000, 20000));
    expect(map.visibleField.right, closeTo(field.right, .01));
    expect(map.visibleField.top, closeTo(field.top, .01));

    map.overview();
    expect(map.zoom, 1);
    expect(map.visibleField, field);
  });

  test('Switchyard shows the opening cue without previewing gun range', () {
    final map = ConsoleMap(
      () {},
      createRun: () => Operation(mission: switchyard),
      compact: true,
    );

    expect(map.suggestedPad, 0);
    expect(map.padWithRange, isNull);
    expect(map.placementPreview, isNull);

    map.selectedPad = 0;
    expect(map.padWithRange, 0);
    expect(map.placementPreview, (0, Gun.repeater));

    map.selectedPad = null;
    expect(map.suggestedPad, 0);
    expect(map.padWithRange, isNull);
  });

  test('the placement cue advances after covering each approach', () {
    final map = ConsoleMap(() {});
    expect(map.suggestedPad, 0);
    map.run.place(2, Gun.repeater);
    expect(map.suggestedPad, 1);
    map.run.place(3, Gun.repeater);
    expect(map.suggestedPad, isNull);
  });
}

List<Offset> _shapeOf(Mission mission) {
  const samples = 24;
  final origin = mission.track.points.first;
  final width = (mission.exit - origin).distance;
  return [
    for (final path in [mission.track, ...mission.approaches])
      for (var i = 0; i <= samples; i++)
        (path.sample(path.total * i / samples).$1 - origin) / width,
  ];
}

double _uncoveredDriveSeconds(Mission mission, Gun gun) {
  var longest = 0.0;
  var uncovered = 0.0;
  for (var d = 0.0; d <= mission.track.total; d += 5) {
    final point = mission.track.sample(d).$1;
    final covered = mission.pads.any((pad) {
      final range = (pad - point).distance;
      return range <= gun.range &&
          (gun != Gun.mortar || range >= mortarMinimumRange);
    });
    uncovered = covered ? 0 : uncovered + 5;
    longest = math.max(longest, uncovered);
  }
  return longest / mission.velocity;
}
