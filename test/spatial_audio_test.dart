import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/audio/dispatch_audio.dart';
import 'package:iron_freight/gameplay/simulation/operation.dart';
import 'package:iron_freight/audio/spatial_audio.dart';

import 'rail_playback_fake.dart';

ChartListener listener(Offset center, {double zoom = 5}) => ChartListener(
  center: center,
  viewport: const Size(840, 400),
  magnification: zoom * .21,
  zoom: zoom,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'overview keeps the width of the chart audible at distant perspective',
    () {
      final overview = listener(Offset.zero, zoom: 1).hear(Offset.zero);
      final rim = listener(Offset.zero, zoom: 1).hear(const Offset(2000, 950));
      final focused = listener(Offset.zero).hear(Offset.zero);
      expect(
        overview.gain,
        inInclusiveRange(focused.gain * .4, focused.gain * .5),
      );
      expect(overview.distance, 1);
      expect(rim.distance, 1);
      expect(rim.gain, greaterThan(.12));
      expect(rim.pan, greaterThan(.25));
      expect(focused.distance, 0);
    },
  );

  test('a crowded sector stays distant at overview zoom', () {
    final point = listener(Offset.zero, zoom: 1).hear(Offset.zero);
    final crowd = MotionMix();
    for (var i = 0; i < 60; i++) {
      crowd.add(point, 1);
    }
    expect(crowd.level.gain, lessThan(.64));
    expect(crowd.level.gain, greaterThan(.43));
  });

  test('camera focus changes separation and stereo placement', () {
    final left = listener(const Offset(80, 0)).hear(Offset.zero);
    final right = listener(const Offset(-80, 0)).hear(Offset.zero);
    final away = listener(const Offset(700, 0)).hear(Offset.zero);
    expect(left.pan, lessThan(0));
    expect(right.pan, closeTo(-left.pan, .001));
    expect(away.gain, lessThan(left.gain * .1));
    final mix = MotionMix()
      ..add(left, .9)
      ..add(listener(const Offset(-700, 0)).hear(Offset.zero), 1);
    expect(mix.level.pan, closeTo(left.pan, .02));
  });

  test(
    'focus loss silences effects and restores only eligible loops',
    () async {
      final playback = RecordingPlayback();
      final audio = DispatchAudio(waitForGesture: false, playback: playback);
      addTearDown(audio.dispose);
      audio.menu(title: true);
      audio.foreground(false);
      audio.console(ConsoleSound.open);
      audio.foreground(true);
      expect(
        playback.calls
            .where((call) => call.method == 'output')
            .map((call) => call.arguments),
        [true, false, true],
      );
      expect(
        playback.calls
            .where((call) => call.method == 'loop')
            .map((call) => (call.arguments as Map)['gain']),
        [.57, 0, .57],
      );
      expect(playback.calls.where((call) => call.method == 'play'), isEmpty);

      audio.muted = true;
      audio.foreground(false);
      audio.foreground(true);
      expect(
        playback.calls.lastWhere((call) => call.method == 'output').arguments,
        false,
      );
      expect(
        playback.calls
            .lastWhere((call) => call.method == 'loop')
            .arguments['gain'],
        0,
      );
    },
  );

  test('playing tails and moving units respond to the camera', () async {
    final playback = RecordingPlayback();
    final calls = playback.calls;
    final audio = DispatchAudio(waitForGesture: false, playback: playback);
    addTearDown(audio.dispose);
    await audio.prepare();
    final prepared =
        calls.singleWhere((call) => call.method == 'prepare').arguments as List;
    expect(prepared, contains('mortar_far'));
    expect(prepared, contains('console_select'));
    final assetManifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = assetManifest.listAssets();
    expect(assets.where((path) => path.startsWith('assets/audio/')), isEmpty);
    for (final name in [
      ...prepared,
      'title_theme',
      'locomotive_idle',
      'locomotive_idle_far',
      'traction',
      'traction_far',
      'turret_swivel',
      'pursuer_drive',
      'bastion_drive',
    ]) {
      expect(assets, contains('assets/rail_audio/$name.wav'));
    }
    audio.menu();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.where((call) => call.method == 'loop'), isEmpty);
    Map lastLoop(String name) =>
        calls
                .lastWhere(
                  (call) =>
                      call.method == 'loop' &&
                      (call.arguments as Map)['name'] == name,
                )
                .arguments
            as Map;

    audio.menu(title: true);
    audio.console(ConsoleSound.open);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lastLoop('title_theme')['gain'], greaterThan(0));
    final titleClick = calls.singleWhere((call) => call.method == 'play');
    expect(titleClick.arguments, containsPair('console', true));
    calls.remove(titleClick);

    final run = Operation();
    audio.operation(
      run,
      active: false,
      paused: false,
      listener: listener(run.train.$1),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lastLoop('title_theme')['gain'], 0);
    expect(lastLoop('locomotive_idle')['gain'], greaterThan(.4));
    expect(
      calls.where(
        (call) =>
            call.method == 'loop' &&
            (call.arguments as Map)['name'] == 'traction',
      ),
      isEmpty,
    );
    run.dispatch();
    run.distance = 400;
    run.speed = run.driveLimit;
    final source = run.train.$1;
    final contact = Bogey(
      42,
      Lane.upper,
      Contact.interceptor,
      path: RailPath([
        source + const Offset(55, 0),
        source + const Offset(200, 0),
      ]),
    )..motionSpeed = 45;
    run.contacts.add(contact);

    audio.operation(
      run,
      active: true,
      paused: false,
      listener: listener(source, zoom: 1),
    );
    audio.play(Cue.mortar, source: source);
    await Future<void>.delayed(const Duration(milliseconds: 35));
    final start =
        calls.singleWhere((call) => call.method == 'play').arguments as Map;
    expect(start['name'], 'mortar_far');
    expect(start['gain'], closeTo(.55 * .43, .001));
    expect(
      calls
          .where((call) => call.method == 'loop')
          .map((call) => (call.arguments as Map)['name']),
      contains('traction_far'),
    );

    audio.operation(
      run,
      active: true,
      paused: false,
      listener: listener(source + const Offset(-115, 0)),
    );
    await Future<void>.delayed(const Duration(milliseconds: 35));
    final spatial =
        calls.lastWhere((call) => call.method == 'spatial').arguments as List;
    final update = spatial.single as Map;
    expect(update['id'], start['id']);
    expect(update['gain'], greaterThan(start['gain'] as double));
    expect(update['pan'], greaterThan(0));

    final engine =
        calls
                .lastWhere(
                  (call) =>
                      call.method == 'loop' &&
                      (call.arguments as Map)['name'] == 'pursuer_drive',
                )
                .arguments
            as Map;
    expect(engine['gain'], greaterThan(.12));
    expect(engine['pan'], greaterThan(0));
    contact.motionSpeed = 0;
    audio.operation(
      run,
      active: true,
      paused: false,
      listener: listener(contact.at),
    );
    audio.console(ConsoleSound.select, pan: -.3);
    await Future<void>.delayed(const Duration(milliseconds: 35));
    final goneQuiet =
        calls
                .lastWhere(
                  (call) =>
                      call.method == 'loop' &&
                      (call.arguments as Map)['name'] == 'pursuer_drive',
                )
                .arguments
            as Map;
    expect(goneQuiet['gain'], 0);
    final ui =
        calls.lastWhere((call) => call.method == 'play').arguments as Map;
    expect(ui['name'], 'console_select');
    expect(ui['pan'], -.3);
    expect(ui['gain'], closeTo(.34, .001));
    expect(ui['console'], isTrue);
    expect(start.containsKey('console'), isFalse);
    final offscreen = source + const Offset(1700, 900);
    audio.play(Cue.trainHit, source: offscreen);
    audio.play(Cue.trainCritical, source: offscreen);
    await Future<void>.delayed(Duration.zero);
    final warningCues = calls
        .where((call) => call.method == 'play')
        .map((call) => call.arguments as Map)
        .where((cue) => (cue['name'] as String).startsWith('train_'))
        .toList();
    expect(warningCues.map((cue) => cue['name']), [
      'train_hit',
      'train_critical',
    ]);
    expect(warningCues.map((cue) => cue['gain']), [.72, .63]);
    expect(warningCues.every((cue) => cue['console'] == true), isTrue);

    expect(
      calls
          .where((call) => call.method == 'loop')
          .map((call) => (call.arguments as Map)['name']),
      isNot(contains('machine_ambience')),
    );
    final plays = calls.where((call) => call.method == 'play').length;
    audio.muted = true;
    audio.console(ConsoleSound.close);
    await Future<void>.delayed(Duration.zero);
    expect(calls.any((call) => call.method == 'stopEffects'), isTrue);
    expect(calls.where((call) => call.method == 'play'), hasLength(plays));
    expect(lastLoop('locomotive_idle')['gain'], 0);
  });
}
