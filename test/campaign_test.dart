import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:iron_freight/ui/rail_ui.dart';
import 'package:iron_freight/campaign/campaign_front.dart';
import 'package:flutter/material.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'dart:math' as math;

import 'package:iron_freight/campaign/campaign_progress.dart';
import 'package:iron_freight/audio/dispatch_audio.dart';
import 'package:iron_freight/app/iron_freight.dart';
import 'package:iron_freight/gameplay/dispatch/dispatch_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:iron_freight/gameplay/chart/console_map.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

import 'rail_playback_fake.dart';

void main() {
  testWidgets('primary command buttons stay white with visible focus', (
    tester,
  ) async {
    final manager = FocusManager.instance;
    final original = manager.highlightStrategy;
    manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => manager.highlightStrategy = original);

    final boundary = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 150,
                height: 48,
                child: CommandButton(
                  'Campaign',
                  onPressed: () {},
                  primary: true,
                  autofocus: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<(int, int)> buttonPixels() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final result = await tester.runAsync(() async {
        final image = await render.toImage();
        final bytes = (await image.toByteData())!;
        int redAt(int x, int y) => bytes.getUint8((y * image.width + x) * 4);
        final colors = (redAt(12, 24), redAt(3, 24));
        image.dispose();
        return colors;
      });
      return result!;
    }

    expect(await buttonPixels(), (255, 8));
    manager.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(await buttonPixels(), (255, 255));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(TextButton)));
    await tester.pumpAndSettle();
    final (fill, outline) = await buttonPixels();
    expect(fill, 255);
    expect(outline, lessThan(255));
    await mouse.removePointer();
  });

  testWidgets('main menu keeps the installed version at the bottom right', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    final release = Future.value(
      PackageInfo(
        appName: 'Iron Freight',
        packageName: 'space.kiishi.meridian',
        version: '1.0.0',
        buildNumber: '1',
      ),
    );
    final footer = find.byKey(const ValueKey('main-menu-build'));
    double? phoneSize;
    for (final (screen, padding) in [
      (const Size(320, 568), const FakeViewPadding()),
      (
        const Size(844, 390),
        const FakeViewPadding(left: 47, right: 47, bottom: 21),
      ),
      (const Size(1920, 1080), const FakeViewPadding()),
    ]) {
      tester.view.physicalSize = screen;
      tester.view.padding = padding;
      await tester.pumpWidget(
        MaterialApp(
          home: CampaignFront(
            release: release,
            muted: false,
            onPlan: () {},
            onTraining: () {},
            onToggleMute: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('IRON\nFREIGHT'), findsOneWidget);
      expect(find.bySemanticsLabel('Iron Freight'), findsOneWidget);
      expect(footer, findsOneWidget);
      expect(find.bySemanticsLabel('Version 1.0.0, build 1'), findsOneWidget);
      final bounds = tester.getRect(footer);
      expect(bounds.left, greaterThanOrEqualTo(padding.left));
      expect(bounds.right, lessThan(screen.width - padding.right));
      expect(bounds.right, greaterThan(screen.width - padding.right - 95));
      expect(
        bounds.bottom,
        closeTo(
          screen.height - padding.bottom - (screen.height < 450 ? 12 : 18),
          .1,
        ),
      );
      expect(
        tester.getRect(find.text('Campaign')).bottom,
        lessThan(bounds.top),
      );
      final size = tester.widget<Text>(footer).style!.fontSize!;
      phoneSize ??= size;
      if (screen.width >= 1920) expect(size, greaterThan(phoneSize));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'fresh Campaign briefs before the tutorial and skip opens the atlas',
    (tester) async {
      final prefs = _CampaignTestPreferences();
      await tester.pumpWidget(
        IronFreight(initialProgress: null, prefs: prefs, audio: silentAudio()),
      );
      final flame = find.byKey(const ValueKey('startup-flame'));
      for (
        var attempt = 0;
        attempt < 10 && flame.evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      expect(flame, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 4200));
      await tester.pump();

      expect(find.text('Field tutorial'), findsNothing);
      await tester.tap(find.text('Training'));
      await tester.pump();
      expect(find.text('Field tutorial'), findsOneWidget);
      expect(find.text('Free practice'), findsOneWidget);
      await tester.tap(find.text('Field tutorial'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Proceed'), findsOneWidget);
      expect(find.text('Cover the upper road'), findsNothing);
      await tester.tap(find.text('Skip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Free practice'), findsOneWidget);
      expect(prefs.tutorialSeen, isFalse);
      await tester.tap(find.text('Back'));
      await tester.pump();

      await tester.tap(find.text('Campaign'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Field tutorial'), findsOneWidget);
      expect(find.text('Cover the upper road'), findsNothing);
      expect(find.text('Enter operation'), findsNothing);

      await tester.tap(find.text('Proceed'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump();
      expect(find.text('Cover the upper road'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.tap(find.text('Skip tutorial'));
      await tester.pump();
      expect(find.text('Enter operation'), findsOneWidget);
      expect(prefs.tutorialSeen, isTrue);

      final menu = find.text('Main menu');
      await tester.tap(
        menu.evaluate().isNotEmpty ? menu : find.byTooltip('Main menu'),
      );
      await tester.pump();
      await tester.tap(find.text('Campaign'));
      await tester.pump();
      expect(find.text('Enter operation'), findsOneWidget);
    },
  );

  testWidgets('campaign keeps the menu score playing until deployment', (
    tester,
  ) async {
    final playback = RecordingPlayback();
    List<double> gains() => [
      for (final call in playback.calls)
        if (call.method == 'loop' &&
            (call.arguments as Map)['name'] == 'title_theme')
          (call.arguments as Map)['gain'] as double,
    ];

    await tester.pumpWidget(
      IronFreight(
        initialProgress: initialCampaign,
        prefs: _CampaignTestPreferences(),
        audio: DispatchAudio(playback: playback),
      ),
    );
    final flame = find.byKey(const ValueKey('startup-flame'));
    for (var attempt = 0; attempt < 10 && flame.evaluate().isEmpty; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(flame, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4200));
    await tester.pump();

    expect(gains(), hasLength(1));
    expect(gains().single, greaterThan(0));
    await tester.tap(find.text('Campaign'));
    await tester.pump();
    expect(find.text('Enter operation'), findsOneWidget);
    expect(gains(), hasLength(1));

    await tester.tap(find.text('Main menu'));
    await tester.pump();
    await tester.tap(find.text('Campaign'));
    await tester.pump();
    expect(gains(), hasLength(1));

    await tester.tap(find.text('Enter operation'));
    await tester.pump();
    expect(gains(), hasLength(2));
    expect(gains().last, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('campaign chart fills the phone and keeps deployment reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      left: 47,
      right: 47,
      bottom: 21,
    );
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    Mission? entered;
    final checkpoint = initialCampaign.finish(
      initialCampaign.open()..phase = Phase.won,
    );
    final branch = checkpoint.finish(checkpoint.open()..phase = Phase.won);
    await tester.pumpWidget(
      MaterialApp(
        home: CampaignAtlas(
          progress: branch,
          onDeploy: (mission) => entered = mission,
          onReplay: (_) {},
          onRepair: () {},
          onRestart: () {},
          onBack: () {},
        ),
      ),
    );

    final chart = find.byKey(const ValueKey('full-screen-campaign-chart'));
    expect(tester.getRect(chart), const Rect.fromLTWH(0, 0, 844, 390));
    await tester.tap(find.text('Freight Belt'));
    await tester.pump();
    final deploy = find.text('Enter operation');
    expect(tester.getRect(deploy).bottom, lessThan(369));
    await tester.tap(deploy);
    expect(entered?.id, 'freight-belt');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the globe rotates and recenters on the train', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CampaignAtlas(
          progress: initialCampaign,
          onDeploy: (_) {},
          onReplay: (_) {},
          onRepair: () {},
          onRestart: () {},
          onBack: () {},
        ),
      ),
    );
    final globe = find.byKey(const ValueKey('campaign-network'));
    final chartCenter = tester.getCenter(globe);
    final currentLeg = find.byTooltip('Switchyard');
    final origin = tester.getCenter(currentLeg);
    expect(find.byTooltip('Center globe on train'), findsNothing);
    await tester.dragFrom(chartCenter, const Offset(57, 0));
    await tester.pump(const Duration(milliseconds: 60));
    expect((tester.getCenter(currentLeg) - origin).distance, greaterThan(15));
    await tester.tap(find.byTooltip('Center globe on train'));
    await tester.pumpAndSettle();
    expect((tester.getCenter(currentLeg) - origin).distance, lessThan(.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the globe exposes both forks and the leg across 180°', (
    tester,
  ) async {
    var checkpoint = initialCampaign;
    while (checkpoint.leg < 2) {
      checkpoint = checkpoint.finish(checkpoint.open()..phase = Phase.won);
    }
    Mission? deployed;
    Widget atlas(CampaignProgress progress) => MaterialApp(
      home: CampaignAtlas(
        key: ValueKey(progress.station),
        progress: progress,
        onDeploy: (mission) => deployed = mission,
        onReplay: (_) {},
        onRepair: () {},
        onRestart: () {},
        onBack: () {},
      ),
    );
    await tester.pumpWidget(atlas(checkpoint));
    expect(find.byTooltip('Salt Causeway'), findsOneWidget);
    await tester.tap(find.byTooltip('Freight Belt'));
    await tester.pump();
    await tester.tap(find.text('Enter operation'));
    expect(deployed?.id, 'freight-belt');

    while (checkpoint.station != 'Saffron Terminal') {
      checkpoint = checkpoint.finish(checkpoint.open()..phase = Phase.won);
    }
    await tester.pumpWidget(atlas(checkpoint));
    expect(find.byTooltip('Monsoon Spiral'), findsOneWidget);
    expect(find.text('13/18'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the live delivery shows the campaign finale', (
    tester,
  ) async {
    var checkpoint = initialCampaign;
    while (checkpoint.leg < campaignLegCount - 1) {
      checkpoint = checkpoint.finish(checkpoint.open()..phase = Phase.won);
    }
    for (final replaying in [false, true]) {
      var routeOpened = false;
      final arrival = checkpoint.open()..phase = Phase.won;
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            key: ValueKey(replaying),
            audio: silentAudio(),
            createRun: () => arrival,
            onMenu: () {},
            leg: checkpoint.leg,
            onContinue: replaying ? null : () => routeOpened = true,
          ),
        ),
      );
      await tester.pump();
      if (replaying) {
        expect(find.text('Relay core delivered'), findsOneWidget);
        expect(find.text('CAMPAIGN COMPLETE'), findsNothing);
      } else {
        expect(find.text('CAMPAIGN COMPLETE'), findsOneWidget);
        await tester.tap(find.text('View completed route'));
        expect(routeOpened, isTrue);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('restart is available mid-campaign and requires confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final progress = initialCampaign.finish(
      initialCampaign.open()..phase = Phase.won,
    );
    var current = progress;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.macOS),
        home: StatefulBuilder(
          builder: (context, setState) => CampaignAtlas(
            progress: current,
            onDeploy: (_) {},
            onReplay: (_) {},
            onRepair: () {},
            onBack: () {},
            onRestart: () => setState(() => current = initialCampaign),
          ),
        ),
      ),
    );
    final restart = find.text('Restart campaign');
    expect(restart, findsOneWidget);
    await tester.tap(restart);
    await tester.pumpAndSettle();
    final drawer = find.byKey(const ValueKey('console-overlay-panel'));
    expect(find.byType(Dialog), findsNothing);
    expect(tester.getRect(drawer).right, 1920 - 28);
    final keep = find.widgetWithText(TextButton, 'Keep journey');
    expect(tester.getSize(keep).height, greaterThan(65));
    final description = find.textContaining('Starting over replaces this save');
    expect(tester.widget<Text>(description).style?.fontSize, greaterThan(24));
    expect(find.text('1 OF 18 LEGS CLEARED'), findsOneWidget);
    await tester.tap(find.text('Keep journey'));
    await tester.pumpAndSettle();
    expect(current, same(progress));

    await tester.tap(restart);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(drawer, findsNothing);
    expect(current, same(progress));

    await tester.tap(restart);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();
    expect(current, same(initialCampaign));
    expect(find.text('PORT KESTREL · KESTREL COAST'), findsOneWidget);
    expect(find.text('0/18'), findsOneWidget);
  });

  test(
    'the next leg starts at the exact rail endpoint with carried damage',
    () {
      final first = initialCampaign.open()
        ..trainHull = 62
        ..salvage = 150;
      expect(() => initialCampaign.finish(first), throwsStateError);
      first.phase = Phase.won;
      final checkpoint = initialCampaign.finish(first);
      final resumed = CampaignProgress.decode(checkpoint.encode())!.open();
      expect(first.mission.to, resumed.mission.from);
      expect(first.mission.exit, resumed.train.$1);
      expect(resumed.trainHull, 62);
      expect(resumed.salvage, 150);
      expect(resumed.towers, isEmpty);
      expect(
        CampaignProgress.decode('{"v":1,"leg":5,"hull":62,"supplies":118}'),
        isNull,
      );
    },
  );

  test('the first operation starts, resumes and replays with 150 salvage', () {
    final first = initialCampaign.mission;
    final saved = CampaignProgress.decode(
      '{"v":3,"completed":[],"next":"switchyard","hull":100,"supplies":120,"serviced":[]}',
    )!;
    expect(saved.open().salvage, 150);
    final checkpoint = saved.finish(
      saved.open()
        ..phase = Phase.won
        ..salvage = 120,
    );
    expect(CampaignProgress.decode(checkpoint.encode())!.open().salvage, 120);
    expect(checkpoint.replay(first).salvage, 150);
  });

  test('campaign carries exact salvage up to the cap, including zero', () {
    expect(initialCampaign.open().salvage, 150);
    for (final (earned, carried) in [(0, 0), (90, 90), (236, 235)]) {
      final cleared = initialCampaign.open()
        ..phase = Phase.won
        ..salvage = earned;
      final checkpoint = initialCampaign.finish(cleared);
      final restored = CampaignProgress.decode(checkpoint.encode())!;
      expect(
        restored.open().salvage,
        carried,
        reason: '$earned ending salvage',
      );
    }
  });

  test('old deliveries resume at the world route and remain replayable', () {
    var checkpoint = initialCampaign;
    while (checkpoint.station != 'Aster Approach') {
      checkpoint = checkpoint.finish(checkpoint.open()..phase = Phase.won);
    }
    final legacy = <String, Object?>{
      'v': 2,
      'completed': checkpoint.completed,
      'next': 'aster-station',
      'hull': 57,
      'supplies': 148,
      'serviced': ['Ravine Exchange'],
    };
    final approaching = CampaignProgress.decode(jsonEncode(legacy))!;
    expect(approaching.mission.id, 'icebreak-narrows');
    expect(approaching.previousDelivery, isFalse);

    legacy['completed'] = [...checkpoint.completed, 'aster-station'];
    legacy['next'] = null;
    final imported = CampaignProgress.decode(jsonEncode(legacy))!;
    final restored = CampaignProgress.decode(imported.encode())!;
    final aster = campaignMissions.last;
    expect(restored.station, 'Aster Approach');
    expect(restored.mission.id, 'icebreak-narrows');
    expect(restored.leg, 8);
    expect(restored.hull, 57);
    expect(restored.supplies, 148);
    expect(restored.serviced, {'Ravine Exchange'});
    expect(restored.canReplay(aster), isTrue);
    expect(restored.replay(aster).mission, same(aster));
  });

  test(
    'repair stop moved to Signal Divide and Aster Approach history survives',
    () {
      var progress = initialCampaign;
      final services = <int>[];
      while (!progress.complete) {
        final operation = progress.open()..phase = Phase.won;
        progress = progress.finish(operation);
        if (serviceStations.contains(progress.station)) {
          services.add(progress.leg);
        }
        if (progress.station == 'Ravine Exchange') {
          expect(progress.nextService, (station: 'Signal Divide', legs: 2));
        }
        if (progress.station == 'Aster Approach') {
          final old = jsonDecode(progress.encode()) as Map<String, dynamic>;
          old['serviced'] = ['Aster Approach'];
          old['hull'] = 71;
          final restored = CampaignProgress.decode(jsonEncode(old))!;
          expect(restored.serviced, {'Aster Approach'});
          expect(restored.hull, 71);
          expect(restored.atService, isFalse);
          expect(restored.nextService, (station: 'Winter Port', legs: 1));
        }
      }
      expect(services, [2, 4, 7, 9, 12, 14, 17]);
    },
  );

  test('each of the eight world routes has 18 connected operations', () {
    final visited = <Mission>{};
    int trace(CampaignProgress progress, Offset? endpoint) {
      if (progress.complete) {
        expect(progress.leg, campaignLegCount);
        return 1;
      }
      return progress.available.fold(0, (count, mission) {
        visited.add(mission);
        if (endpoint != null) expect(mission.track.points.first, endpoint);
        final route = progress.choose(mission);
        final next = route.finish(route.open()..phase = Phase.won);
        return count + trace(next, mission.exit);
      });
    }

    expect(trace(initialCampaign, null), 8);
    expect(visited, unorderedEquals(campaignMissions));
    expect(visited, hasLength(21));
  });

  test(
    'longer campaign rails retain station connections and berth clearance',
    () {
      for (final mission in campaignMissions) {
        expect(mission.track.total, greaterThan(3700), reason: mission.id);
        if (mission.bypass case final alternate?) {
          expect(alternate.total, greaterThan(3700), reason: mission.id);
          expect(mission.bypass!.points.last, mission.exit);
        }
        expect(mission.berth.points.first, mission.exit);
        expect(
          mission.berth.total,
          greaterThan(Operation.coachOffsets.last + 10.5),
        );
        expect(
          mission.berth.points.every(mission.chart.contains),
          isTrue,
          reason: mission.id,
        );
      }
    },
  );

  test('both switch routes share a prefix and lock at the junction', () {
    for (final mission in campaignMissions.where((m) => m.bypass != null)) {
      final operation = Operation(mission: mission);
      operation.distance = mission.switchDistance - 1;
      final before = operation.train;
      operation.throwSwitch();
      expect(operation.bypass, isTrue);
      expect(operation.train, before);
      expect(operation.track.total, greaterThan(mission.track.total));
      expect(operation.track.points.last, mission.exit);
      operation.distance += 2;
      operation.throwSwitch();
      expect(operation.bypass, isTrue);
    }
  });

  test('both branches curve continuously under the engine and coaches', () {
    for (final mission in campaignMissions.where((m) => m.bypass != null)) {
      for (final bypass in [false, true]) {
        final run = Operation(mission: mission)..bypass = bypass;
        var maxChange = 0.0;
        var coachesArticulate = false;
        for (var d = 1.0; d < run.track.total; d += 1) {
          run.distance = d;
          final heading = run.train.$2;
          final delta = heading - run.track.sample(d - 1).$2;
          maxChange = math.max(
            maxChange,
            math.atan2(math.sin(delta), math.cos(delta)).abs(),
          );
          coachesArticulate |= (run.coachPose(1).$2 - heading).abs() > .1;
        }
        expect(maxChange, lessThan(.075), reason: mission.name);
        expect(coachesArticulate, isTrue, reason: mission.name);
        run.distance = mission.switchDistance + 8;
        expect(
          (run.coachPose(0).$1 -
                  mission.track
                      .sample(run.distance - Operation.coachOffsets[0])
                      .$1)
              .distance,
          lessThan(.001),
        );
      }
    }
  });

  for (final bypass in [false, true]) {
    test(
      'the last Switchyard wave reopens the full cleared route (bypass: $bypass)',
      () {
        final run = initialCampaign.open()..bypass = bypass;
        final finalWave = switchyard.waves.length;
        final openingShots = <Offset>{};
        final feeders = <RaidEntrance>{};
        final usedRoutes = <RailPath>{};
        var flewOffTrack = false;

        _playLeg(
          run,
          onTick: () {
            if (run.wave != finalWave) return;
            feeders.addAll(run.rearArrivals.map((arrival) => arrival.entrance));
            for (final unit in run.contacts.where((unit) => unit.rearPursuit)) {
              usedRoutes.add(unit.route);
              if (feeders.any((source) => source.path == unit.route)) {
                // Reopened access roads use the closing raid's hull curve.
                expect(unit.maxHp, unit.type == Contact.interceptor ? 76 : 59);
              }
              expect(unit.progress, 0);
              expect(unit.pursuit, isNotNull);
              if (unit.scouting && run.track.distanceTo(unit.at) > 45) {
                flewOffTrack = true;
              }
            }
            for (final round in run.rounds.where(
              (round) =>
                  feeders.any((source) => source.path == round.target.route),
            )) {
              openingShots.add(round.origin);
            }
          },
        );
        final merges = feeders.map((source) => source.railDistance!).toList()
          ..sort();
        expect(merges.length, 4);
        expect(merges.take(2), everyElement(lessThan(300)));
        expect(merges[2], inInclusiveRange(1800, 2600));
        expect(merges.last, greaterThan(2800));
        expect(usedRoutes, containsAll(feeders.map((source) => source.path)));
        for (final source in feeders) {
          expect(
            (source.at - run.track.sample(source.railDistance!).$1).distance,
            greaterThan(80),
          );
        }
        expect(flewOffTrack, isTrue);
        // The opening battery and downstream guns both engage the reopened roads.
        expect(openingShots, contains(switchyard.pads[1]));
        expect(openingShots.any((origin) => origin.dx > merges[2]), isTrue);
        expect(run.phase, Phase.won);
      },
    );
  }

  test('recovering every rear gun costs Switchyard the train', () {
    final covered = initialCampaign.open();
    final exposed = initialCampaign.open();
    _playLeg(covered);
    _playLeg(exposed, recoverRear: true);

    expect(covered.phase, Phase.won);
    expect(covered.trainHull, greaterThan(30));
    expect(exposed.phase, Phase.lost);
    expect(exposed.trainHull, 0);
    expect(exposed.integrity, greaterThan(0));
  });

  test('an older road diamond reopens alongside a forward raid', () {
    final run = Operation(mission: switchyard);
    final map = ConsoleMap(() {}, createRun: () => run);
    final oldRoad = switchyard.raidEntrances[0][Lane.upper]!;
    final forwardRoad = switchyard.raidEntrances[2][Lane.upper]!;
    expect(run.place(0, Gun.lance), isTrue);
    expect(run.place(1, Gun.mortar), isTrue);
    run.dispatch();

    void waitFor(bool Function() condition) {
      for (var tick = 0; tick < 3000 && !condition(); tick++) {
        run.tick(1 / 90);
      }
      expect(condition(), isTrue);
    }

    for (final stage in [1, 2]) {
      waitFor(() => run.raidIndex == stage);
      expect(run.roadReinforcement, isNull);
      run.distance = switchyard.waves[stage].at;
      run.tick(1 / 90);
    }

    final incoming = run.roadReinforcement!;
    expect(incoming.entrance, same(oldRoad));
    expect(incoming.remaining, 2);
    expect(
      map.tacticalAlerts.any(
        (alert) =>
            alert.at == oldRoad.at &&
            alert.approach == oldRoad.path &&
            alert.label.startsWith('Road reinforcements'),
      ),
      isTrue,
    );
    final countdown = incoming.opensIn(run.elapsed);
    run.paused = true;
    run.tick(5);
    expect(incoming.opensIn(run.elapsed), countdown);
    run.paused = false;

    waitFor(() => run.contacts.any((unit) => unit.route == forwardRoad.path));
    expect(incoming.remaining, 2);
    expect(run.raidIndex, 2);
    run.transfer(Power.guns);
    waitFor(() => incoming.remaining == 1);
    final reinforcement = run.contacts.lastWhere(
      (unit) => unit.route == oldRoad.path && unit.type == Contact.armor,
    );
    expect((reinforcement.at - oldRoad.at).distance, lessThan(2));
    expect(run.wave, 3);
    waitFor(
      () => run.rounds.any(
        (shot) =>
            shot.origin == switchyard.pads[0] &&
            shot.gun == Gun.lance &&
            shot.target == reinforcement,
      ),
    );
    expect(run.towers[0]?.kind, Gun.lance);
    waitFor(() => run.roadReinforcement == null);
  });

  test('a raid waits for its rail marker then uses the announced entrance', () {
    final run = Operation(mission: switchyard);
    const stage = 1;
    final threshold = switchyard.waves[stage].at;
    run
      ..dispatch()
      ..tick(.01);
    expect(run.raidOpensIn, closeTo(Operation.raidWarning, .01));
    expect(run.contacts, isEmpty);
    run.tick(3.5);
    expect(run.contacts, isEmpty);
    run.tick(.51);
    expect(
      (run.contacts.first.at - switchyard.raidEntrances[0][Lane.upper]!.at)
          .distance,
      lessThan(30),
    );
    for (var i = 0; i < 45; i++) {
      run.tick(.5);
    }
    expect(run.raidIndex, stage);
    run.distance = threshold - 12;
    expect(run.distanceToRaid, closeTo(12, .01));
    run.tick(.01);
    expect(run.raidOpensIn, isNull);
    run.distance = threshold;
    run.tick(.01);
    expect(run.raidOpensIn, closeTo(Operation.raidWarning, .01));
    for (var i = 0; i < 401; i++) {
      run.tick(.01);
    }
    final added = run.contacts.last;
    final expected = switchyard.raidEntrances[stage][Lane.upper]!;
    expect(added.route, same(expected.path));
    expect((added.at - expected.at).distance, lessThan(2));
    expect(added.maxHp, 64);
    expect(added.hullFraction, 1);
    expect(run.huntsTrain(added), isTrue);
  });

  test('all regular hull scaling applies when contacts enter the field', () {
    final aster = campaignMissions.singleWhere((m) => m.id == 'aster-station');
    Map<(int, Contact), Bogey> sampleRaids(Operation run) {
      final observed = <(int, Contact), Bogey>{};
      run.dispatch();
      final lastRaid = run.mission.waves.length;
      for (var frame = 0; frame < 2400 && !run.terminal; frame++) {
        run.tick(.1);
        for (final unit in run.contacts) {
          final key = (run.wave, unit.type);
          if (unit.maxHp > (observed[key]?.maxHp ?? 0)) observed[key] = unit;
        }
        run.contacts.clear();
        run.audioEvents.clear();
        if (observed.containsKey((1, Contact.scout))) {
          run.distance = math.max(run.distance, run.mission.waves.last.at);
        }
        if (observed.containsKey((lastRaid, Contact.ward)) &&
            run.railArrivals.isEmpty) {
          break;
        }
      }
      return observed;
    }

    final early = sampleRaids(Operation(mission: switchyard));
    final late = sampleRaids(Operation(mission: aster, campaignLeg: 8));
    expect(early[(1, Contact.scout)]!.maxHp, 48);
    expect(early[(switchyard.waves.length, Contact.scout)]!.maxHp, 59);
    expect(late[(1, Contact.scout)]!.maxHp, 65);
    expect(late[(aster.waves.length, Contact.scout)]!.maxHp, 76);
    expect(late[(aster.waves.length, Contact.armor)]!.maxHp, 216);
    expect(late[(aster.waves.length, Contact.ward)]!.maxHp, 114);
    expect(
      late.values.where((unit) => unit.type == Contact.railBreaker).last.maxHp,
      390,
    );
  });

  for (final chooseAlternative in [false, true]) {
    test(
      'an eighteen-leg journey reaches Aster (alternate routes: $chooseAlternative)',
      () {
        var progress = initialCampaign;
        final played = <String>[];
        final encountered = <Contact>{};
        Offset? lastRailEnd;
        while (!progress.complete) {
          progress = progress.repair();
          final available = progress.available;
          final route = progress.choose(
            chooseAlternative ? available.last : available.first,
          );
          final run = route.open()
            ..bypass = chooseAlternative && route.mission.bypass != null;
          _playLeg(
            run,
            onTick: () =>
                encountered.addAll(run.contacts.map((unit) => unit.type)),
          );
          if (lastRailEnd != null) expect(run.track.points.first, lastRailEnd);
          expect(
            run.phase,
            Phase.won,
            reason:
                '${run.mission.name}: t=${run.elapsed.round()} hull=${run.trainHull} terminal=${run.integrity} wave=${run.wave}',
          );
          lastRailEnd = run.mission.exit;
          played.add(run.mission.id);
          progress = CampaignProgress.decode(route.finish(run).encode())!;
        }
        expect(played.length, campaignLegCount);
        expect(progress.station, destinationStation);
        expect(
          encountered,
          containsAll([
            Contact.ward,
            Contact.tender,
            Contact.ram,
            Contact.railRam,
            Contact.railPursuit,
            Contact.railBattery,
            Contact.railBreaker,
          ]),
        );
        expect(played[2], chooseAlternative ? 'freight-belt' : 'salt-causeway');
        expect(played[4], chooseAlternative ? 'black-tunnel' : 'relay-ridge');
        expect(played[6], chooseAlternative ? 'cinder-pass' : 'long-grade');
      },
    );
  }

  test('a damaged train repairs at a service station once it can afford 35 salvage', () {
    final atStation = CampaignProgress.decode(
      '{"v":3,"completed":["switchyard","viaduct"],"next":null,"hull":62,"supplies":35,"serviced":[]}',
    )!;
    expect(atStation.station, 'Ravine Exchange');
    expect(atStation.atService, isTrue);
    expect(atStation.repairHint, isNull);
    expect(atStation.canRepair, isTrue);
    final repaired = atStation.repair();
    expect(repaired.hull, 87);
    expect(repaired.supplies, 0);
    expect(repaired.canRepair, isFalse);
    expect(repaired.atService, isFalse);

    final short = CampaignProgress.decode(
      '{"v":3,"completed":["switchyard","viaduct"],"next":null,"hull":62,"supplies":34,"serviced":[]}',
    )!;
    expect(short.canRepair, isFalse);
    expect(short.repairHint, 'Need 1 more salvage');

    final sound = CampaignProgress.decode(
      '{"v":3,"completed":["switchyard","viaduct"],"next":null,"hull":100,"supplies":200,"serviced":[]}',
    )!;
    expect(sound.canRepair, isFalse);
    expect(sound.repairHint, 'Train undamaged');
  });

  test(
    'a completed two-leg checkpoint joins the expansion at Ravine Exchange',
    () {
      final saved = CampaignProgress.decode(
        '{"v":1,"leg":2,"hull":62,"supplies":155}',
      )!;
      expect(saved.station, 'Ravine Exchange');
      expect(saved.available.length, 2);
      final repaired = saved.repair();
      expect(repaired.hull, 87);
      expect(repaired.supplies, 120);
      expect(repaired.canRepair, false);
      final route = repaired.choose(repaired.available.last);
      final restored = CampaignProgress.decode(route.encode())!;
      expect(restored.mission, repaired.available.last);
      final run = restored.open()
        ..dispatch()
        ..tick(.01)
        ..tick(restored.mission.warning + .01);
      expect(run.campaignLeg, 2);
      expect(run.contacts, isNotEmpty);
      final first = run.contacts.first;
      expect(first.maxHp, 51);
      expect(restored.replay(viaduct).campaignLeg, 1);
      expect(restored.canRepair, false);
      expect(() => restored.choose(viaduct), throwsStateError);
    },
  );

  test('campaign starts focused and overview fits every sector on tall or wide screens', () {
    for (final size in [Vector2(1024, 1200), Vector2(2100, 800)]) {
      final map = ConsoleMap(() {}, createRun: initialCampaign.open)
        ..onGameResize(size);
      expect(map.zoom, greaterThan(1));
      expect(map.visibleField.contains(map.run.train.$1), isTrue);
      expect(map.visibleField.contains(map.run.mission.exit), isFalse);
      map.overview();
      expect(map.visibleField.width, closeTo(map.field.width, .01));
      expect(map.visibleField.height, closeTo(map.field.height, .01));
    }
  });
}

void _playLeg(
  Operation run, {
  bool recoverRear = false,
  void Function()? onTick,
}) {
  final startingSalvage = run.salvage;
  final polar = run.mission.id == 'polar-switchbacks';
  if (polar && !recoverRear) {
    // The incoming road columns can reach the terminal before the train.
    run
      ..place(22, Gun.rocket)
      ..place(0, Gun.repeater);
  } else {
    run
      ..place(0, Gun.repeater)
      ..place(1, Gun.mortar);
  }
  run.dispatch();
  final backstop = switch (run.mission.id) {
    'switchyard' => const [14, 15],
    'viaduct' || 'blackout-terminal' => const [16, 17],
    _ => [run.mission.pads.length - 3, run.mission.pads.length - 2],
  };
  final recovered = <int>{};
  for (var frame = 0; frame < 8000 && !run.terminal; frame++) {
    if (recoverRear) {
      for (final tower in run.towers.values.toList()) {
        if (run.train.$1.dx > tower.at.dx + 95 &&
            !tower.assembling &&
            !tower.recovering) {
          run.recover(tower.pad);
          recovered.add(tower.pad);
        }
      }
    }
    if (run.raidIndex == null && run.salvage < 135) {
      for (final tower in run.towers.values) {
        if (!tower.recovering &&
            !backstop.contains(tower.pad) &&
            (run.train.$1 - tower.at).distance > 450 &&
            run.contacts.every(
              (unit) =>
                  !run.huntsTrain(unit) &&
                  (unit.at - tower.at).distance > tower.range + 170,
            )) {
          run.recover(tower.pad);
          break;
        }
      }
    }
    final coverTerminal =
        run.wave >=
        (run.mission.id == 'switchyard' || run.mission.id == 'aster-station'
            ? 2
            : 3);
    // Budget for the next opening. In a hull emergency, use those funds.
    final reserve = polar && run.integrity < 100
        ? 0
        : !recoverRear && run.raidIndex == null
        ? 60
        : run.trainHull <= 24
        ? 0
        : math.max(0, startingSalvage - 95);
    final depotPad = run.mission.pads.length - 1;
    final buildPads = [
      depotPad,
      if (coverTerminal) ...backstop,
      for (var pad = 2; pad < run.mission.pads.length; pad++)
        if (pad != depotPad && (!coverTerminal || !backstop.contains(pad))) pad,
    ];
    for (final pad in buildPads) {
      final gun = switch ((run.mission.id, pad, pad % 6)) {
        _ when pad == depotPad => Gun.flechette,
        ('long-grade', 10, _) => Gun.mortar,
        ('cinder-pass', 15, _) => Gun.mortar,
        ('cinder-pass', 16, _) => Gun.lance,
        ('aster-station', 11, _) => Gun.repeater,
        ('aster-station', 16, _) => Gun.lance,
        ('viaduct', 16, _) => Gun.lance,
        ('blackout-terminal', 17, _) => Gun.lance,
        ('blackout-terminal', 13, _) => Gun.flechette,
        ('aster-station', 2, _) => Gun.repeater,
        ('aster-station', _, _) when pad == backstop.first => Gun.lance,
        ('viaduct', 25 || 27, _) => Gun.repeater,
        _ when backstop.contains(pad) => Gun.mortar,
        (_, _, 0 || 2) => Gun.lance,
        (_, _, 3) => Gun.arc,
        (_, _, 1 || 5) => Gun.mortar,
        _ => Gun.repeater,
      };
      final position = run.mission.pads[pad];
      final coversExit = (run.mission.exit - position).distance < gun.range;
      if (recoverRear &&
          (recovered.contains(pad) || run.train.$1.dx > position.dx + 95)) {
        continue;
      }
      // The last rail column can still pass the rear hardpoints after the
      // final raid has opened. Keep defending those pads while it is in reach.
      if (run.raidIndex == null &&
          (run.train.$1 - position).distance > 450 &&
          !run.contacts.any(
            (unit) =>
                unit.onRails && (unit.at - position).distance < gun.range + 35,
          )) {
        continue;
      }
      if (coverTerminal &&
          backstop.contains(pad) &&
          !run.towers.containsKey(pad) &&
          run.salvage < gun.cost) {
        break;
      }
      if (!run.towers.containsKey(pad) &&
          run.salvage >= gun.cost + reserve &&
          ((coverTerminal && coversExit) ||
              (run.train.$1 - position).distance < 180 ||
              run.contacts.any(
                (unit) => (unit.at - position).distance < gun.range + 35,
              ))) {
        run.place(pad, gun);
      }
    }
    Tower? candidate;
    var bestScore = 0.0;
    for (final tower in run.towers.values) {
      final cost = tower.upgradeCost;
      if ((polar && tower.pad == 22) ||
          cost == null ||
          tower.assembling ||
          tower.recovering ||
          run.salvage < cost + Gun.repeater.cost + reserve) {
        continue;
      }
      // Refit a gun ahead of the fight so its sector remains defended.
      final reach = tower.range + 50;
      if (run.contacts.any(
        (unit) => (unit.at - tower.at).distanceSquared < reach * reach,
      )) {
        continue;
      }
      final exitDefense = (run.mission.exit - tower.at).distance <= tower.range;
      final nearTrain = (run.train.$1 - tower.at).distance < 330;
      final score =
          (exitDefense
              ? 2
              : nearTrain
              ? 1
              : 0) /
          tower.level;
      if (score > bestScore) {
        bestScore = score;
        candidate = tower;
      }
    }
    if (candidate != null &&
        !run.towers.values.any((tower) => tower.refitting)) {
      run.upgrade(candidate.pad);
    }
    final needWeapons = run.towers.values.any(
      (tower) =>
          tower.kind.needsWeapons &&
          !tower.recovering &&
          run.contacts.any(
            (unit) => (unit.at - tower.at).distance < tower.range - 2,
          ),
    );
    final underFire = run.contacts.any(
      (unit) =>
          (unit.pursuit != null || unit.onRails) &&
          run.huntsTrain(unit) &&
          (unit.at - run.pursuitTarget(unit)).distance < 125 &&
          run.towers.values.any(
            (tower) =>
                !tower.recovering &&
                (unit.at - tower.at).distance < tower.range,
          ),
    );
    Bogey? urgent;
    var highest = 0.0;
    for (final unit in run.contacts) {
      final danger = unit.windup > 0
          ? 2 + unit.windup
          : unit.onRails &&
                run.huntsTrain(unit) &&
                (unit.at - run.pursuitTarget(unit)).distance < 185
          ? 1.5
          : unit.pursuit == null && unit.distanceToGate < 170
          ? 1 - unit.distanceToGate / 170
          : 0.0;
      if (danger > highest &&
          run.towers.values.any(
            (tower) =>
                (unit.hitPointFrom(tower.at) - tower.at).distanceSquared <
                tower.range * tower.range,
          )) {
        urgent = unit;
        highest = danger;
      }
    }
    if (!identical(run.priority, urgent)) run.designate(urgent);
    run.railOrder =
        urgent != null &&
            !urgent.disabled &&
            (urgent.type.heavyArmor ||
                urgent.type == Contact.demolition ||
                urgent.onRails && run.huntsTrain(urgent))
        ? Order.drive
        : Order.hull;
    final site = run.mission.facilityPoint;
    final nearSite = site != null && (site - run.train.$1).distance < 200;
    final useRelay =
        nearSite &&
        !run.relayOnline &&
        (run.mission.facility == Facility.scan ||
            run.mission.facility == Facility.requiredScan);
    run.transfer(
      needWeapons || underFire || useRelay ? Power.guns : Power.drive,
    );
    if (run.canUseFacility &&
        run.mission.facility != Facility.load &&
        (run.mission.facility != Facility.flood || run.spillwayContacts > 0)) {
      run.useFacility();
    }
    for (var step = 0; step < 9; step++) {
      run.tick(1 / 90);
      onTick?.call();
      run.audioEvents.clear();
    }
  }
}

class _CampaignTestPreferences implements SharedPreferencesAsync {
  final values = <String, bool>{};
  bool get tutorialSeen => values['iron_meridian.tutorial_seen.v1'] ?? false;

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }

  @override
  Future<void> setString(String key, String value) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
