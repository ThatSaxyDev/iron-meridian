import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

/// Playback commands emitted by the chart mixer.
abstract interface class RailPlayback {
  Future<void> prepare(Iterable<String> effects, Set<String> variableRateLoops);
  void setOutputEnabled(bool enabled, {bool retry = false});
  void loop(String asset, double gain, double pan, double rate);
  bool play(
    int id,
    String asset,
    double gain,
    double pan, {
    required bool console,
  });
  void spatial(int id, double gain, double pan);
  void stopVoices(Iterable<int> ids);
  void stopEffects();
  Future<void> dispose();
}

class SoLoudRailPlayback implements RailPlayback {
  static const _session = MethodChannel('dev.ironfreight/audio_session');
  static const _mixFade = Duration(milliseconds: 35);

  final _engine = SoLoud.instance;
  final _assets = <String, Future<AudioSource>>{};
  final _loaded = <String, AudioSource>{};
  final _loops = <String, _SoLoudLoop>{};
  final _effects = <int, ({String asset, SoundHandle handle, bool console})>{};
  Set<String> _variableRateLoops = const {};
  Future<void>? _initialization;
  Future<void>? _preparation;
  Future<void>? _outputWork;
  Timer? _retry;
  bool _ownsEngine = false;
  bool _enabled = false;
  bool _outputRunning = false;
  bool _restartRequested = false;
  bool _closed = false;
  int _retries = 0;

  bool get _iOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool get _ready => _ownsEngine && _engine.isInitialized;

  Future<void> _initialize() =>
      _initialization ??= _start().onError((Object error, StackTrace stack) {
        _initialization = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _start() async {
    await _engine.init();
    _ownsEngine = true;
    _engine.setGlobalVolume(0);
    // Eight loops, eighteen regular effects and up to five priority/UI cues.
    _engine.setMaxActiveVoiceCount(32);
    if (_iOS && !_closed) {
      _session.setMethodCallHandler((call) async {
        if (call.method == 'recover' && _enabled && !_closed) {
          _restartRequested = true;
          _retries = 0;
          _syncOutput();
        }
      });
    }
    _syncOutput();
  }

  @override
  Future<void> prepare(
    Iterable<String> effects,
    Set<String> variableRateLoops,
  ) => _preparation ??= _preload(effects, variableRateLoops);

  Future<void> _preload(
    Iterable<String> effects,
    Set<String> variableRateLoops,
  ) async {
    _variableRateLoops = variableRateLoops;
    try {
      await _initialize();
      final queue = effects.iterator;
      Future<void> warmAssets() async {
        while (!_closed && queue.moveNext()) {
          final name = queue.current;
          try {
            await _load(name);
          } catch (error) {
            debugPrint('Audio asset $name unavailable: $error');
          }
        }
      }

      // Decode in bounded batches on phones and avoid flooding browser requests.
      await Future.wait(List.generate(8, (_) => warmAssets()));
    } catch (error) {
      _preparation = null;
      debugPrint('Audio initialization failed: $error');
    }
  }

  Future<AudioSource> _load(String name) => _assets.putIfAbsent(name, () async {
    try {
      final sound = await _engine.loadAsset('assets/rail_audio/$name.wav');
      if (!_closed) {
        if (_variableRateLoops.contains(name)) {
          sound.filters.pitchShiftFilter.activate();
        }
        _loaded[name] = sound;
      }
      return sound;
    } catch (_) {
      _assets.remove(name);
      rethrow;
    }
  });

  @override
  void setOutputEnabled(bool enabled, {bool retry = false}) {
    if (_closed) return;
    if (_enabled == enabled && !(enabled && retry && _retries >= 3)) return;
    _enabled = enabled;
    _retry?.cancel();
    _retries = 0;
    if (!enabled && _ready) _engine.setGlobalVolume(0);
    _syncOutput();
  }

  void _syncOutput() {
    if (!_ready || _outputWork != null || (_closed && !_outputRunning)) return;
    if (_enabled == _outputRunning && !_restartRequested) return;
    _outputWork = _applyOutput().whenComplete(() {
      _outputWork = null;
      if (_retry?.isActive != true && _retries < 3) _syncOutput();
    });
  }

  Future<void> _applyOutput() async {
    final enable = _enabled && !_closed;
    final restart = _restartRequested;
    _restartRequested = false;
    try {
      if (!enable || restart) {
        _outputRunning = false;
        if (!kIsWeb) await _engine.stopAudioDevice(force: true);
        if (!enable && _iOS) {
          await _session.invokeMethod<void>('deactivate');
        }
      }
      if (enable && _enabled && !_closed) {
        if (_iOS) await _session.invokeMethod<void>('activate');
        if (!_enabled || _closed) {
          if (_iOS) await _session.invokeMethod<void>('deactivate');
          return;
        }
        await _engine.startAudioDevice();
        _outputRunning = true;
        _retries = 0;
        if (_enabled && !_closed) {
          _engine.setGlobalVolume(1);
          for (final entry in _loops.entries) {
            _applyLoop(entry.key, entry.value);
          }
        }
      }
    } catch (error) {
      debugPrint('Audio output unavailable: $error');
      if (_enabled && !_closed && ++_retries < 3) {
        _retry = Timer(
          Duration(milliseconds: 150 << (_retries - 1)),
          _syncOutput,
        );
      } else if (!_enabled) {
        _outputRunning = false;
      }
    }
  }

  @override
  void loop(String asset, double gain, double pan, double rate) {
    if (_closed) return;
    final track = _loops.putIfAbsent(asset, _SoLoudLoop.new)
      ..gain = gain
      ..pan = pan
      ..rate = rate;
    if (_loaded.containsKey(asset)) {
      _applyLoop(asset, track);
    } else if (gain > 0 && !track.loading) {
      track.loading = true;
      unawaited(
        _initialize()
            .then((_) async {
              if (!_closed) {
                await _load(asset);
                _applyLoop(asset, track);
              }
            })
            .catchError((Object error) {
              debugPrint('Audio loop $asset unavailable: $error');
            })
            .whenComplete(() => track.loading = false),
      );
    }
  }

  void _applyLoop(String asset, _SoLoudLoop track) {
    if (_closed || !_ready) return;
    final current = track.handle;
    final existing = current != null && _engine.getIsValidVoiceHandle(current);
    if (track.gain == 0 || !_enabled || !_outputRunning) {
      if (existing && !track.paused) {
        _engine.setPause(current, true);
        track.paused = true;
      }
      return;
    }
    final source = _loaded[asset];
    if (source == null) return;
    final handle = existing
        ? current
        : _engine.play(
            source,
            volume: track.gain,
            pan: track.pan,
            looping: true,
            paused: true,
          );
    track.handle = handle;
    if (track.paused || !existing) {
      _engine.setVolume(handle, track.gain);
    } else if (track.sentGain != track.gain) {
      _engine.fadeVolume(handle, track.gain, _mixFade);
    }
    track.sentGain = track.gain;
    _engine.setPan(handle, track.pan);
    if (_variableRateLoops.contains(asset) &&
        (!existing || track.sentRate != track.rate)) {
      // AVAudioPlayer varied tempo without shifting pitch. Keep that behavior.
      source.filters.pitchShiftFilter.timeStretch(handle, track.rate);
      track.sentRate = track.rate;
    }
    if (track.paused || !existing) {
      _engine.setPause(handle, false);
      track.paused = false;
    }
  }

  @override
  bool play(
    int id,
    String asset,
    double gain,
    double pan, {
    required bool console,
  }) {
    final source = _loaded[asset];
    if (!_enabled || !_outputRunning || !_ready || source == null || _closed) {
      return false;
    }
    _effects.removeWhere(
      (_, voice) => !_engine.getIsValidVoiceHandle(voice.handle),
    );
    final limit = console ? (asset == 'train_critical' ? 5 : 4) : 18;
    final active = _effects.values;
    if (active.where((voice) => voice.console == console).length >= limit ||
        active.where((voice) => voice.asset == asset).length >= 3) {
      return false;
    }
    try {
      final handle = _engine.play(source, volume: gain, pan: pan);
      if (!_engine.getIsValidVoiceHandle(handle)) return false;
      _effects[id] = (asset: asset, handle: handle, console: console);
      return true;
    } catch (error) {
      debugPrint('Audio cue $asset unavailable: $error');
      return false;
    }
  }

  @override
  void spatial(int id, double gain, double pan) {
    final handle = _effects[id]?.handle;
    if (!_ready || handle == null || !_engine.getIsValidVoiceHandle(handle)) {
      return;
    }
    _engine.setPan(handle, pan);
    _engine.fadeVolume(handle, gain, _mixFade);
  }

  @override
  void stopVoices(Iterable<int> ids) {
    for (final id in ids.toList()) {
      final voice = _effects.remove(id);
      if (_ready && voice != null) unawaited(_engine.stop(voice.handle));
    }
  }

  @override
  void stopEffects() => stopVoices(_effects.keys);

  @override
  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _enabled = false;
    _retry?.cancel();
    if (_iOS) _session.setMethodCallHandler(null);
    await _initialization?.catchError((Object _) {});
    await _outputWork;
    if (_ready) {
      _engine.setGlobalVolume(0);
      _engine.deinit();
      if (_iOS) {
        await _session
            .invokeMethod<void>('deactivate')
            .catchError((Object _) {});
      }
    }
    _assets.clear();
    _loaded.clear();
    _loops.clear();
    _effects.clear();
  }
}

class _SoLoudLoop {
  SoundHandle? handle;
  bool loading = false;
  bool paused = true;
  double gain = 0;
  double pan = 0;
  double rate = 1;
  double sentGain = 0;
  double sentRate = 1;
}
