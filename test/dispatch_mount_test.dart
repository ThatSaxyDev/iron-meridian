import 'dart:ui' as ui;

import 'package:iron_freight/campaign_progress.dart';
import 'package:iron_freight/console_map.dart';
import 'package:iron_freight/dispatch_audio.dart';
import 'package:iron_freight/main.dart';
import 'package:iron_freight/operation.dart';
import 'package:iron_freight/rail_ui.dart';
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'rail_combat_test.dart' show advance, railUnit, railYard;

void mockAudio(WidgetTester tester) {
  final messenger = tester.binding.defaultBinaryMessenger;
  const audio = 'xyz.luan/audioplayers';
  messenger.setMockMethodCallHandler(
    const MethodChannel('$audio.global'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(
    const MethodChannel('$audio.global/events'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(const MethodChannel(audio), (call) async {
    if (call.arguments case {'playerId': final String id}
        when call.method == 'create') {
      messenger.setMockMethodCallHandler(
        MethodChannel('$audio/events/$id'),
        (_) async => null,
      );
    }
    return null;
  });
}

class _ConsoleTrace extends DispatchAudio {
  _ConsoleTrace() : super(waitForGesture: true);
  final buttons = <ConsoleSound>[];

  @override
  void console(ConsoleSound sound, {double pan = 0}) => buttons.add(sound);

  @override
  void userGesture() {}

  @override
  Future<void> prepare() async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('map renders the freight below guns and interceptors', (
    tester,
  ) async {
    const crossing = Offset(391, 0);
    final run = Operation(mission: railYard(pad: crossing));
    final map = ConsoleMap(() {}, createRun: () => run)
      ..onGameResize(Vector2(820, 390))
      ..focusAt(crossing);
    addTearDown(map.onRemove);

    Future<List<int>> renderAtCrossing() async {
      final screen = map.origin + crossing * map.magnification;
      final recorder = ui.PictureRecorder();
      map.render(ui.Canvas(recorder));
      final picture = recorder.endRecording();
      final pixel = await tester.runAsync(() async {
        final image = await picture.toImage(820, 390);
        final bytes = (await image.toByteData())!;
        final index = (screen.dy.floor() * image.width + screen.dx.floor()) * 4;
        final value = bytes.buffer.asUint8List(index, 4).toList();
        image.dispose();
        return value;
      });
      picture.dispose();
      return pixel!;
    }

    run.distance = crossing.dx;
    final freight = await renderAtCrossing();
    run.towers[0] = Tower(0, Gun.repeater, position: crossing);
    final gunOverFreight = await renderAtCrossing();
    run.distance = 150;
    final gun = await renderAtCrossing();
    expect(gunOverFreight, gun);
    expect(gunOverFreight, isNot(freight));

    run.towers.clear();
    run.contacts.add(
      Bogey(1, Lane.upper, Contact.interceptor)..pursuit = crossing,
    );
    final aircraft = await renderAtCrossing();
    run.distance = crossing.dx;
    expect(await renderAtCrossing(), aircraft);
    expect(aircraft, isNot(freight));
  });

  testWidgets('touch can select a pad and a nearby floodgate separately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = _ConsoleTrace();
    addTearDown(audio.dispose);
    final mission = campaignMissions.singleWhere((m) => m.id == 'floodworks');
    final run = Operation(mission: mission)
      ..dispatch()
      ..transfer(Power.guns);
    await tester.pumpWidget(
      MaterialApp(
        home: DispatchScreen(createRun: () => run, audio: audio, onMenu: () {}),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    final map = tester
        .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
        .game!;
    final gate = mission.facilityPoint!;
    final pad = mission.pads[17];
    map.focusAt(gate);
    await tester.pump();
    final padScreen = map.origin + pad * map.magnification;
    await tester.tapAt(padScreen);
    await tester.pump();
    expect(map.selectedPad, 17);
    expect(run.canUseFacility, isTrue);

    final gateScreen = map.origin + gate * map.magnification;
    Offset? hit;
    var best = double.infinity;
    for (var dx = -56; dx <= 56; dx += 2) {
      for (var dy = -56; dy <= 56; dy += 2) {
        final screen = gateScreen + Offset(dx.toDouble(), dy.toDouble());
        final candidate = map.controlAt(map.toWorld(screen), touch: true);
        if (candidate?.$1 == ChartControl.facility && candidate!.$3 < best) {
          hit = screen;
          best = candidate.$3;
        }
      }
    }
    expect(hit, isNotNull);
    expect((hit! - padScreen).distance, greaterThan(35));
    await tester.tapAt(hit);
    await tester.pump();
    expect(run.floodRemaining, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));

  testWidgets(
    'tapping the train shows its roof range and follows the rear coach',
    (tester) async {
      final mobile = ThemeData().platform == TargetPlatform.iOS;
      tester.view.physicalSize = mobile
          ? const Size(844, 390)
          : const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = _ConsoleTrace();
      addTearDown(audio.dispose);
      final run = Operation(mission: switchyard);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: () => run,
            audio: audio,
            onMenu: () {},
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final map = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      run.distance = 570;
      map.focusAt(run.train.$1);
      await tester.pump();
      expect(map.trainGunCoverage, isNull);

      final kind = mobile ? PointerDeviceKind.touch : PointerDeviceKind.mouse;
      await tester.tapAt(
        map.origin + run.train.$1 * map.magnification,
        kind: kind,
      );
      await tester.pump();
      expect(map.trainGunCoverage?.center, run.coachPose(1).$1);
      expect(map.trainGunCoverage?.width, 240);

      run.transfer(Power.guns);
      run.distance += 15;
      await tester.pump();
      expect(map.trainGunCoverage?.center, run.coachPose(1).$1);
      expect(map.trainGunCoverage?.width, 276);

      await tester.tapAt(
        map.viewportCenter + const Offset(190, -70),
        kind: kind,
      );
      await tester.pump();
      expect(map.trainGunCoverage, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('rail battery inspection shows the gun it is aiming at', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    mockAudio(tester);
    final run = Operation(mission: railYard())
      ..place(0, Gun.repeater)
      ..dispatch()
      ..distance = 1000;
    final battery = railUnit(run, Contact.railBattery, 420);
    advance(run, .3);
    expect(run.huntsTrain(battery), isTrue);
    expect(battery.demolitionTarget, same(run.towers[0]));
    run.designate(battery);

    await tester.pumpWidget(
      MaterialApp(
        home: DispatchScreen(createRun: () => run, onMenu: () {}),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('TARGET  GUN 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));

  testWidgets(
    'train damage remains readable at 3× and critical hull keeps its warning',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = _ConsoleTrace();
      addTearDown(audio.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            audio: audio,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      final run = game.run;
      const warning = ValueKey('train-hull-warning');
      expect(
        tester.widget<Text>(find.text('100%').first).style?.color,
        const Color(0xff86d79f),
      );
      run
        ..dispatch()
        ..trainHull = 16
        ..distance = 325;
      game.update(.1);
      await tester.pump();
      expect(
        tester.widget<Text>(find.text('16%')).style?.color,
        const Color(0xffffcc68),
      );

      game.cycleSimulationSpeed();
      game.cycleSimulationSpeed();
      run.contacts.add(
        Bogey(999, Lane.upper, Contact.railRam, path: run.track)
          ..progress = run.distance - 80,
      );
      game.update(.1);
      await tester.pump();
      expect(
        tester.widget<Text>(find.text('7%')).style?.color,
        const Color(0xffff625e),
      );
      expect(find.textContaining('TRAIN HIT · −9 HULL'), findsOneWidget);
      expect(find.byKey(warning), findsOneWidget);
      expect(find.byKey(warning).hitTestable(), findsNothing);

      for (var step = 0; step < 20; step++) {
        game.update(.1);
      }
      await tester.pump();
      expect(find.textContaining('TRAIN HIT · −9 HULL'), findsNothing);
      expect(find.text('CRITICAL HULL'), findsOneWidget);
      expect(find.byKey(warning), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );

  testWidgets(
    'the live speed control cycles through three rates and pauses cleanly',
    (tester) async {
      final mobile = ThemeData().platform == TargetPlatform.iOS;
      tester.view.physicalSize = mobile
          ? const Size(844, 390)
          : const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = _ConsoleTrace();
      addTearDown(audio.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            audio: audio,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      Offset weapon(Gun gun) =>
          tester.getCenter(find.byKey(ValueKey('weapon-slot-${gun.name}')));
      for (final group in [
        [Gun.repeater, Gun.flechette],
        [Gun.arc, Gun.phalanx, Gun.tether],
        [Gun.mortar, Gun.lance, Gun.rocket],
      ]) {
        for (var index = 1; index < group.length; index++) {
          final previous = weapon(group[index - 1]);
          final current = weapon(group[index]);
          expect(current.dy, closeTo(previous.dy, .01));
          expect(current.dx, greaterThan(previous.dx));
        }
      }
      if (!mobile) {
        expect(weapon(Gun.mortar).dy, closeTo(weapon(Gun.repeater).dy, .01));
        expect(weapon(Gun.mortar).dx, greaterThan(weapon(Gun.tether).dx));
        await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
        await tester.pump();
        expect(game.buildGun, Gun.phalanx);
      }

      if (mobile) {
        await tester.tapAt(weapon(Gun.phalanx));
        await tester.pump();
      }
      expect(game.buildGun, Gun.phalanx);
      final phalanxSlot = find.byKey(const ValueKey('weapon-slot-phalanx'));
      final phalanxCaption = tester.widget<Text>(
        find.descendant(
          of: phalanxSlot,
          matching: find.text(mobile ? 'Phalanx 48' : 'Phalanx'),
        ),
      );
      expect(phalanxCaption.style!.decoration, TextDecoration.underline);
      expect(phalanxCaption.style!.decorationThickness, 5);
      final phalanxButton = tester.widget<TextButton>(
        find.descendant(of: phalanxSlot, matching: find.byType(TextButton)),
      );
      final overlay = phalanxButton.style!.overlayColor!;
      expect(overlay, same(consoleControlOverlay));
      expect(overlay.resolve({WidgetState.hovered})!.a, greaterThan(.18));
      expect(
        overlay.resolve({WidgetState.pressed})!.a,
        greaterThan(overlay.resolve({WidgetState.hovered})!.a),
      );

      final dispatchCaption = tester.widget<Text>(
        find.text(mobile ? 'Dispatch' : 'Dispatch train'),
      );
      expect(dispatchCaption.style!.decorationColor, consoleDarkInk);

      game.run.dispatch();

      void expectElapsed(double seconds) {
        final before = game.run.elapsed;
        for (var frame = 0; frame < 15; frame++) {
          game.update(1 / 30);
        }
        expect(game.run.elapsed - before, closeTo(seconds, 1 / 90));
      }

      final speed1 = find.text('Speed 1×');
      final speed2 = find.text('Speed 2×');
      final speed3 = find.text('Speed 3×');
      expect(speed1.hitTestable(), findsOneWidget);
      expectElapsed(.5);
      await tester.tap(speed1);
      await tester.pump();
      expect(speed2.hitTestable(), findsOneWidget);
      expectElapsed(1);
      if (mobile) {
        await tester.tap(speed2);
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      }
      await tester.pump();
      expect(speed3.hitTestable(), findsOneWidget);
      expectElapsed(1.5);

      final beforeHitch = game.run.elapsed;
      game.update(.085);
      expect(game.run.elapsed - beforeHitch, closeTo(9 / 90, .000001));
      final afterHitch = game.run.elapsed;
      game.update(1 / 60);
      expect(
        game.run.elapsed - afterHitch,
        inInclusiveRange(4 / 90 - .000001, 5 / 90 + .000001),
      );

      if (mobile) {
        await tester.tap(find.text('Pause'));
      } else {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      }
      await tester.pump();
      expect(speed3, findsNothing);
      expect(game.run.paused, isTrue);
      await tester.tap(find.text('Restart'));
      await tester.pump();
      final cancel = find.widgetWithText(TextButton, 'Cancel');
      expect(tester.getSize(cancel).height, mobile ? 44 : greaterThan(65));
      await tester.tap(cancel);
      await tester.pump();
      expectElapsed(0);
      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(speed3.hitTestable(), findsOneWidget);
      await tester.tap(speed3);
      await tester.pump();
      expect(speed1.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'Q and E keep zooming while held and appear in the desktop controls',
    (tester) async {
      mockAudio(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final game = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      expect(find.text('(Q)'), findsOneWidget);
      expect(find.text('(E)'), findsOneWidget);
      expect(
        find.byTooltip('Zoom out (Q). Hold Q to keep zooming.'),
        findsOneWidget,
      );
      expect(
        find.byTooltip('Zoom in (E). Hold E to keep zooming.'),
        findsOneWidget,
      );
      final initialZoom = game.zoom;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
      game.update(1);
      expect(game.zoom, greaterThan(initialZoom));
      final afterFirstZoomIn = game.zoom;
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyE);
      game.update(1);
      expect(game.zoom, greaterThan(afterFirstZoomIn));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
      final zoomedIn = game.zoom;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(find.text('(Q)')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        find.text('Zoom out (Q). Hold Q to keep zooming.'),
        findsOneWidget,
      );
      await mouse.removePointer();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyQ);
      game.update(1);
      expect(game.zoom, lessThan(zoomedIn));
      final afterFirstZoomOut = game.zoom;
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyQ);
      game.update(1);
      expect(game.zoom, lessThan(afterFirstZoomOut));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyQ);
      final releasedZoom = game.zoom;
      game.update(1);
      expect(game.zoom, releasedZoom);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.tap(find.text('Controls'));
      await tester.pump();
      expect(find.text('Q / E'), findsOneWidget);
      expect(find.text('Zoom out / in. Hold to keep zooming.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'trackpad pinches stay anchored and a quick pan glides until touched',
    (tester) async {
      mockAudio(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Switchyard'), findsOneWidget);
      final salvage = find.byKey(const ValueKey('salvage-readout'));
      expect(
        find.descendant(of: salvage, matching: find.text('120')),
        findsOneWidget,
      );
      expect(tester.getBottomLeft(salvage).dy, lessThan(90));
      expect(tester.takeException(), isNull);
      final game = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      expect(game.isLoaded, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
      expect(game.buildGun, Gun.rocket);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      expect(game.buildGun, Gun.repeater);
      final zoom = game.zoom;
      final focalPoint = tester.getCenter(find.byType(GameWidget<ConsoleMap>));
      final pinnedWorld = game.toWorld(focalPoint);
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(focalPoint);
      await trackpad.panZoomUpdate(focalPoint, scale: .8);
      expect(game.zoom, closeTo(zoom * .8, .01));
      expect((game.toWorld(focalPoint) - pinnedWorld).distance, lessThan(.01));
      const delta = Offset(-36, 28);
      await trackpad.panZoomUpdate(focalPoint, pan: delta, scale: .8);
      expect(
        (game.toWorld(focalPoint + delta) - pinnedWorld).distance,
        lessThan(.01),
      );
      await trackpad.panZoomUpdate(focalPoint, pan: delta, scale: .92);
      expect(game.zoom, closeTo(zoom * .92, .01));
      await trackpad.panZoomEnd();
      final afterPinch = game.cameraCenter;
      game.update(.03);
      expect(game.cameraCenter, afterPinch);

      await trackpad.panZoomStart(
        focalPoint,
        timeStamp: const Duration(seconds: 1),
      );
      for (var sample = 1; sample <= 4; sample++) {
        await trackpad.panZoomUpdate(
          focalPoint,
          pan: Offset(-15.0 * sample, 0),
          timeStamp: Duration(milliseconds: 1000 + 15 * sample),
        );
      }
      await trackpad.panZoomEnd(timeStamp: const Duration(milliseconds: 1065));
      final lifted = game.cameraCenter.dx;
      game.update(.03);
      final firstStep = game.cameraCenter.dx - lifted;
      expect(firstStep, greaterThan(0));
      final next = game.cameraCenter.dx;
      game.update(.03);
      expect(game.cameraCenter.dx - next, inExclusiveRange(0, firstStep));

      await trackpad.panZoomStart(
        focalPoint,
        timeStamp: const Duration(milliseconds: 1140),
      );
      final touched = game.cameraCenter;
      game.update(.03);
      expect(game.cameraCenter, touched);
      await trackpad.panZoomEnd(timeStamp: const Duration(milliseconds: 1145));

      expect(game.run.towers, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'desktop hover previews the selected gun until leaving or building',
    (tester) async {
      mockAudio(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final widget = find.byType(GameWidget<ConsoleMap>);
      final game = tester.widget<GameWidget<ConsoleMap>>(widget).game!;
      game.focusAt(game.hardpoints.first);
      await tester.pump();
      final spot =
          tester.getTopLeft(widget) +
          game.origin +
          game.hardpoints.first * game.magnification;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: spot);
      await mouse.moveBy(const Offset(1, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      expect(game.placementPreview, (0, Gun.mortar));
      expect(game.run.towers, isEmpty);
      expect(game.run.salvage, 120);

      await mouse.removePointer();
      expect(game.placementPreview, isNull);
      await mouse.addPointer(location: spot);
      await mouse.moveBy(const Offset(1, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
      expect(game.placementPreview, (0, Gun.phalanx));
      await mouse.down(spot);
      await mouse.up();
      await tester.pump();
      expect(game.run.towers[0]?.kind, Gun.phalanx);
      expect(game.run.salvage, 72);
      expect(game.placementPreview, isNull);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'mobile pinch and drag preserve selection, and Build alone spends salvage',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(
        left: 47,
        right: 47,
        bottom: 21,
      );
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      mockAudio(tester);
      final audio = _ConsoleTrace();
      addTearDown(audio.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(
            createRun: initialCampaign.open,
            audio: audio,
            onMenu: () {},
            leg: 0,
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final widget = find.byType(GameWidget<ConsoleMap>);
      final game = tester.widget<GameWidget<ConsoleMap>>(widget).game!;
      expect(game.isLoaded, true);
      expect(tester.takeException(), isNull);

      expect(tester.getRect(widget), const Rect.fromLTWH(0, 0, 844, 390));
      for (final gun in Gun.values) {
        expect(
          find.byKey(ValueKey('touch-weapon-model-${gun.name}')),
          findsOneWidget,
        );
      }
      await tester.tap(find.byKey(const ValueKey('touch-weapon-model-tether')));
      await tester.pump();
      expect(game.buildGun, Gun.tether);
      await tester.tap(
        find.byKey(const ValueKey('touch-weapon-model-repeater')),
      );
      await tester.pump();
      expect(game.buildGun, Gun.repeater);
      expect(tester.getRect(find.text('Pause')).right, lessThan(844 - 47));
      final salvage = find.byKey(const ValueKey('salvage-readout'));
      final salvagePosition = tester.getTopLeft(salvage);
      expect(salvagePosition.dy, lessThan(24));
      expect(
        find.descendant(of: salvage, matching: find.text('120')),
        findsOneWidget,
      );

      final center = tester.getCenter(widget);
      final anchor = game.toWorld(center);
      final zoom = game.zoom;
      final first = await tester.startGesture(
        center - const Offset(40, 0),
        pointer: 11,
      );
      final second = await tester.startGesture(
        center + const Offset(40, 0),
        pointer: 12,
      );
      await first.moveBy(const Offset(-10, 0));
      await second.moveBy(const Offset(10, 0));
      await second.up();
      await first.up();
      expect(game.zoom, closeTo(zoom * 1.25, .01));
      expect((game.toWorld(center) - anchor).distance, lessThan(.01));
      expect(game.selectedPad, isNull);

      final old = game.cameraCenter;
      await tester.dragFrom(center, const Offset(-48, 0));
      expect(game.cameraCenter.dx, greaterThan(old.dx));
      expect(game.selectedPad, isNull);
      expect(game.run.towers, isEmpty);

      game.focusAt(game.run.mission.pads.first);
      await tester.pump();
      await tester.tapAt(center);
      await tester.pump();
      expect(game.selectedPad, 0);
      expect(game.placementPreview, (0, Gun.repeater));
      expect(game.run.towers, isEmpty);
      expect(game.run.salvage, 120);
      expect(audio.buttons.last, ConsoleSound.select);
      await tester.tap(find.byKey(const ValueKey('touch-weapon-model-tether')));
      await tester.pump();
      expect(game.placementPreview, (0, Gun.tether));
      await tester.tap(
        find.byKey(const ValueKey('touch-weapon-model-repeater')),
      );
      await tester.pump();
      expect(game.placementPreview, (0, Gun.repeater));
      final beforeBuild = audio.buttons.length;
      await tester.tap(find.text('Build · 30'));
      expect(audio.buttons, hasLength(beforeBuild));
      await tester.pump();
      expect(game.run.towers.keys, [0]);
      expect(game.placementPreview, isNull);
      expect(game.run.salvage, 90);
      expect(
        find.descendant(of: salvage, matching: find.text('90')),
        findsOneWidget,
      );
      expect(tester.getTopLeft(salvage), salvagePosition);
      expect(
        find.byKey(const ValueKey('touch-inspection-model')),
        findsOneWidget,
      );

      final beforePause = audio.buttons.length;
      final panel = find.byKey(const ValueKey('console-overlay-panel'));
      await tester.tap(find.text('Pause'));
      await tester.pump();
      expect(game.run.paused, isTrue);
      expect(tester.getRect(panel).right, 844 - 47);
      await tester.tap(find.text('Controls'));
      await tester.pump();
      expect(find.text('Field controls'), findsOneWidget);
      await tester.tap(find.text('Back to pause'));
      await tester.pump();
      await tester.tap(find.text('Restart'));
      await tester.pump();
      expect(find.text('Restart run?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(game.run.towers.keys, [0]);
      expect(game.run.paused, isTrue);
      await tester.tap(find.text('Resume'));
      await tester.pump();
      expect(panel, findsNothing);
      expect(game.run.paused, isFalse);
      expect(audio.buttons.skip(beforePause), [
        ConsoleSound.hold,
        ConsoleSound.open,
        ConsoleSound.close,
        ConsoleSound.hold,
        ConsoleSound.close,
        ConsoleSound.resume,
      ]);
      await tester.tap(find.bySemanticsLabel('Zoom in'));
      expect(audio.buttons.last, ConsoleSound.select);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
  testWidgets(
    'a mobile depot wave alert flies to the battery and returns without pinching',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(
        left: 47,
        right: 47,
        bottom: 21,
      );
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      mockAudio(tester);
      final run = initialCampaign.open();
      final depotPad = run.mission.pads.length - 1;
      run
        ..place(depotPad, Gun.repeater)
        ..dispatch();
      for (var stage = 0; stage < 2; stage++) {
        run.distance = run.mission.waves[stage].at;
        for (var step = 0; step < 90; step++) {
          run.tick(.25);
          run.contacts.clear();
        }
      }
      run.distance = run.track.total * .62;
      run.tick(.01);
      final battery = run.towers[depotPad]!.at;
      await tester.pumpWidget(
        MaterialApp(
          home: DispatchScreen(createRun: () => run, onMenu: () {}, leg: 0),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      final gameWidget = find.byType(GameWidget<ConsoleMap>);
      final game = tester.widget<GameWidget<ConsoleMap>>(gameWidget).game!;
      game.focusAt(run.train.$1);
      game.update(.1);
      await tester.pump();
      final origin = game.cameraView;
      final alert = find.bySemanticsLabel(RegExp(r'^Focus Depot rail wave'));
      expect(alert, findsOneWidget);
      await tester.tap(alert);
      expect(game.cameraView, origin);
      game.update(.2);
      expect((game.cameraCenter - origin.center).distance, greaterThan(100));
      expect(game.zoom, lessThan(origin.zoom));
      game.update(.5);
      await tester.pump();
      expect(game.visibleField.contains(battery), isTrue);
      expect(game.visibleField.contains(run.track.points.first), isTrue);

      await tester.tapAt(game.origin + battery * game.magnification);
      await tester.pump();
      expect(game.selectedPad, depotPad);
      await tester.tap(find.text('Upgrade · 24'));
      await tester.pump();
      expect(run.towers[depotPad]!.level, 1);
      expect(run.towers[depotPad]!.refitting, isTrue);
      expect(find.text('Refit Mk 2 · 10s'), findsOneWidget);
      expect(find.text('Upgrade · 24'), findsNothing);
      await tester.tap(find.text('Return'));
      expect(game.cameraCenter, isNot(origin.center));
      game.update(.7);
      await tester.pump();
      expect(game.cameraView, origin);
      expect(find.text('Return'), findsNothing);

      await tester.tap(find.text('Map'));
      game.update(.7);
      await tester.pump();
      expect(game.zoom, 1);
      await tester.tapAt(
        game.origin + run.track.points.first * game.magnification,
      );
      game.update(.16);
      expect(game.zoom, greaterThan(1));
      final gesture = await tester.startGesture(const Offset(400, 190));
      final pressed = game.cameraView;
      game.update(.6);
      expect(game.cameraView, pressed);
      await gesture.moveBy(const Offset(-35, 0));
      expect(game.cameraCenter.dx, greaterThan(pressed.center.dx));
      await gesture.up();

      await tester.tap(find.text('Train'));
      game.update(.65);
      await tester.pump();
      expect((game.cameraCenter - run.train.$1).distance, lessThan(8));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
