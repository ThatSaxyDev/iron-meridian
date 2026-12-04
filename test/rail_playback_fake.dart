import 'package:flutter/services.dart';
import 'package:iron_freight/audio/dispatch_audio.dart';
import 'package:iron_freight/audio/rail_playback.dart';

DispatchAudio silentAudio() =>
    DispatchAudio(waitForGesture: true, playback: RecordingPlayback());

class RecordingPlayback implements RailPlayback {
  final calls = <MethodCall>[];
  bool? _enabled;

  @override
  Future<void> prepare(
    Iterable<String> effects,
    Set<String> variableRateLoops,
  ) async {
    calls.add(MethodCall('prepare', effects.toList()));
  }

  @override
  void setOutputEnabled(bool enabled, {bool retry = false}) {
    if (_enabled == enabled) return;
    _enabled = enabled;
    calls.add(MethodCall('output', enabled));
  }

  @override
  void loop(String asset, double gain, double pan, double rate) {
    calls.add(
      MethodCall('loop', {
        'name': asset,
        'gain': gain,
        'pan': pan,
        'rate': rate,
      }),
    );
  }

  @override
  bool play(
    int id,
    String asset,
    double gain,
    double pan, {
    required bool console,
  }) {
    calls.add(
      MethodCall('play', {
        'id': id,
        'name': asset,
        'gain': gain,
        'pan': pan,
        if (console) 'console': true,
      }),
    );
    return true;
  }

  @override
  void spatial(int id, double gain, double pan) {
    calls.add(
      MethodCall('spatial', [
        {'id': id, 'gain': gain, 'pan': pan},
      ]),
    );
  }

  @override
  void stopVoices(Iterable<int> ids) {}

  @override
  void stopEffects() => calls.add(const MethodCall('stopEffects'));

  @override
  Future<void> dispose() async {}
}
