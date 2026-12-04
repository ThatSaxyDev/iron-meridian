import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/gameplay/chart/console_map.dart';
import 'package:iron_freight/gameplay/simulation/field_tutorial.dart';
import 'package:iron_freight/gameplay/dispatch/dispatch_screen.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';
import 'package:iron_freight/gameplay/dispatch/tutorial/tutorial_prompt.dart';

import 'rail_playback_fake.dart';

void main() {
  testWidgets('tutorial outline fades slowly and respects reduced motion', (
    tester,
  ) async {
    Widget outline({required bool reduced}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: TutorialControlOutline(
          active: true,
          child: SizedBox(width: 44, height: 44),
        ),
      ),
    );
    double opacity() => tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;

    await tester.pumpWidget(outline(reduced: false));
    expect(opacity(), 1);
    await tester.pump(const Duration(milliseconds: 1150));
    expect(opacity(), closeTo(.25, .01));
    await tester.pump(const Duration(milliseconds: 1150));
    expect(opacity(), closeTo(1, .01));

    await tester.pumpWidget(outline(reduced: true));
    await tester.pump(const Duration(milliseconds: 1150));
    expect(opacity(), 1);
  });

  _testControls();
  test('the guided drill requires the exact pad and gun at each step', () {
    final run = FieldTutorial();
    run.dispatch();
    expect(run.phase, Phase.staging);
    for (final (pad, gun) in [
      (0, Gun.repeater),
      (1, Gun.mortar),
      (3, Gun.lance),
    ]) {
      expect(run.suggestedPad, pad);
      for (var other = 0; other < run.mission.pads.length; other++) {
        if (other != pad) expect(run.place(other, gun), isFalse);
      }
      expect(run.place(pad, Gun.rocket), isFalse);
      expect(run.suggestedPad, pad);
      expect(run.place(pad, gun), isTrue);
    }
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

void _testControls() {
  testWidgets(
    'the player can complete and replay the tutorial through the field console',
    (tester) async {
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
            audio: silentAudio(),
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

      // Pad 3 used to accept the Repeater even when pad 1 was marked.
      await tapChart(run.mission.pads[2]);
      expect(run.towers, isEmpty);
      expect(map.selectedPad, isNull);
      expect(map.placementPreview, isNull);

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
