import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../gameplay/simulation/operation.dart';
import 'rail_playback.dart';
import 'spatial_audio.dart';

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
  DispatchAudio({bool? waitForGesture, RailPlayback? playback})
    : _unlocked = !(waitForGesture ?? kIsWeb),
      _playback = playback ?? SoLoudRailPlayback();

  final RailPlayback _playback;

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
  final _titleMusic = _LoopTrack('title_theme');
  final _idle = _LoopTrack('locomotive_idle');
  final _idleFar = _LoopTrack('locomotive_idle_far');
  final _motor = _LoopTrack('traction', variableRate: true);
  final _motorFar = _LoopTrack('traction_far', variableRate: true);
  final _turret = _LoopTrack('turret_swivel', variableRate: true);
  final _lightDrive = _LoopTrack('pursuer_drive', variableRate: true);
  final _heavyDrive = _LoopTrack('bastion_drive', variableRate: true);
  final _playing = <int, _WorldVoice>{};
  int _nextVoice = 0;
  int _lastMotion = -1000;
  static const _voiceLimit = 16;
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
    for (final (asset, _, _) in [..._consoleMix.values, ..._fieldMix.values])
      ..._takes(asset),
    for (final cue in _worldSounds)
      for (final name in _takes(_fieldMix[cue]!.$1)) '${name}_far',
  }.toList(growable: false);

  Iterable<_LoopTrack> get _tracks => [
    _titleMusic,
    _idle,
    _idleFar,
    _motor,
    _motorFar,
    _turret,
    _lightDrive,
    _heavyDrive,
  ];

  Future<void> prepare() => _playback.prepare(_sounds, {
    for (final track in _tracks)
      if (track.variableRate) track.asset,
  });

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
    _mix(retryOutput: true);
  }

  void menu({bool title = false}) {
    _delayedCompletion?.cancel();
    _lastRailStop = null;
    _active = false;
    _titleOpen = title;
    _trainPowered = false;
    _paused = false;
    _listener = null;
    _playback.stopVoices(_playing.keys);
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

  void _mix({bool retryOutput = false}) {
    if (_closed) return;
    final sound = _audible;
    _playback.setOutputEnabled(sound, retry: retryOutput);
    final playCombat = sound && _active;
    final foregroundCue = _clock.elapsedMilliseconds < _priorityUntil;
    _titleMusic.mix(_playback, sound && _titleOpen ? .57 : 0);
    final train = _trainPosition;
    final idleGain = sound && _trainPowered && train != null
        ? train.gain * (1 - .64 * _traction) * (foregroundCue ? .30 : .53)
        : 0.0;
    final railGain = playCombat && train != null
        ? train.gain * math.sqrt(_traction) * (foregroundCue ? .18 : .35)
        : 0.0;
    final perspective = train?.distance ?? 1;
    _idle.mix(_playback, idleGain * (1 - perspective), pan: train?.pan ?? 0);
    _idleFar.mix(_playback, idleGain * perspective, pan: train?.pan ?? 0);
    final railRate = .53 + _traction * .47;
    _motor.mix(
      _playback,
      railGain * (1 - perspective),
      rate: railRate,
      pan: train?.pan ?? 0,
    );
    _motorFar.mix(
      _playback,
      railGain * perspective,
      rate: railRate,
      pan: train?.pan ?? 0,
    );
    final space = playCombat ? (foregroundCue ? .58 : 1.0) : 0.0;
    _turret.mix(
      _playback,
      _swivel.gain * .25 * space,
      rate: .80 + _swivel.speed * .22,
      pan: _swivel.pan,
    );
    _lightDrive.mix(
      _playback,
      _light.gain * .33 * space,
      rate: .62 + _light.speed * .31,
      pan: _light.pan,
    );
    _heavyDrive.mix(
      _playback,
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
    if (!_playback.play(id, name, level.gain, level.pan, console: isConsole)) {
      return;
    }
    if (voice != null) {
      voice.last = level;
      _playing[id] = voice;
    }
  }

  void _updateEffects() {
    if (!_audible) return;
    final now = _clock.elapsedMilliseconds;
    if (now - _lastMotion < 27) return;
    _lastMotion = now;
    _playing.removeWhere((_, voice) => voice.ends <= now);
    for (final entry in _playing.entries) {
      final voice = entry.value;
      final next = _fieldLevel(voice);
      if ((next.gain - voice.last.gain).abs() < .012 &&
          (next.pan - voice.last.pan).abs() < .04) {
        continue;
      }
      voice.last = next;
      _playback.spatial(entry.key, next.gain, next.pan);
    }
  }

  void _silenceEffects() {
    _playing.clear();
    _delayedCompletion?.cancel();
    _playback.stopEffects();
  }

  Future<void> dispose() async {
    _closed = true;
    _restoreBed?.cancel();
    _delayedCompletion?.cancel();
    _playing.clear();
    await _playback.dispose();
  }
}

class _WorldVoice {
  _WorldVoice(this.source, this.gain, this.floor, this.ends);
  final Offset source;
  final double gain, floor;
  final int ends;
  late ({double gain, double pan}) last;
}

class _LoopTrack {
  _LoopTrack(this.asset, {this.variableRate = false});

  final String asset;
  final bool variableRate;
  double _gain = 0;
  double _rate = 1;
  double _pan = 0;

  void mix(
    RailPlayback playback,
    double gain, {
    double rate = 1,
    double pan = 0,
  }) {
    final level = gain < .006 ? 0.0 : (gain * 200).round() / 200;
    final speed = variableRate ? (rate * 24).round() / 24 : 1.0;
    final balance = (pan * 24).round() / 24;
    final wasAudible = _gain > 0;
    final changed = level != _gain || balance != _pan || speed != _rate;
    _gain = level;
    _rate = speed;
    _pan = balance;
    if (changed && (wasAudible || level > 0)) {
      playback.loop(asset, level, balance, speed);
    }
  }
}
