import 'package:iron_meridian/campaign_progress.dart';
import 'package:iron_meridian/console_map.dart';
import 'package:iron_meridian/main.dart';
import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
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
      expect(find.text('IRON MERIDIAN'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final game = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      expect(game.isLoaded, isTrue);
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
      final widget = find.byType(GameWidget<ConsoleMap>);
      final game = tester.widget<GameWidget<ConsoleMap>>(widget).game!;
      expect(game.isLoaded, true);
      expect(tester.takeException(), isNull);

      expect(tester.getRect(widget), const Rect.fromLTWH(0, 0, 844, 390));
      for (final name in ['repeater', 'lance', 'mortar', 'arc']) {
        expect(
          find.byKey(ValueKey('touch-weapon-model-$name')),
          findsOneWidget,
        );
      }
      expect(tester.getRect(find.text('Pause')).right, lessThan(844 - 47));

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
      expect(game.run.towers, isEmpty);
      expect(game.run.salvage, 95);
      await tester.tap(find.text('Build · 35'));
      await tester.pump();
      expect(game.run.towers.keys, [0]);
      expect(game.run.salvage, 60);
      expect(
        find.byKey(const ValueKey('touch-inspection-model')),
        findsOneWidget,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    variant: const TargetPlatformVariant({TargetPlatform.iOS}),
  );
}
