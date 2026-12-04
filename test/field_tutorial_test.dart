import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/console_map.dart';
import 'package:iron_freight/field_tutorial.dart';
import 'package:iron_freight/main.dart';
import 'package:iron_freight/operation.dart';

import 'dispatch_mount_test.dart' show mockAudio;

void main() {
  _testControls();
  for (final upper in [0, 2]) {
    for (final lower in [1, 3]) {
      test('the $upper/$lower battery can finish the guided drill', () {
        final run = FieldTutorial();
        run.dispatch();
        expect(run.phase, Phase.staging);
        expect(run.place(1, Gun.repeater), isFalse);
        expect(run.place(upper, Gun.mortar), isFalse);
        expect(run.place(upper, Gun.repeater), isTrue);
        expect(run.place(lower, Gun.mortar), isTrue);
        expect(run.place(lower == 1 ? 3 : 1, Gun.lance), isTrue);
        run.dispatch();

        void waitUntil(bool Function() reached) {
          for (var i = 0; i < 90 * 65 && !reached(); i++) {
            run.tick(1 / 90);
            run.audioEvents.clear();
          }
          expect(
            reached(),
            isTrue,
            reason: '${run.lesson} at ${run.elapsed}s, ${run.destroyed} kills',
          );
        }

        run.tick(1);
        expect(run.elapsed, 0);
        run.confirmTrainView();
        waitUntil(() => run.scout != null);
        run.tick(1);
        expect(run.elapsed, lessThan(.1));
        run.designate(run.scout);
        waitUntil(() => run.lesson == TutorialLesson.weapons);
        final hold = run.elapsed;
        run.tick(1);
        expect(run.elapsed, hold);
        run.paused = true;
        run.transfer(Power.guns);
        expect(run.lesson, TutorialLesson.weapons);
        run.paused = false;
        run.transfer(Power.guns);
        waitUntil(() => run.lesson == TutorialLesson.drive);
        expect(run.power, Power.guns);
        run.transfer(Power.drive);
        waitUntil(() => run.lesson == TutorialLesson.complete);
        expect(run.phase, Phase.won);
        expect(run.trainHull, greaterThan(0));
        expect(
          run.integrity,
          maxGate,
          reason: "finished at ${run.elapsed}, ${run.destroyed} kills",
        );
        expect(run.destroyed, 6);
      });
    }
  }
}

void _testControls() {
  testWidgets(
    'the player can complete and replay the tutorial through the field console',
    (tester) async {
      mockAudio(tester);
      final touch = defaultTargetPlatform == TargetPlatform.iOS;
      tester.view.physicalSize = touch
          ? const Size(844, 390)
          : const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var clears = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: DispatchScreen(
            createRun: FieldTutorial.new,
            onMenu: () {},
            onCleared: (_) => clears++,
          ),
        ),
      );
      final map = tester
          .widget<GameWidget<ConsoleMap>>(find.byType(GameWidget<ConsoleMap>))
          .game!;
      for (var attempt = 0; attempt < 10 && !map.isLoaded; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(map.isLoaded, isTrue);
      final run = map.run as FieldTutorial;

      Future<void> tapChart(Offset world) async {
        await tester.tapAt(map.origin + world * map.magnification);
        await tester.pump();
      }

      const digits = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
      ];
      for (final gun in [Gun.repeater, Gun.mortar, Gun.lance]) {
        if (touch) {
          await tester.tap(find.byKey(ValueKey('weapon-slot-${gun.name}')));
          await tester.pump();
        } else {
          await tester.sendKeyEvent(digits[gun.index]);
          await tester.pump();
        }
        final pad = run.suggestedPad!;
        await tapChart(run.mission.pads[pad]);
        if (touch) {
          await tester.tap(find.text('Build · ${gun.cost}'));
          await tester.pump();
        }
        expect(run.towers[pad]?.kind, gun);
      }

      expect(find.text('Send the train'), findsOneWidget);
      await tester.tap(find.text(touch ? 'Dispatch' : 'Dispatch train'));
      await tester.pump();
      await tester.tap(find.text('Train'));
      await tester.pump();
      map.update(.11);
      await tester.pump();
      expect(run.scout, isNotNull);
      await tester.tap(find.text('Show me'));
      await tester.pump();
      await tapChart(run.scout!.at);

      Future<void> advanceTo(TutorialLesson lesson) async {
        for (var i = 0; i < 900 && run.lesson != lesson; i++) {
          map.update(.11);
        }
        await tester.pump();
        expect(run.lesson, lesson);
      }

      await advanceTo(TutorialLesson.weapons);
      await tester.tap(find.text('Weapons'));
      await tester.pump();
      await advanceTo(TutorialLesson.drive);
      await tester.tap(find.text('Drive'));
      await tester.pump();
      await advanceTo(TutorialLesson.complete);
      expect(find.text('Tutorial complete'), findsOneWidget);
      expect(clears, 1);
      await tester.tap(find.text('Replay tutorial'));
      await tester.pump();
      expect((map.run as FieldTutorial).lesson, TutorialLesson.repeater);
      expect(map.run.towers, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.iOS,
    }),
  );
}
