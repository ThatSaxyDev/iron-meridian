import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'operation.dart';

class DispatchAudio {
  DispatchAudio({bool? waitForGesture})
    : _unlocked = !(waitForGesture ?? kIsWeb);

  bool _muted = false;
  bool _foreground = true;
  bool _unlocked;
  bool _closed = false;
  bool _inOperation = false;
  bool _active = false;
  double _traction = 0;
  double _swivelEnvelope = 0;
  Future<void>? _load;
  final _room = _LoopTrack('machine_ambience');
  final _motor = _LoopTrack('traction', variableRate: true);
  final _turret = _LoopTrack('turret_swivel', variableRate: true);
  final _pools = <String, AudioPool>{};
  final _cool = <String, int>{};
  final _clock = Stopwatch()..start();

  Future<void> prepare() => _load ??= Future.wait([
    for (final name in [
      'repeater',
      'lance',
      'mortar',
      'mortar_impact',
      'arc',
      'strike',
      'breach',
      'switch',
      'build',
      'flood',
    ])
      _pool(name),
  ]);

  Future<void> _pool(String name) async {
    try {
      final pool = await AudioPool.createFromAsset(
        path: 'audio/$name.wav',
        maxPlayers: 3,
      );
      if (_closed) {
        await pool.dispose();
      } else {
        _pools[name] = pool;
      }
    } catch (error) {
      debugPrint('Sound unavailable: $name');
    }
  }

  bool get muted => _muted;
  set muted(bool value) {
    _muted = value;
    _mix();
  }

  void foreground(bool visible) {
    _foreground = visible;
    _mix();
  }

  void userGesture() {
    _unlocked = true;
    _mix();
  }

  void menu() {
    _inOperation = false;
    _active = false;
    _swivelEnvelope = 0;
    _mix();
  }

  void operation({
    required bool active,
    double traction = 0,
    double swivel = 0,
  }) {
    _inOperation = true;
    _active = active;
    _traction = traction.clamp(0.0, 1.0);
    final turning = swivel < .055 ? 0.0 : swivel.clamp(0.0, 1.0);
    _swivelEnvelope = active
        ? _swivelEnvelope +
              (turning - _swivelEnvelope) *
                  (turning > _swivelEnvelope ? .74 : .37)
        : 0;
    _mix();
  }

  bool get _audible => !_closed && !_muted && _foreground && _unlocked;

  void _mix() {
    if (_closed) return;
    final sound = _audible;
    final playCombat = sound && _active;
    // Keep the same transport across scenes. The room sits behind weapon cues.
    _room.mix(sound ? (_active ? .45 : (_inOperation ? .31 : .38)) : 0);
    _motor.mix(playCombat ? _traction * .17 : 0, rate: .74 + _traction * .26);
    _turret.mix(
      playCombat ? _swivelEnvelope * .24 : 0,
      rate: .80 + _swivelEnvelope * .24,
    );
  }

  void play(Cue cue) {
    if (!_audible || cue == Cue.arcLink) return;
    final (name, volume, minimumGap) = switch (cue) {
      Cue.repeater => ('repeater', .29, 88),
      Cue.lance => ('lance', .59, 165),
      Cue.mortar => ('mortar', .54, 140),
      Cue.mortarImpact => ('mortar_impact', .68, 200),
      Cue.arc || Cue.arcLink => ('arc', .48, 110),
      Cue.hit || Cue.disable => ('strike', .42, 145),
      Cue.kill => ('strike', .23, 160),
      Cue.breach => ('breach', .59, 205),
      Cue.trainHit || Cue.gunHit => ('breach', .76, 160),
      Cue.intercept => ('switch', .45, 280),
      Cue.build => ('build', .44, 90),
      Cue.switchPower || Cue.dock || Cue.wave => ('switch', .53, 120),
      Cue.jam => ('switch', .32, 200),
      Cue.flood => ('flood', .56, 500),
    };
    final pool = _pools[name];
    final now = _clock.elapsedMilliseconds;
    if (pool == null || now < (_cool[name] ?? 0)) return;
    _cool[name] = now + minimumGap;
    unawaited(
      pool.start(volume: volume).then<void>((_) {}, onError: (Object _) {}),
    );
  }

  Future<void> dispose() async {
    _closed = true;
    await Future.wait([
      _room.dispose(),
      _motor.dispose(),
      _turret.dispose(),
      for (final pool in _pools.values) pool.dispose(),
    ]);
    _pools.clear();
  }
}

// Coalesce mixer changes while a platform call is in flight. A pause retains
// the loop cursor, including when the app loses focus or the player mutes it.
class _LoopTrack {
  _LoopTrack(this.asset, {this.variableRate = false});

  final String asset;
  final bool variableRate;
  AudioPlayer? _player;
  Future<void>? _pending;
  bool _ready = false;
  bool _started = false;
  bool _playing = false;
  bool _closed = false;
  int _revision = 0;
  double _gain = 0;
  double _rate = 1;
  double _sentGain = 0;
  double _sentRate = 1;

  void mix(double gain, {double rate = 1}) {
    if (_closed) return;
    final level = gain < .006 ? 0.0 : (gain * 200).round() / 200;
    final speed = (rate * 24).round() / 24;
    if (level != _gain || (variableRate && speed != _rate)) {
      _gain = level;
      _rate = speed;
      _revision++;
    }
    if (_pending == null &&
        (_playing != (_gain > 0) ||
            (_gain > 0 &&
                (_gain != _sentGain ||
                    (variableRate && _rate != _sentRate))))) {
      _pending = _apply().whenComplete(() => _pending = null);
    }
  }

  Future<void> _apply() async {
    try {
      int revision;
      do {
        revision = _revision;
        final gain = _gain;
        final rate = _rate;
        if (gain == 0) {
          if (_playing) {
            await _player!.pause();
            _playing = false;
          }
          continue;
        }
        final player = _player ??= AudioPlayer();
        if (!_ready) {
          await player.setReleaseMode(ReleaseMode.loop);
          _ready = true;
          if (_closed || revision != _revision) continue;
        }
        if (!_started) {
          await player.play(AssetSource('audio/$asset.wav'), volume: gain);
          _started = true;
          _playing = true;
          _sentGain = gain;
        } else {
          if (gain != _sentGain) {
            await player.setVolume(gain);
            _sentGain = gain;
          }
          if (!_playing && _gain > 0 && !_closed) {
            await player.resume();
            _playing = true;
          }
        }
        if (variableRate && _playing && rate != _sentRate) {
          await player.setPlaybackRate(rate);
          _sentRate = rate;
        }
      } while (!_closed && revision != _revision);
    } catch (error) {
      // A restricted output can be retried on the next scene change or input.
      debugPrint('Loop unavailable: $asset');
    }
  }

  Future<void> dispose() async {
    _closed = true;
    await _pending;
    await _player?.dispose();
  }
}
