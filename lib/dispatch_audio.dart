import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'operation.dart';
import 'spatial_audio.dart';

final _nativeAudio = !kIsWeb && (Platform.isIOS || Platform.isMacOS);
const _mixer = MethodChannel('dev.ironfreight/rail_audio');
const _audioDirectory = 'rail_audio';

enum ConsoleSound { open, close, select, plot, hold, resume }

typedef _CueMix = (String asset, double gain, int gapMs);

const _consoleMix = <ConsoleSound, _CueMix>{
  ConsoleSound.open: ('console_open', .32, 120),
  ConsoleSound.close: ('console_close', .28, 110),
  ConsoleSound.select: ('console_select', .34, 50),
  ConsoleSound.plot: ('plot_course', .32, 150),
  ConsoleSound.hold: ('console_hold', .30, 130),
  ConsoleSound.resume: ('console_resume', .30, 140),
};

const _fieldMix = <Cue, _CueMix>{
  Cue.repeater: ('repeater', .36, 105),
  Cue.trainRepeater: ('repeater', .25, 110),
  Cue.lance: ('lance', .65, 150),
  Cue.mortar: ('mortar', .55, 165),
  Cue.mortarImpact: ('mortar_impact', .64, 190),
  Cue.arc: ('arc', .52, 120),
  Cue.flechette: ('flechette', .48, 120),
  Cue.tether: ('tether', .53, 130),
  Cue.tetherLatch: ('tether_latch', .43, 150),
  Cue.rocket: ('rocket', .62, 180),
  Cue.rocketImpact: ('rocket_impact', .69, 210),
  Cue.screenHit: ('screen_hit', .32, 170),
  Cue.repairLink: ('repair_link', .37, 220),
  Cue.ramSurge: ('ram_surge', .47, 250),
  Cue.hit: ('strike', .38, 140),
  Cue.disable: ('drive_out', .49, 180),
  Cue.kill: ('kill', .38, 150),
  Cue.breach: ('breach', .65, 185),
  Cue.trainHit: ('train_hit', .72, 160),
  Cue.trainCritical: ('train_critical', .63, 1150),
  Cue.gunHit: ('gun_hit', .63, 180),
  Cue.intercept: ('pursuit', .48, 340),
  Cue.wave: ('raid_scan', .47, 400),
  Cue.build: ('mount', .64, 105),
  Cue.mountReady: ('mount_ready', .52, 140),
  Cue.upgrade: ('refit', .60, 100),
  Cue.recover: ('reclaim', .57, 120),
  Cue.supplies: ('supply', .49, 190),
  Cue.rejected: ('console_reject', .38, 170),
  Cue.switchPower: ('bus_guns', .54, 140),
  Cue.drivePower: ('bus_drive', .50, 140),
  Cue.routeSwitch: ('rail_switch', .53, 180),
  Cue.relayOnline: ('relay_energize', .59, 500),
  Cue.dispatch: ('dispatch', .67, 500),
  Cue.dock: ('terminal_online', .76, 700),
  Cue.delivery: ('relay_delivered', .78, 800),
  Cue.defeat: ('terminal_down', .70, 700),
  Cue.railBrake: ('rail_brake', .51, 480),
  Cue.railStop: ('rail_stop', .72, 700),
  Cue.railWarning: ('rail_warning', .53, 430),
  Cue.railFire: ('rail_fire', .55, 175),
  Cue.phalanx: ('repeater', .55, 160),
  Cue.rearStrafe: ('repeater', .36, 65),
  Cue.railCrash: ('rail_crash', .64, 190),
  Cue.jam: ('jam', .42, 280),
  Cue.flood: ('flood', .58, 500),
};

const _variations = {'repeater', 'strike', 'arc'};
const _worldSounds = {
  Cue.repeater,
  Cue.trainRepeater,
  Cue.phalanx,
  Cue.rearStrafe,
  Cue.lance,
  Cue.mortar,
  Cue.mortarImpact,
  Cue.arc,
  Cue.flechette,
  Cue.tether,
  Cue.tetherLatch,
  Cue.rocket,
  Cue.rocketImpact,
  Cue.screenHit,
  Cue.repairLink,
  Cue.ramSurge,
  Cue.hit,
  Cue.disable,
  Cue.kill,
  Cue.breach,
  Cue.gunHit,
  Cue.build,
  Cue.mountReady,
  Cue.upgrade,
  Cue.recover,
  Cue.jam,
  Cue.flood,
  Cue.routeSwitch,
  Cue.relayOnline,
  Cue.dispatch,
  Cue.railBrake,
  Cue.railStop,
  Cue.railFire,
  Cue.railCrash,
  Cue.switchPower,
  Cue.drivePower,
};
const _fieldAlerts = {Cue.wave, Cue.intercept, Cue.railWarning, Cue.trainHit};
const _physicalPriority = {Cue.breach, Cue.railStop, Cue.railCrash};
const _effectTailMs = {
  'repeater': 220,
  'arc': 340,
  'strike': 250,
  'mortar': 420,
  'kill': 390,
  'gun_hit': 310,
  'rail_stop': 1110,
  'rail_brake': 850,
  'flood': 1490,
  'dispatch': 860,
  'mount': 630,
  'refit': 600,
  'mortar_impact': 630,
  'rocket': 650,
  'rocket_impact': 690,
  'rail_crash': 740,
  'rail_fire': 450,
  'breach': 590,
};
const _completionSounds = {Cue.dock, Cue.delivery};
const _prioritySounds = {
  Cue.railStop,
  Cue.dock,
  Cue.delivery,
  Cue.defeat,
  Cue.trainHit,
  Cue.trainCritical,
};
const _spendSounds = {Cue.build, Cue.upgrade, Cue.recover, Cue.rejected};

class DispatchAudio {
  DispatchAudio({bool? waitForGesture})
    : _unlocked = !(waitForGesture ?? kIsWeb);

  bool _muted = false;
  bool _foreground = true;
  bool _unlocked;
  bool _closed = false;
  bool _active = false;
  bool _titleOpen = false;
  bool _trainPowered = false;
  ChartListener? _listener;
  bool _paused = false;
  double _traction = 0;
  SoundPosition? _trainPosition;
  var _swivel = MotionMix().level;
  var _light = MotionMix().level;
  var _heavy = MotionMix().level;
  Future<void>? _load;
  final _titleMusic = _LoopTrack('title_theme');
  final _idle = _LoopTrack('locomotive_idle');
  final _idleFar = _LoopTrack('locomotive_idle_far');
  final _motor = _LoopTrack('traction', variableRate: true);
  final _motorFar = _LoopTrack('traction_far', variableRate: true);
  final _turret = _LoopTrack('turret_swivel', variableRate: true);
  final _lightDrive = _LoopTrack('pursuer_drive', variableRate: true);
  final _heavyDrive = _LoopTrack('bastion_drive', variableRate: true);
  final _portable = <_PortableVoice>[];
  final _portableConsole = <_PortableVoice>[];
  final _playing = <int, _WorldVoice>{};
  int _nextVoice = 0;
  int _lastMotion = -1000;
  bool _motionPending = false;
  static const _voiceLimit = 16;
  static const _consoleVoiceLimit = 4;
  final _cool = <String, int>{};
  final _clock = Stopwatch()..start();

  final _rotation = <String, int>{};
  int _priorityUntil = 0;
  Timer? _restoreBed;
  Timer? _delayedCompletion;
  int? _lastRailStop;

  static Iterable<String> _takes(String asset) =>
      _variations.contains(asset) ? ['${asset}_1', '${asset}_2'] : [asset];

  static final _sounds = {
    for (final (asset, _, _) in [..._fieldMix.values, ..._consoleMix.values])
      ..._takes(asset),
    for (final cue in _worldSounds)
      for (final name in _takes(_fieldMix[cue]!.$1)) '${name}_far',
  }.toList(growable: false);

  Future<void> prepare() => _load ??= _nativeAudio
      ? _mixer.invokeMethod<void>('prepare', _sounds).onError((_, _) {})
      : AudioCache.instance
            .loadAll([for (final name in _sounds) '$_audioDirectory/$name.wav'])
            .then<void>((_) {}, onError: (Object _) {});

  bool get muted => _muted;
  set muted(bool value) {
    _muted = value;
    if (value) _silenceEffects();
    _mix();
  }

  void toggleMute({double pan = 0}) {
    muted = !muted;
    if (!muted) console(ConsoleSound.resume, pan: pan);
  }

  void foreground(bool visible) {
    _foreground = visible;
    if (!visible) _silenceEffects();
    _mix();
  }

  void userGesture() {
    _unlocked = true;
    _mix();
  }

  void menu({bool title = false}) {
    _delayedCompletion?.cancel();
    _lastRailStop = null;
    _active = false;
    _titleOpen = title;
    _trainPowered = false;
    _paused = false;
    _listener = null;
    if (_nativeAudio && _playing.isNotEmpty) {
      unawaited(
        _mixer
            .invokeMethod<void>('stopVoices', _playing.keys.toList())
            .onError((_, _) {}),
      );
    } else {
      for (final (id, voice) in _playing.entries.map(
        (entry) => (entry.key, entry.value),
      )) {
        if (voice.portable?.id == id) voice.portable?.stop();
      }
    }
    _playing.clear();
    _mix();
  }

  void operation(
    Operation run, {
    required bool active,
    required bool paused,
    ChartListener? listener,
  }) {
    _active = active;
    _titleOpen = false;
    _trainPowered = listener != null && !paused && !run.terminal && !run.docked;
    _paused = paused;
    _listener = listener;
    if (listener != null) {
      _trainPosition = listener.hear(run.train.$1);
      _traction = (run.speed / run.driveLimit).clamp(0.0, 1.0);
      final turrets = MotionMix();
      final light = MotionMix();
      final heavy = MotionMix();
      if (active) {
        for (final tower in run.towers.values) {
          if (tower.assembling || tower.recovering) continue;
          final rate = tower.swivelSpeed.abs() / tower.maxSwivelSpeed;
          if (rate > .055) turrets.add(listener.hear(tower.at), rate);
        }
        for (final unit in run.contacts) {
          if (!unit.alive || unit.motionSpeed < .5) continue;
          final drive =
              unit.onRails ||
                  unit.type.heavyArmor ||
                  unit.type == Contact.demolition ||
                  unit.type == Contact.ram
              ? heavy
              : light;
          drive.add(listener.hear(unit.at), unit.motionSpeed / unit.type.speed);
        }
      }
      _swivel = turrets.level;
      _light = light.level;
      _heavy = heavy.level;
    }
    _mix();
    _updateEffects();
  }

  bool get _audible => !_closed && !_muted && _foreground && _unlocked;

  void _mix() {
    if (_closed) return;
    final sound = _audible;
    final playCombat = sound && _active;
    final foregroundCue = _clock.elapsedMilliseconds < _priorityUntil;
    _titleMusic.mix(sound && _titleOpen ? .57 : 0);
    final train = _trainPosition;
    final idleGain = sound && _trainPowered && train != null
        ? train.gain * (1 - .64 * _traction) * (foregroundCue ? .30 : .53)
        : 0.0;
    final railGain = playCombat && train != null
        ? train.gain * math.sqrt(_traction) * (foregroundCue ? .18 : .35)
        : 0.0;
    final perspective = train?.distance ?? 1;
    _idle.mix(idleGain * (1 - perspective), pan: train?.pan ?? 0);
    _idleFar.mix(idleGain * perspective, pan: train?.pan ?? 0);
    final railRate = .53 + _traction * .47;
    _motor.mix(
      railGain * (1 - perspective),
      rate: railRate,
      pan: train?.pan ?? 0,
    );
    _motorFar.mix(railGain * perspective, rate: railRate, pan: train?.pan ?? 0);
    final space = playCombat ? (foregroundCue ? .58 : 1.0) : 0.0;
    _turret.mix(
      _swivel.gain * .25 * space,
      rate: .80 + _swivel.speed * .22,
      pan: _swivel.pan,
    );
    _lightDrive.mix(
      _light.gain * .33 * space,
      rate: .62 + _light.speed * .31,
      pan: _light.pan,
    );
    _heavyDrive.mix(
      _heavy.gain * .36 * space,
      rate: .60 + _heavy.speed * .29,
      pan: _heavy.pan,
    );
  }

  void console(ConsoleSound sound, {double pan = 0}) =>
      _play(_consoleMix[sound]!, pan: pan.clamp(-.40, .40), isConsole: true);

  void play(Cue cue, {Offset? source, bool heavy = false}) {
    final mix = _fieldMix[cue];
    if (!_audible || mix == null) return;
    final now = _clock.elapsedMilliseconds;
    if (cue == Cue.railStop) _lastRailStop = now;
    if (_lastRailStop case final stopped?
        when _completionSounds.contains(cue)) {
      final remaining = 750 - (now - stopped);
      _lastRailStop = null;
      if (remaining > 0) {
        _delayedCompletion?.cancel();
        _delayedCompletion = Timer(
          Duration(milliseconds: remaining),
          () => play(cue, source: source, heavy: heavy),
        );
        return;
      }
    }
    final impactWeight = heavy && (cue == Cue.kill || cue == Cue.gunHit)
        ? 1.18
        : 1.0;
    if (_prioritySounds.contains(cue)) {
      final duration = cue == Cue.delivery
          ? 1550
          : cue == Cue.trainHit
          ? 450
          : 1000;
      _priorityUntil = math.max(_priorityUntil, now + duration);
      _restoreBed?.cancel();
      _restoreBed = Timer(
        Duration(milliseconds: _priorityUntil - now + 20),
        _mix,
      );
      _mix();
    }
    final positioned = _worldSounds.contains(cue) && source != null;
    final position = source == null ? null : _listener?.hear(source);
    final floor = _physicalPriority.contains(cue)
        ? .19
        : _spendSounds.contains(cue)
        ? .18
        : 0.0;
    _play(
      mix,
      strength: impactWeight,
      source: positioned ? source : null,
      floor: floor,
      far: positioned && (position?.distance ?? 0) > .64,
      pan: !positioned && _fieldAlerts.contains(cue)
          ? (position?.pan ?? 0) * .32
          : 0,
      isConsole: cue == Cue.trainHit || cue == Cue.trainCritical,
    );
  }

  ({double gain, double pan}) _fieldLevel(_WorldVoice voice) {
    final point = _listener?.hear(voice.source);
    final importance = voice.floor;
    final space = _clock.elapsedMilliseconds < _priorityUntil && importance == 0
        ? .66
        : 1.0;
    final strength = math.max(importance, (point?.gain ?? .16) * space);
    return (
      gain: _paused ? 0 : (voice.gain * strength).clamp(0.0, 1.0),
      pan: point?.pan ?? 0,
    );
  }

  void _play(
    _CueMix sound, {
    double strength = 1,
    Offset? source,
    double floor = 0,
    bool far = false,
    double pan = 0,
    bool isConsole = false,
  }) {
    if (!_audible) return;
    final (family, gain, gap) = sound;
    final now = _clock.elapsedMilliseconds;
    if (now < (_cool[family] ?? 0)) return;
    _playing.removeWhere((_, voice) => voice.ends <= now);
    final id = _nextVoice++;
    final voice = source == null
        ? null
        : _WorldVoice(
            source,
            gain * strength,
            floor,
            now + (_effectTailMs[family] ?? 570),
          );
    final level = voice == null
        ? (gain: gain * strength, pan: pan)
        : _fieldLevel(voice);
    if (level.gain < .008 ||
        (voice != null && floor == 0 && _playing.length >= _voiceLimit)) {
      return;
    }
    final hasVariants = _variations.contains(family);
    final take = (_rotation[family] ?? 0) + 1;
    final sample = hasVariants ? '${family}_${(take - 1) % 2 + 1}' : family;
    final name = far ? '${sample}_far' : sample;
    _cool[family] = now + gap;
    if (hasVariants) _rotation[family] = take;
    if (voice != null) {
      voice.last = level;
      _playing[id] = voice;
    }
    if (_nativeAudio) {
      unawaited(
        _mixer
            .invokeMethod<void>('play', {
              'id': id,
              'name': name,
              'gain': level.gain,
              'pan': level.pan,
              if (isConsole) 'console': true,
            })
            .onError((_, _) {}),
      );
      return;
    }
    final pool = isConsole ? _portableConsole : _portable;
    final limit = isConsole
        ? _consoleVoiceLimit + (family == 'train_critical' ? 1 : 0)
        : _voiceLimit;
    var player = pool.where((voice) => !voice.busy).firstOrNull;
    if (player == null && pool.length < limit) {
      player = _PortableVoice();
      pool.add(player);
    }
    if (player == null) {
      _playing.remove(id);
      return;
    }
    voice?.portable = player;
    player.play(id, name, level.gain, level.pan);
  }

  void _updateEffects() {
    if (!_audible || _motionPending) return;
    final now = _clock.elapsedMilliseconds;
    if (now - _lastMotion < 27) return;
    _lastMotion = now;
    _playing.removeWhere(
      (id, voice) =>
          voice.ends <= now || (!_nativeAudio && voice.portable?.id != id),
    );
    final changed = <Map<String, Object>>[];
    for (final (id, voice) in _playing.entries.map(
      (entry) => (entry.key, entry.value),
    )) {
      final next = _fieldLevel(voice);
      if ((next.gain - voice.last.gain).abs() < .012 &&
          (next.pan - voice.last.pan).abs() < .04) {
        continue;
      }
      voice.last = next;
      if (_nativeAudio) {
        changed.add({'id': id, 'gain': next.gain, 'pan': next.pan});
      } else {
        voice.portable?.mix(id, next.gain, next.pan);
      }
    }
    if (changed.isEmpty) return;
    _motionPending = true;
    unawaited(
      _mixer
          .invokeMethod<void>('spatial', changed)
          .onError((_, _) {})
          .whenComplete(() => _motionPending = false),
    );
  }

  void _silenceEffects() {
    _playing.clear();
    _delayedCompletion?.cancel();
    if (_nativeAudio) {
      unawaited(_mixer.invokeMethod<void>('stopEffects').onError((_, _) {}));
    } else {
      for (final voice in [..._portable, ..._portableConsole]) {
        voice.stop();
      }
    }
  }

  Future<void> dispose() async {
    _closed = true;
    _restoreBed?.cancel();
    _delayedCompletion?.cancel();
    await Future.wait([
      _titleMusic.dispose(),
      _idle.dispose(),
      _idleFar.dispose(),
      _motor.dispose(),
      _motorFar.dispose(),
      _turret.dispose(),
      _lightDrive.dispose(),
      _heavyDrive.dispose(),
      for (final voice in _portable) voice.dispose(),
      for (final voice in _portableConsole) voice.dispose(),
    ]);
    if (_nativeAudio) {
      await _mixer.invokeMethod<void>('dispose').onError((_, _) {});
    }
    _portable.clear();
    _portableConsole.clear();
    _playing.clear();
  }
}

class _WorldVoice {
  _WorldVoice(this.source, this.gain, this.floor, this.ends);
  final Offset source;
  final double gain, floor;
  final int ends;
  late ({double gain, double pan}) last;
  _PortableVoice? portable;
}

class _PortableVoice {
  _PortableVoice() {
    _complete = _player.onPlayerComplete.listen((_) {
      if (_playing) {
        _playing = false;
        id = null;
      }
    });
  }

  final _player = AudioPlayer();
  late final StreamSubscription<void> _complete;
  int? id;
  bool _playing = false;
  Future<void>? _work;
  Future<void>? _stopping;
  double _gain = 0;
  double _pan = 0;
  bool get busy => id != null || _work != null || _stopping != null;

  void play(int voiceId, String asset, double gain, double pan) {
    id = voiceId;
    _gain = gain;
    _pan = pan;
    _work = _start(voiceId, asset).whenComplete(() => _work = null);
  }

  Future<void> _start(int voiceId, String asset) async {
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setSource(AssetSource('$_audioDirectory/$asset.wav'));
      if (id != voiceId) return;
      final gain = _gain;
      final pan = _pan;
      await _player.setVolume(gain);
      await _player.setBalance(pan);
      if (id != voiceId) return;
      _playing = true;
      await _player.resume();
      await _adjust(voiceId);
    } catch (_) {
      _playing = false;
      id = null;
    }
  }

  void mix(int voiceId, double gain, double pan) {
    if (id != voiceId) return;
    _gain = gain;
    _pan = pan;
    if (!_playing || _work != null) return;
    _work = _adjust(voiceId).whenComplete(() => _work = null);
  }

  Future<void> _adjust(int voiceId) async {
    try {
      while (id == voiceId) {
        final gain = _gain;
        final pan = _pan;
        await _player.setVolume(gain);
        await _player.setBalance(pan);
        if (gain == _gain && pan == _pan) break;
      }
    } catch (_) {}
  }

  void stop() {
    if (id == null) return;
    id = null;
    _playing = false;
    _stopping = _stop(_work).whenComplete(() => _stopping = null);
  }

  Future<void> _stop(Future<void>? pending) async {
    await pending;
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    stop();
    await _stopping;
    await _work;
    await _complete.cancel();
    await _player.dispose();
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
  double _pan = 0;
  double _sentPan = 0;

  void mix(double gain, {double rate = 1, double pan = 0}) {
    if (_closed) return;
    final level = gain < .006 ? 0.0 : (gain * 200).round() / 200;
    final speed = (rate * 24).round() / 24;
    final balance = (pan * 24).round() / 24;
    if (level != _gain || balance != _pan || (variableRate && speed != _rate)) {
      _gain = level;
      _pan = balance;
      _rate = speed;
      _revision++;
    }
    if (_pending == null &&
        (_playing != (_gain > 0) ||
            (_gain > 0 &&
                (_gain != _sentGain ||
                    _pan != _sentPan ||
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
        final pan = _pan;
        if (_nativeAudio) {
          await _mixer.invokeMethod<void>('loop', {
            'name': asset,
            'gain': gain,
            'rate': rate,
            'pan': pan,
          });
          _playing = gain > 0;
          _sentGain = gain;
          _sentRate = rate;
          _sentPan = pan;
          continue;
        }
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
          await player.play(
            AssetSource('$_audioDirectory/$asset.wav'),
            volume: gain,
            balance: pan,
          );
          _sentPan = pan;
          _started = true;
          _playing = true;
          _sentGain = gain;
        } else {
          if (gain != _sentGain) {
            await player.setVolume(gain);
            _sentGain = gain;
          }
          if (pan != _sentPan) {
            await player.setBalance(pan);
            _sentPan = pan;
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
