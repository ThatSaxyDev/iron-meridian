import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'campaign_finale.dart';
import 'campaign_front.dart';
import 'campaign_progress.dart';
import 'console_map.dart';
import 'contact_projection.dart';
import 'dispatch_audio.dart';
import 'display_scale.dart';
import 'field_tutorial.dart';
import 'menu_train.dart';
import 'tutorial_briefing.dart';
import 'tutorial_prompt.dart';
import 'operation.dart';
import 'rail_ui.dart';
import 'spatial_audio.dart';
import 'startup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) await BrowserContextMenu.disableContextMenu();
  if (_nativeMobile) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  final prefs = SharedPreferencesAsync();
  CampaignProgress? saved;
  try {
    saved = CampaignProgress.decode(await prefs.getString(_campaignKey));
  } catch (error) {
    debugPrint('Campaign checkpoint unavailable: $error');
  }
  var tutorialSeen = false;
  try {
    tutorialSeen = await prefs.getBool(_tutorialKey) ?? false;
  } catch (error) {
    debugPrint('Tutorial preference unavailable: $error');
  }
  runApp(
    IronFreight(
      initialProgress: saved,
      prefs: prefs,
      initialTutorialSeen: tutorialSeen,
    ),
  );
}

bool get _nativeMobile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

// Keep existing checkpoints readable after the title change.
const _campaignKey = 'iron_meridian.campaign.v1';
const _tutorialKey = 'iron_meridian.tutorial_seen.v1';

enum _Training { menu, briefing, guided, practice }

class IronFreight extends StatelessWidget {
  const IronFreight({
    super.key,
    required this.initialProgress,
    required this.prefs,
    this.initialTutorialSeen = false,
    this.audio,
  });
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;
  final bool initialTutorialSeen;
  final DispatchAudio? audio;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Iron Freight',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, fontFamily: consoleUiFont)
          .copyWith(
            scaffoldBackgroundColor: consoleBackground,
            iconButtonTheme: IconButtonThemeData(
              style: ButtonStyle(overlayColor: consoleControlOverlay),
            ),
            tooltipTheme: const TooltipThemeData(
              decoration: BoxDecoration(color: consoleBackground),
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              textStyle: TextStyle(
                color: consoleText,
                fontFamily: consoleUiFont,
                fontSize: 13,
              ),
            ),
            colorScheme: const ColorScheme.dark(
              primary: consoleAccent,
              onPrimary: consoleDarkInk,
              surface: consoleSurface,
              onSurface: consoleText,
            ),
          ),
      home: Startup(
        home: _Journey(initialProgress, prefs, initialTutorialSeen, audio),
      ),
    );
  }
}

class _Journey extends StatefulWidget {
  const _Journey(
    this.initialProgress,
    this.prefs,
    this.initialTutorialSeen,
    this.audio,
  );
  final DispatchAudio? audio;
  final bool initialTutorialSeen;
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;

  @override
  State<_Journey> createState() => _JourneyState();
}

class _JourneyState extends State<_Journey> with WidgetsBindingObserver {
  late final audio = widget.audio ?? DispatchAudio();
  late final Future<PackageInfo?> _release = _readRelease();

  Future<PackageInfo?> _readRelease() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (error) {
      debugPrint('Release information unavailable: $error');
      return null;
    }
  }

  late CampaignProgress? saved = widget.initialProgress;
  CampaignProgress? current;
  bool atlasOpen = false;
  Mission? replay;
  _Training? training;
  bool _campaignBriefing = false;
  late bool tutorialSeen = widget.initialTutorialSeen || saved != null;
  bool playing = false;
  String? saveWarning;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    audio.foreground(
      lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
    audio.menu(title: true);
    unawaited(audio.prepare());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    audio.foreground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(audio.dispose());
    super.dispose();
  }

  void _save(CampaignProgress checkpoint) {
    saved = checkpoint;
    unawaited(
      widget.prefs
          .setString(_campaignKey, checkpoint.encode())
          .then<void>(
            (_) {
              if (mounted && saveWarning != null) {
                setState(() => saveWarning = null);
              }
            },
            onError: (Object error, StackTrace stack) {
              if (mounted) {
                setState(
                  () => saveWarning = 'Checkpoint storage is unavailable.',
                );
              }
            },
          ),
    );
  }

  void _menu() => setState(() {
    audio.console(ConsoleSound.close);
    training = null;
    playing = false;
    atlasOpen = false;
    replay = null;
    current = null;
    audio.menu(title: true);
  });

  void _dismissTutorial() {
    if (tutorialSeen) return;
    tutorialSeen = true;
    unawaited(
      widget.prefs
          .setBool(_tutorialKey, true)
          .catchError(
            (Object error) =>
                debugPrint('Tutorial preference unavailable: $error'),
          ),
    );
  }

  void _openTraining(_Training choice) => setState(() {
    audio.console(ConsoleSound.plot, pan: -.18);
    training = choice;
  });

  void _startCampaign() {
    if (tutorialSeen) {
      _openAtlas();
    } else {
      _briefTutorial(campaign: true);
    }
  }

  void _briefTutorial({required bool campaign}) {
    _campaignBriefing = campaign;
    _openTraining(_Training.briefing);
  }

  void _openAtlas() => setState(() {
    _dismissTutorial();
    training = null;
    audio.console(ConsoleSound.open, pan: -.22);
    current = null;
    replay = null;
    playing = false;
    atlasOpen = true;
    audio.menu(title: true);
  });

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => audio.userGesture(),
    child: Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent) {
          audio.userGesture();
          if (training == null &&
              !playing &&
              event.logicalKey == LogicalKeyboardKey.keyM) {
            _toggleMute();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: _screen(),
    ),
  );

  void _toggleMute() => setState(() => audio.toggleMute(pan: .32));

  Widget _screen() {
    if (training == _Training.briefing) {
      return TutorialBriefing(
        onProceed: () => _openTraining(_Training.guided),
        onSkip: _campaignBriefing
            ? _openAtlas
            : () => _openTraining(_Training.menu),
      );
    }
    if (training == _Training.menu) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const MenuTrain(),
            ConsoleOverlay(
              label: 'SALTLAND',
              title: 'Training',
              body: const Text(
                'Learn dispatch and power orders in a guided raid, or run the full Saltland evacuation.',
                style: TextStyle(color: consoleMuted, fontSize: 16),
              ),
              actions: [
                CommandButton(
                  'Field tutorial',
                  primary: true,
                  onPressed: () => _briefTutorial(campaign: false),
                ),
                CommandButton(
                  'Free practice',
                  onPressed: () => _openTraining(_Training.practice),
                ),
                CommandButton('Back', quiet: true, onPressed: _menu),
              ],
            ),
          ],
        ),
      );
    }
    if (training != null || playing) {
      final guided = training == _Training.guided;
      final practiceMode = training == _Training.practice;
      final active = current;
      final practice = replay;
      final replayLeg = practice == null
          ? null
          : saved!.completed.indexOf(practice.id);
      return DispatchScreen(
        key: ValueKey(training?.name ?? practice?.id ?? active!.mission.id),
        audio: audio,
        createRun: guided
            ? FieldTutorial.new
            : practiceMode
            ? Operation.new
            : practice == null
            ? active!.open
            : () => saved!.replay(practice),
        leg: training != null ? null : replayLeg ?? active!.leg,
        onMenu: practice != null ? _openAtlas : _menu,
        saveWarning: saveWarning,
        onSkipTutorial: guided ? _openAtlas : null,
        onCleared: guided
            ? (_) => setState(_dismissTutorial)
            : active == null || practice != null
            ? null
            : (result) {
                setState(() => _save(active.finish(result)));
              },
        onContinue: guided || (active != null && practice == null)
            ? _openAtlas
            : null,
      );
    }
    if (atlasOpen) {
      return CampaignAtlas(
        progress: saved ?? initialCampaign,
        audio: audio,
        onBack: _menu,
        onDeploy: (mission) => setState(() {
          audio.console(ConsoleSound.plot, pan: .26);
          current = (saved ?? initialCampaign).choose(mission);
          _save(current!);
          playing = true;
        }),
        onReplay: (mission) => setState(() {
          audio.console(ConsoleSound.plot, pan: .26);
          replay = mission;
          playing = true;
        }),
        onRepair: () => setState(() {
          audio.play(Cue.upgrade);
          _save((saved ?? initialCampaign).repair());
        }),
        onRestart: () => setState(() => _save(initialCampaign)),
      );
    }
    return CampaignFront(
      release: _release,
      onPlan: _startCampaign,
      onTraining: () => _openTraining(_Training.menu),
      muted: audio.muted,
      onToggleMute: _toggleMute,
    );
  }
}

class DispatchScreen extends StatefulWidget {
  const DispatchScreen({
    super.key,
    required this.createRun,
    required this.onMenu,
    this.leg,
    this.onCleared,
    this.onContinue,
    this.onSkipTutorial,
    this.saveWarning,
    this.audio,
  });

  final Operation Function() createRun;
  final DispatchAudio? audio;
  final VoidCallback onMenu;
  final int? leg;
  final ValueChanged<Operation>? onCleared;
  final VoidCallback? onContinue, onSkipTutorial;
  final String? saveWarning;

  @override
  State<DispatchScreen> createState() => _DispatchScreenState();
}

class _DispatchScreenState extends State<DispatchScreen>
    with WidgetsBindingObserver {
  final focus = FocusNode();
  late final audio = widget.audio ?? DispatchAudio();
  late final ConsoleMap map;
  late final Widget battlefield;
  bool abortPrompt = false;
  bool _reportedWin = false;
  double _gunPreviewUntil = 0;
  CameraView? _beforeAlert;
  static final _gunModels = {
    for (final gun in Gun.values)
      for (var level = 1; level <= Tower.maxLevel; level++)
        (gun, level): MachineProjection.gun(gun, mark: level),
  };
  static final _contactModels = {
    for (final type in [Contact.ward, Contact.tender, Contact.ram])
      type: MachineProjection.supportContact(type),
  };
  int? _pointer;
  int? _trackpad;
  double _trackpadScale = 1;
  VelocityTracker? _trackpadVelocity;
  Duration? _lastTrackpadPan;
  Offset? _down;
  bool _panning = false;
  bool _primary = false;
  final _touches = <int, Offset>{};
  Offset? _touchOrigin;
  bool _touchDragged = false;
  bool _multiTouch = false;
  VelocityTracker? _touchVelocity;
  Duration? _lastTouchMove;

  Operation get run => map.run;
  FieldTutorial? get _tutorial => switch (run) {
    final FieldTutorial tutorial => tutorial,
    _ => null,
  };
  bool get _practiceIsOpen => _tutorial?.openPlay ?? true;
  bool get _canDispatch => _tutorial?.canDispatch ?? true;

  bool _canBuild(int pad) =>
      _tutorial?.acceptsPlacement(pad, map.buildGun) ?? true;

  void _buildPad(int pad) {
    if (run.place(pad, map.buildGun) && !_practiceIsOpen) {
      map.selectedPad = null;
      map.hoverPad = null;
    }
  }

  Widget _tutorialReadout() => TutorialPrompt(
    lesson: _tutorial!.lesson,
    nativeTouch: _nativeMobile,
    touchBrowser:
        kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android),
    onLocate: _tutorial!.focusPoint == null ? null : _locateTutorial,
  );

  void _locateTutorial() {
    final drill = _tutorial;
    final point = drill?.focusPoint;
    if (point == null) return;
    if (drill!.lesson == TutorialLesson.findTrain) {
      _trainView();
      return;
    }
    _camera(() {
      final frame = _nativeMobile ? _touchChartFrame() : null;
      const zoom = 1.65;
      final targetScale = map.magnification * zoom / map.zoom;
      final offset = frame == null
          ? Offset.zero
          : (frame.center - map.viewportCenter) / targetScale;
      map.flyToPoint(point - offset, zoom: zoom);
    }, sound: ConsoleSound.plot);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    map = ConsoleMap(
      _frame,
      createRun: widget.createRun,
      compact: _nativeMobile,
      onAudioFrame: _audioFrame,
    );
    battlefield = GameWidget(game: map, autofocus: false);
    _updateAudio();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    map.reducedMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _trackpad = null;
      map.cancelCameraMotion();
      _cancelPointer();
      if (run.phase == Phase.running) setState(() => run.paused = true);
      _updateAudio();
    }
    if (widget.audio == null) {
      audio.foreground(state == AppLifecycleState.resumed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    focus.dispose();
    if (widget.audio == null) unawaited(audio.dispose());
    super.dispose();
  }

  void _frame() {
    if (!mounted) return;
    if (!_reportedWin && run.phase == Phase.won) {
      _reportedWin = true;
      widget.onCleared?.call(run);
    }
    setState(() {});
  }

  void _audioFrame() {
    if (!mounted) return;
    _updateAudio();
    for (final event in run.audioEvents) {
      audio.play(event.cue, source: event.at, heavy: event.heavy);
    }
    run.audioEvents.clear();
  }

  void _updateAudio() {
    final paused = run.paused || map.helpOpen;
    audio.operation(
      run,
      active: run.phase == Phase.running && !paused && map.isLoaded,
      paused: paused,
      listener: map.isLoaded && map.magnification > 0
          ? ChartListener(
              center: map.cameraCenter,
              viewport: Size(map.canvasSize.x, map.canvasSize.y),
              magnification: map.magnification,
              zoom: map.zoom,
            )
          : null,
    );
  }

  void _act(VoidCallback action, {ConsoleSound? sound, double pan = 0}) {
    map.stopPanGlide();
    focus.requestFocus();
    audio.userGesture();
    unawaited(audio.prepare());
    if (sound != null) audio.console(sound, pan: pan);
    setState(action);
    _updateAudio();
  }

  void _reset() {
    audio.menu();
    map.helpOpen = false;
    abortPrompt = false;
    map.reset();
    _reportedWin = false;
    _gunPreviewUntil = 0;
    _beforeAlert = null;
    _cancelPointer();
    _trackpad = null;
  }

  void _inspect(Offset pos, {bool touch = false}) {
    if (!map.isLoaded || map.magnification <= 0 || run.terminal || run.paused) {
      return;
    }
    final pan = (pos.dx / math.max(1, map.viewportCenter.dx) - 1) * .40;
    final at = map.toWorld(pos);
    final trainDistance = map.trainHitDistance(at, touch: touch);
    if (!map.field.contains(at) && !trainDistance.isFinite) return;
    final pad = map.padAt(at, touch: touch);
    final padDistance = pad == null
        ? double.infinity
        : (run.mission.pads[pad] - at).distanceSquared;
    final control = map.controlAt(at, touch: touch);
    final nearby = math.min(padDistance, control?.$3 ?? double.infinity);
    if (touch && map.inOverview) {
      final alert = map.alertAt(at);
      final alertDistance = alert == null
          ? double.infinity
          : (alert.at - at).distanceSquared;
      if (trainDistance < math.min(nearby, alertDistance)) {
        _trainView();
        return;
      }
      if (alert != null && alertDistance < math.min(nearby, trainDistance)) {
        _visitAlert(alert);
        return;
      }
    }
    if (control case (final kind, final anchor, final distance)
        when distance < math.min(padDistance, trainDistance)) {
      switch (kind) {
        case ChartControl.route:
          _act(run.throwSwitch);
        case ChartControl.facility:
          _act(run.useFacility);
        case ChartControl.sector:
          _camera(
            () => map.flyToPoint(anchor),
            sound: ConsoleSound.select,
            pan: pan,
          );
      }
      return;
    }
    // Prefer the closer symbol where ships and emplacements are adjacent.
    final closest = _contactAt(
      at,
      math.min(padDistance, trainDistance),
      touch: touch,
    );
    if (closest != null) {
      _act(
        () {
          run.designate(closest);
          map.selectedPad = null;
          map.trainSelected = false;
        },
        sound: ConsoleSound.select,
        pan: pan,
      );
      return;
    }
    if (trainDistance < padDistance) {
      _act(_selectTrain, sound: ConsoleSound.select, pan: pan);
    } else if (pad != null) {
      if (_tutorial?.canSelectPad(pad) == false) {
        audio.play(Cue.rejected);
        return;
      }
      _act(() {
        map.trainSelected = false;
        map.selectedPad = pad;
        _gunPreviewUntil = 0;
        if (run.priority != null) run.designate(run.priority);
        if (!touch && !run.towers.containsKey(pad)) {
          _buildPad(pad);
        } else {
          audio.console(ConsoleSound.select, pan: pan);
        }
      });
    } else if (map.selectedPad != null ||
        run.priority != null ||
        map.trainSelected) {
      _act(
        () {
          map.selectedPad = null;
          map.trainSelected = false;
          if (run.priority != null) run.designate(run.priority);
        },
        sound: ConsoleSound.close,
        pan: pan,
      );
    }
  }

  Bogey? _contactAt(Offset at, double maxDistance, {bool touch = false}) {
    Bogey? closest;
    var best = double.infinity;
    final minimumRadius = (touch ? 22 : 12) / map.magnification;
    for (final enemy in run.contacts) {
      if (!enemy.alive) continue;
      for (final (center, radius) in enemy.bodies) {
        final distance = (center - at).distanceSquared;
        final hitRadius = math.max(radius + 10, minimumRadius);
        if (distance > maxDistance ||
            distance >= best ||
            distance > hitRadius * hitRadius) {
          continue;
        }
        best = distance;
        closest = enemy;
      }
    }
    return closest;
  }

  void _hover(Offset? pos) {
    map.hoverPad = null;
    if (pos == null || !_mapInputEnabled || map.magnification <= 0) return;
    final at = map.toWorld(pos);
    if (!map.field.contains(at)) return;
    final pad = map.padAt(at);
    if (pad == null || _tutorial?.canSelectPad(pad) == false) return;
    final padDistance = (run.mission.pads[pad] - at).distanceSquared;
    final control = map.controlAt(at, touch: false);
    if (padDistance <= (control?.$3 ?? double.infinity) &&
        padDistance <= map.trainHitDistance(at, touch: false) &&
        _contactAt(at, padDistance) == null) {
      map.hoverPad = pad;
    }
  }

  void _pointerDown(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      _touchDown(event);
      return;
    }
    if (_pointer != null ||
        _trackpad != null ||
        map.helpOpen ||
        run.paused ||
        run.terminal ||
        !map.isLoaded) {
      return;
    }
    focus.requestFocus();
    map.cancelCameraMotion();
    _pointer = event.pointer;
    _down = event.localPosition;
    _primary = event.buttons == kPrimaryMouseButton;
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      _touchMove(event);
      return;
    }
    if (event.pointer != _pointer || _down == null || map.zoom <= 1) return;
    if (!_panning && (event.localPosition - _down!).distance < 6) return;
    if (!_panning) setState(() => _panning = true);
    map.hoverPad = null;
    map.pan(event.localDelta);
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      _touchUp(event);
      return;
    }
    if (event.pointer != _pointer) return;
    final click =
        _primary &&
        !_panning &&
        _down != null &&
        (event.localPosition - _down!).distance < 7;
    final wasPanning = _panning;
    _cancelPointer();
    if (wasPanning) setState(() {});
    if (click) _inspect(event.localPosition);
  }

  void _cancelPointer() {
    _pointer = null;
    _down = null;
    _panning = false;
    _touches.clear();
    _touchOrigin = null;
    _touchVelocity = null;
    _lastTouchMove = null;
  }

  void _touchDown(PointerDownEvent event) {
    if (!_mapInputEnabled || _pointer != null || _trackpad != null) return;
    map.cancelCameraMotion();
    map.hoverPad = null;
    if (_touches.isEmpty) {
      _touchOrigin = event.localPosition;
      _touchDragged = false;
      _multiTouch = false;
      _lastTouchMove = null;
      _touchVelocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.localPosition);
    } else {
      _multiTouch = true;
      _touchVelocity = null;
    }
    _touches[event.pointer] = event.localPosition;
  }

  void _touchMove(PointerMoveEvent event) {
    final previous = _touches[event.pointer];
    if (previous == null || !_mapInputEnabled) return;
    final pinch = _touches.length == 2;
    final other = pinch
        ? _touches.entries
              .firstWhere((finger) => finger.key != event.pointer)
              .value
        : null;
    _touches[event.pointer] = event.localPosition;
    if (other != null) {
      final oldSpan = (previous - other).distance;
      final span = (event.localPosition - other).distance;
      if (oldSpan < 12 || span < 12) return;
      map.moveCamera(
        (previous + other) / 2,
        scale: span / oldSpan,
        travel: (event.localPosition - previous) / 2,
      );
    } else if (_touches.length == 1) {
      if (!_touchDragged &&
          (event.localPosition - (_touchOrigin ?? previous)).distance < 7) {
        return;
      }
      _touchDragged = true;
      map.pan(event.localPosition - previous);
      _lastTouchMove = event.timeStamp;
      _touchVelocity?.addPosition(event.timeStamp, event.localPosition);
    }
  }

  void _touchUp(PointerUpEvent event) {
    if (_touches.remove(event.pointer) == null || _touches.isNotEmpty) return;
    final origin = _touchOrigin;
    if (_mapInputEnabled && !_multiTouch && origin != null) {
      if (!_touchDragged && (event.localPosition - origin).distance < 8) {
        _inspect(event.localPosition, touch: _nativeMobile);
      } else if (_lastTouchMove case final last?
          when !MediaQuery.disableAnimationsOf(context) &&
              event.timeStamp - last <= const Duration(milliseconds: 85)) {
        map.glidePan(
          _touchVelocity?.getVelocity().pixelsPerSecond ?? Offset.zero,
        );
      }
    }
    _touchOrigin = null;
    _touchVelocity = null;
  }

  bool get _mapInputEnabled =>
      map.isLoaded && !run.paused && !run.terminal && !map.helpOpen;

  void _startTrackpad(PointerPanZoomStartEvent event) {
    if (!_mapInputEnabled || _pointer != null || _touches.isNotEmpty) return;
    map.cancelCameraMotion();
    _trackpad = event.pointer;
    _trackpadScale = 1;
    _trackpadVelocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, Offset.zero);
    _lastTrackpadPan = null;
    map.hoverPad = null;
  }

  void _updateTrackpad(PointerPanZoomUpdateEvent event) {
    if (_trackpad != event.pointer || !_mapInputEnabled || event.scale <= 0) {
      return;
    }
    final previousFocalPoint =
        event.localPosition + event.localPan - event.localPanDelta;
    map.moveCamera(
      previousFocalPoint,
      scale: event.scale / _trackpadScale,
      travel: event.localPanDelta,
    );
    if ((event.scale - _trackpadScale).abs() > .001) {
      _trackpadVelocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.localPan);
      _lastTrackpadPan = null;
    } else if (event.localPanDelta != Offset.zero) {
      _trackpadVelocity?.addPosition(event.timeStamp, event.localPan);
      _lastTrackpadPan = event.timeStamp;
    }
    _trackpadScale = event.scale;
  }

  void _endTrackpad(PointerPanZoomEndEvent event) {
    if (_trackpad != event.pointer) return;
    _trackpad = null;
    final lastPan = _lastTrackpadPan;
    if (_mapInputEnabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        lastPan != null &&
        event.timeStamp - lastPan <= const Duration(milliseconds: 70)) {
      map.glidePan(
        _trackpadVelocity?.getVelocity().pixelsPerSecond ?? Offset.zero,
      );
    }
    _trackpadVelocity = null;
    _lastTrackpadPan = null;
  }

  void _scroll(PointerSignalEvent event) {
    if (event is PointerScrollInertiaCancelEvent) {
      map.stopPanGlide();
      return;
    }
    if (event is! PointerScrollEvent || !_mapInputEnabled) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (signal) {
      final wheel = signal as PointerScrollEvent;
      map.cancelCameraMotion();
      map.hoverPad = null;
      if (wheel.kind == PointerDeviceKind.trackpad &&
          !HardwareKeyboard.instance.isControlPressed) {
        map.pan(-wheel.scrollDelta);
      } else {
        map.zoomAt(math.exp(-wheel.scrollDelta.dy / 480), wheel.localPosition);
      }
    });
  }

  void _camera(VoidCallback update, {ConsoleSound? sound, double pan = 0}) {
    if (!map.isLoaded) return;
    map.stopPanGlide();
    focus.requestFocus();
    if (sound != null) audio.console(sound, pan: pan);
    setState(() {
      update();
      map.hoverPad = null;
    });
  }

  void _zoom(double ratio, {bool repeat = false}) => _camera(
    () => map.flyZoom(ratio),
    sound: repeat ? null : ConsoleSound.select,
    pan: .23,
  );

  void _overview() => _camera(map.flyToOverview, sound: ConsoleSound.open);

  void _selectTrain() {
    _tutorial?.confirmTrainView();
    map.trainSelected = run.visibleTrainMarker != null;
    map.selectedPad = null;
    map.hoverPad = null;
    _gunPreviewUntil = 0;
  }

  void _trainView() {
    _camera(() {
      _selectTrain();
      map.flyToTrain();
    }, sound: ConsoleSound.plot);
  }

  void _visitAlert(TacticalAlert alert) => _camera(
    () {
      if (_nativeMobile) _beforeAlert ??= map.cameraView;
      map.flyToAlert(alert, frame: _nativeMobile ? _touchChartFrame() : null);
    },
    sound: ConsoleSound.plot,
    pan: _nativeMobile ? -.23 : 0,
  );

  void _returnFromAlert() {
    final view = _beforeAlert;
    if (view == null) return;
    _camera(
      () {
        _beforeAlert = null;
        map.flyToView(view);
      },
      sound: ConsoleSound.close,
      pan: -.20,
    );
  }

  void _cycleSpeed() =>
      _act(map.cycleSimulationSpeed, sound: ConsoleSound.select, pan: .26);

  void _swapAim() {
    if (_practiceIsOpen) {
      run.railOrder = run.railOrder == Order.hull ? Order.drive : Order.hull;
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final repeatingZoom =
        event is KeyRepeatEvent &&
        (key == LogicalKeyboardKey.keyQ || key == LogicalKeyboardKey.keyE);
    if (event is! KeyDownEvent && !repeatingZoom) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      final sound = map.helpOpen
          ? ConsoleSound.close
          : run.paused
          ? ConsoleSound.resume
          : ConsoleSound.hold;
      _act(() {
        if (map.helpOpen) {
          map.helpOpen = false;
          abortPrompt = false;
        } else if (!run.terminal) {
          run.paused = !run.paused;
        }
      }, sound: run.terminal ? null : sound);
    } else if (map.helpOpen || run.paused || run.terminal) {
      return KeyEventResult.ignored;
    } else if (HardwareKeyboard.instance.isShiftPressed &&
        _gunKeys.take(4).contains(key) &&
        _gunKeys.indexOf(key) < run.mission.sectors.length) {
      _camera(
        () => map.flyToPoint(run.mission.sectors[_gunKeys.indexOf(key)].$2),
      );
    } else if (_gunKeys.contains(key) &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _selectGun(Gun.values[_gunKeys.indexOf(key)]);
    } else if (key == LogicalKeyboardKey.keyD) {
      _act(() => run.transfer(Power.drive));
    } else if (key == LogicalKeyboardKey.keyC) {
      _act(() => run.transfer(Power.guns));
    } else if (key == LogicalKeyboardKey.enter) {
      _act(run.dispatch);
    } else if (key == LogicalKeyboardKey.keyU) {
      if (map.selectedPad case final pad?) _act(() => run.upgrade(pad));
    } else if (key == LogicalKeyboardKey.keyX) {
      _act(_swapAim, sound: ConsoleSound.select, pan: .26);
    } else if (key == LogicalKeyboardKey.keyG) {
      _act(run.useFacility);
    } else if (key == LogicalKeyboardKey.keyR) {
      _act(run.throwSwitch);
    } else if (key == LogicalKeyboardKey.keyF) {
      _trainView();
    } else if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.home) {
      _overview();
    } else if (key == LogicalKeyboardKey.keyE ||
        key == LogicalKeyboardKey.equal) {
      _zoom(repeatingZoom ? 1.06 : 1.27, repeat: repeatingZoom);
    } else if (key == LogicalKeyboardKey.keyQ ||
        key == LogicalKeyboardKey.minus) {
      _zoom(repeatingZoom ? 1 / 1.06 : .79, repeat: repeatingZoom);
    } else if (key == LogicalKeyboardKey.keyT) {
      _cycleSpeed();
    } else if (key == LogicalKeyboardKey.keyM) {
      _act(() => audio.toggleMute(pan: .26));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static const _gunKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
  ];

  void _selectGun(Gun gun) => _act(
    () {
      map.buildGun = gun;
      if (run.priority != null) run.designate(run.priority);
      _gunPreviewUntil = map.clock + 3.5;
    },
    sound: ConsoleSound.select,
    pan: -.34 + gun.index * .18,
  );

  @override
  Widget build(BuildContext context) {
    final field = Focus(
      autofocus: true,
      focusNode: focus,
      onKeyEvent: _key,
      child: LayoutBuilder(builder: (context, bounds) => _view(bounds.biggest)),
    );
    return Scaffold(body: _nativeMobile ? field : SafeArea(child: field));
  }

  Widget _view(Size size) {
    final panelOpen = map.helpOpen || run.paused || run.terminal;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: ClipRect(child: battlefield)),
        MouseRegion(
          cursor: _panning
              ? SystemMouseCursors.grabbing
              : map.zoom > 1 && map.hoverPad == null
              ? SystemMouseCursors.grab
              : SystemMouseCursors.precise,
          onHover: (event) => _hover(event.localPosition),
          onExit: (event) => _hover(null),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: (_) => setState(_cancelPointer),
            onPointerPanZoomStart: _startTrackpad,
            onPointerPanZoomUpdate: _updateTrackpad,
            onPointerPanZoomEnd: _endTrackpad,
            onPointerSignal: _scroll,
          ),
        ),
        if (panelOpen)
          _overlay()
        else if (_nativeMobile)
          SafeArea(
            child: LayoutBuilder(
              builder: (context, bounds) => _touchInstruments(bounds.biggest),
            ),
          )
        else
          FittedBox(
            fit: BoxFit.fill,
            child: _fieldInstruments(size / desktopInterfaceScale(size)),
          ),
        if (!panelOpen &&
            (hullCondition(run.trainHull) == HullCondition.critical ||
                map.hullFlash > 0))
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('train-hull-warning'),
                painter: _HullWarningFrame(
                  critical:
                      hullCondition(run.trainHull) == HullCondition.critical,
                  hit: map.hullFlash,
                  time: map.clock,
                  reducedMotion: map.reducedMotion,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _touchInstruments(Size size) {
    final pad = map.selectedPad;
    final tower = run.towers[pad];
    final selected = run.priority;
    final action = run.facilityLabel;
    final land = size.width >= 620;
    final alert = _tacticalAlert();
    final showNavigation = alert != null || _beforeAlert != null;
    final showInspection =
        selected != null || tower != null || map.clock < _gunPreviewUntil;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: ChartSurface(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 1, 7, 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: land ? 83 : 64,
                        child: _salvageReading(compact: !land),
                      ),
                      Expanded(
                        child: land
                            ? IgnorePointer(
                                child: Row(
                                  children: [
                                    Expanded(child: _hullReading()),
                                    const SizedBox(width: 12),
                                    Expanded(child: _terminalReading()),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      _touchControl('−', () => _zoom(.79), label: 'Zoom out'),
                      _touchControl('+', () => _zoom(1.27), label: 'Zoom in'),
                      _touchControl('Map', _overview),
                      _touchControl('Train', _trainView),
                      _touchControl(
                        'Pause',
                        () => _act(
                          () => run.paused = true,
                          sound: ConsoleSound.hold,
                          pan: .30,
                        ),
                      ),
                    ],
                  ),
                  if (_tutorial != null)
                    _tutorialReadout()
                  else
                    IgnorePointer(
                      child: Row(
                        children: [
                          if (!land) ...[
                            ConsoleLabel(
                              '${run.trainHull}% ${hullCondition(run.trainHull) == HullCondition.critical ? 'CRITICAL' : 'HULL'}',
                              color: _hullInk(run.trainHull),
                              size: 9,
                            ),
                            const SizedBox(width: 6),
                            ConsoleLabel('${run.integrity}% TERM.', size: 9),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              land
                                  ? '${run.mission.name}  /  ${_missionStatus()}'
                                  : _missionStatus(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: _missionStatusInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (showInspection)
          Positioned(
            top: showNavigation && size.width < 480 ? 123 : 78,
            right: 9,
            child: IgnorePointer(child: _inspection(compact: true)),
          ),
        if (showNavigation)
          Positioned(
            top: 73,
            left: 9,
            child: ChartSurface(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (alert != null)
                    _touchControl(
                      '${alert.label}  ›',
                      () => _visitAlert(alert),
                      label: 'Focus ${alert.label}',
                      active: true,
                    ),
                  if (_beforeAlert != null)
                    _touchControl(
                      'Return',
                      _returnFromAlert,
                      label: 'Return to previous view',
                    ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ChartSurface(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (pad != null)
                    DecoratedBox(
                      decoration: const BoxDecoration(color: consoleKeySurface),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tower == null
                                  ? 'Pad ${pad + 1} · ${map.buildGun.label}'
                                  : '${tower.kind.label} Mk ${tower.level} · ${tower.hull} hull',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: consoleText,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (tower == null)
                            _touchControl(
                              'Build · ${map.buildGun.cost}',
                              _canBuild(pad)
                                  ? () => _act(() => _buildPad(pad))
                                  : null,
                              primary: _canBuild(pad),
                            )
                          else if (tower.assembling || tower.recovering)
                            Text(
                              tower.assembling
                                  ? 'Setup ${tower.setupRemaining.ceil()}s'
                                  : 'Recovering ${tower.recoveryRemaining.ceil()}s',
                              style: const TextStyle(color: dim),
                            )
                          else if (_practiceIsOpen) ...[
                            if (tower.refitting)
                              Text(
                                _refitStatus(tower),
                                style: const TextStyle(
                                  color: consoleAccent,
                                  fontSize: 12,
                                ),
                              )
                            else if (tower.upgradeCost case final cost?)
                              _touchControl(
                                'Upgrade · $cost',
                                () => _act(() => run.upgrade(pad)),
                              ),
                            _touchControl(
                              'Recover +${tower.resale}',
                              () => _act(() => run.recover(pad)),
                            ),
                          ],
                          _touchControl(
                            '×',
                            () => _act(
                              () => map.selectedPad = null,
                              sound: ConsoleSound.close,
                              pan: .24,
                            ),
                            label: 'Deselect pad',
                          ),
                        ],
                      ),
                    ),
                  if (size.width >= 1040)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: _touchGuns()),
                        const SizedBox(width: 8),
                        ..._touchOrders(action),
                      ],
                    )
                  else ...[
                    _touchGuns(),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: _touchOrders(action)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _touchGuns() => _gunRoster((gun) {
    final name = switch (gun) {
      Gun.repeater => 'Repeater',
      Gun.lance => 'Lance',
      Gun.mortar => 'Mortar',
      Gun.arc => 'Arc',
      Gun.flechette => 'Flechette',
      Gun.tether => 'Tether',
      Gun.rocket => 'Rocket',
      Gun.phalanx => 'Phalanx',
    };
    return _touchControl(
      '$name ${gun.cost}',
      () => _selectGun(gun),
      label: '${gun.label}, ${gun.cost} salvage',
      active: map.buildGun == gun,
      highlighted: _tutorial?.requestedGun == gun,
      model: RepaintBoundary(
        child: CustomPaint(
          key: ValueKey('touch-weapon-model-${gun.name}'),
          size: const Size(39, 23),
          painter: _GunGlyph(
            gun,
            map.buildGun == gun ? consoleAccent : consoleMuted,
          ),
        ),
      ),
    );
  });

  static const _weaponGroups = [
    ('LIGHT', [Gun.repeater, Gun.flechette]),
    ('CONTROL', [Gun.arc, Gun.phalanx, Gun.tether]),
    ('HEAVY', [Gun.mortar, Gun.lance, Gun.rocket]),
  ];

  Widget _gunRoster(Widget Function(Gun) slot) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = width >= 576
          ? 8
          : width >= 360
          ? 5
          : 3;
      const gap = 12.0;
      final gaps = columns == 8
          ? 2
          : columns == 5
          ? 1
          : 0;
      final slotWidth = (width - gap * gaps) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: 8,
        children: [
          for (final (label, guns) in _weaponGroups)
            SizedBox(
              width: guns.length * slotWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ConsoleLabel(label, size: 9),
                        const Divider(
                          height: 6,
                          thickness: 1,
                          color: consoleTrack,
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      for (final gun in guns)
                        Expanded(
                          key: ValueKey('weapon-slot-${gun.name}'),
                          child: slot(gun),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  List<Widget> _touchOrders(String? facility) => [
    _touchControl(
      'Speed ${map.simulationSpeed}×',
      _cycleSpeed,
      active: map.simulationSpeed > 1,
    ),
    if (run.phase == Phase.staging)
      _touchControl(
        'Dispatch',
        _canDispatch ? () => _act(run.dispatch) : null,
        primary: _canDispatch,
        active: _canDispatch,
      )
    else if (!run.docked) ...[
      _touchControl(
        'Drive',
        () => _act(() => run.transfer(Power.drive)),
        highlighted: _tutorial?.lesson == TutorialLesson.drive,
        active: !run.weaponsOnline,
      ),
      _touchControl(
        'Weapons',
        () => _act(() => run.transfer(Power.guns)),
        highlighted: _tutorial?.lesson == TutorialLesson.weapons,
        active: run.weaponsOnline,
      ),
    ],
    if (run.canSwitch)
      _touchControl(run.routeName, () => _act(run.throwSwitch)),
    if (_practiceIsOpen &&
        run.towers.values.any((tower) => tower.kind.supportsDriveAim))
      _touchControl(
        run.railOrder == Order.drive ? 'Aim Drive' : 'Aim Hull',
        () => _act(_swapAim, sound: ConsoleSound.select, pan: .26),
      ),
    if (facility != null && (run.canUseFacility || run.loadingRemaining > 0))
      _touchControl(
        run.loadingRemaining > 0
            ? 'Loading ${run.loadingRemaining.ceil()}s'
            : facility,
        () => _act(run.useFacility),
      ),
  ];

  Widget _touchControl(
    String text,
    VoidCallback? tap, {
    bool active = false,
    bool highlighted = false,
    bool primary = false,
    String? label,
    Widget? model,
  }) {
    final caption = Text(
      text,
      semanticsLabel: label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: consoleUiFont,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        decoration: active ? TextDecoration.underline : null,
        decorationColor: active && primary ? consoleDarkInk : null,
        decorationThickness: active ? consoleSelectionUnderline : null,
      ),
    );
    final style = TextButton.styleFrom(
      foregroundColor: primary
          ? consoleDarkInk
          : active
          ? consoleAccent
          : consoleText,
      minimumSize: const Size(42, 44),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      shape: const RoundedRectangleBorder(),
      backgroundColor: primary ? consoleAccent : Colors.transparent,
    );
    final control = Semantics(
      selected: active ? true : null,
      child: TextButton(
        onPressed: tap,
        style: primary
            ? consolePrimaryFeedback(style)
            : style.copyWith(overlayColor: consoleControlOverlay),
        child: model == null
            ? caption
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(child: model),
                  SizedBox(
                    height: 16,
                    child: FittedBox(fit: BoxFit.scaleDown, child: caption),
                  ),
                ],
              ),
      ),
    );
    return TutorialControlOutline(active: highlighted, child: control);
  }

  Widget _fieldInstruments(Size size) {
    final wide = size.width >= 950;
    final edge = wide ? 22.0 : 10.0;
    final showInspection =
        run.priority != null ||
        run.towers.containsKey(map.selectedPad) ||
        map.clock < _gunPreviewUntil;

    return SizedBox.fromSize(
      size: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ChartSurface(
              child: Padding(
                padding: EdgeInsets.fromLTRB(edge, 10, edge, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _tutorial == null
                          ? IgnorePointer(child: _waveReadout(wide))
                          : _tutorialReadout(),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: wide ? 101 : 69,
                      child: _salvageReading(compact: !wide),
                    ),
                    if (wide) ...[
                      const SizedBox(width: 12),
                      SizedBox(width: 81, child: _hullReading()),
                      const SizedBox(width: 17),
                      SizedBox(width: 81, child: _terminalReading()),
                      const SizedBox(width: 23),
                    ],
                    _Tool(
                      Icons.remove_rounded,
                      'Zoom out',
                      map.zoom > 1 ? () => _zoom(.79) : null,
                      shortcut: 'Q',
                    ),
                    _Tool(
                      Icons.add_rounded,
                      'Zoom in',
                      map.zoom < map.maxZoom ? () => _zoom(1.27) : null,
                      shortcut: 'E',
                    ),
                    const SizedBox(width: 5),
                    _MapText('Overview', _overview),
                    if (wide || _tutorial != null)
                      _MapText('Train', _trainView),
                    const SizedBox(width: 5),
                    Tooltip(
                      message: 'Change game speed (T)',
                      child: _MapText(
                        'Speed ${map.simulationSpeed}×',
                        _cycleSpeed,
                      ),
                    ),
                    _Tool(
                      Icons.pause_rounded,
                      'Field menu',
                      () => _act(
                        () => run.paused = true,
                        sound: ConsoleSound.hold,
                        pan: .30,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (wide && showInspection)
            Positioned(
              right: edge,
              top: 108,
              child: IgnorePointer(child: _inspection()),
            ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: ChartSurface(
              child: Padding(
                padding: EdgeInsets.fromLTRB(edge, 9, edge, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(flex: wide ? 5 : 6, child: _emplacements(wide)),
                    SizedBox(width: wide ? 24 : 9),
                    if (wide) Expanded(flex: 2, child: _sectorControls()),
                    if (wide) const SizedBox(width: 24),
                    Expanded(flex: wide ? 3 : 4, child: _trainControls(wide)),
                  ],
                ),
              ),
            ),
          ),
          if (map.zoom > 1.06 && wide)
            Positioned(
              right: edge,
              bottom: 159,
              child: Semantics(
                label: 'Tactical overview',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (event) {
                    final at = event.localPosition;
                    _camera(
                      () => map.flyToPoint(
                        Offset(
                          map.field.left +
                              at.dx / _miniSize.width * map.field.width,
                          map.field.top +
                              at.dy / _miniSize.height * map.field.height,
                        ),
                        zoom: map.zoom,
                      ),
                    );
                  },
                  child: CustomPaint(size: _miniSize, painter: _MiniMap(map)),
                ),
              ),
            ),
          if (_tacticalAlert() case final threat? when map.zoom > 1)
            _contactBearing(threat, wide, size.height),
        ],
      ),
    );
  }

  Widget _salvageReading({required bool compact}) => IgnorePointer(
    child: Semantics(
      label: 'Salvage ${run.salvage}',
      excludeSemantics: true,
      child: Column(
        key: const ValueKey('salvage-readout'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConsoleLabel('SALVAGE', color: consoleAccent, size: compact ? 9 : 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${run.salvage}',
              style: consoleTitle.copyWith(
                color: consoleAccent,
                fontSize: compact ? 22 : 27,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _hullReading() => ConsoleReading(
    hullCondition(run.trainHull) == HullCondition.critical
        ? 'CRITICAL HULL'
        : 'TRAIN HULL',
    '${run.trainHull}%',
    compact: true,
    progress: run.trainHull / maxTrainHull,
    color: _hullInk(run.trainHull),
  );

  Widget _terminalReading() => ConsoleReading(
    'TERMINAL',
    '${run.integrity}%',
    compact: true,
    progress: run.integrity / maxGate,
    color: run.integrity < 45 ? consoleDanger : consoleText,
  );

  Widget _contactBearing(TacticalAlert threat, bool wide, double height) {
    final direction = threat.at - map.cameraCenter;
    final heading = direction.direction;
    final horizontal = direction.dx.abs() > direction.dy.abs();
    return Positioned(
      left: direction.dx < 0 ? (wide ? 26 : 8) : null,
      right: direction.dx >= 0 ? (wide ? 26 : 8) : null,
      top: horizontal
          ? height * .45
          : direction.dy < 0
          ? 130
          : null,
      bottom: !horizontal && direction.dy >= 0 ? 262 : null,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: consoleDanger,
          backgroundColor: consoleKeySurface,
          padding: const EdgeInsets.fromLTRB(5, 6, 8, 6),
          shape: const RoundedRectangleBorder(),
        ),
        onPressed: () => _visitAlert(threat),
        icon: Transform.rotate(
          angle: heading,
          child: const Icon(Icons.east, size: 14),
        ),
        label: ConsoleLabel(
          threat.label.toUpperCase(),
          color: consoleDanger,
          size: 10,
        ),
      ),
    );
  }

  Rect? _touchChartFrame() {
    final safeArea = MediaQuery.paddingOf(context);
    final width = map.canvasSize.x - safeArea.horizontal;
    final dockHeight =
        (width >= 1040
            ? 68
            : width >= 574
            ? 106
            : 150) +
        (map.selectedPad == null ? 0 : 45);
    final top = safeArea.top + 119;
    final bottom = map.canvasSize.y - safeArea.bottom - dockHeight;
    if (width <= 36 || bottom - top <= 36) return null;
    return Rect.fromLTRB(
      safeArea.left + 8,
      top,
      map.canvasSize.x - safeArea.right - 8,
      bottom,
    );
  }

  TacticalAlert? _tacticalAlert() {
    if (!map.isLoaded) return null;
    final viewport =
        (_nativeMobile ? _touchChartFrame() : null) ??
        (Offset.zero & Size(map.canvasSize.x, map.canvasSize.y));
    TacticalAlert? rear;
    for (final alert in map.tacticalAlerts) {
      if (_nativeMobile && map.inOverview) return alert;
      if (!viewport.contains(map.origin + alert.at * map.magnification)) {
        return alert;
      }
      if (_nativeMobile && alert.rear) rear ??= alert;
    }
    return rear;
  }

  Color get _missionStatusInk {
    if (map.recentHullDamage > 0 || map.recentTerminalDamage > 0) {
      return _hullCriticalInk;
    }
    return run.imminentBreach == null ? consoleMuted : consoleWarning;
  }

  String _missionStatus() {
    if (map.recentHullDamage > 0) {
      return 'TRAIN HIT · −${map.recentHullDamage} HULL';
    }
    if (map.recentTerminalDamage > 0) {
      return 'TERMINAL HIT · −${map.recentTerminalDamage} INTEGRITY';
    }
    if (run.imminentBreach case final threat?) {
      return 'Terminal at risk · ${threat.contact.type.label} in ~${threat.seconds.ceil()}s';
    }
    if (run.phase == Phase.staging) {
      return 'Place guns on the marked + positions.';
    }
    if (run.docked &&
        run.mission.facility == Facility.requiredScan &&
        !run.relayOnline) {
      return 'Power the terminal relay${_nativeMobile ? '' : ' [G]'}';
    }
    if (run.transferRemaining > 0) {
      return 'Core transfer · ${run.transferRemaining.ceil()}s';
    }
    if (run.loadingOpensIn case final seconds?) {
      return 'Loading supplies · rear raid in ${seconds.ceil()}s';
    }
    if (run.loadingRemaining > 0) {
      return 'Loading supplies · ${run.loadingRemaining.ceil()}s';
    }
    if (run.contacts.any(
      (unit) => unit.onRails && unit.demolitionTarget != null,
    )) {
      return 'Rail battery targeting a gun';
    }
    if (run.contacts.any((unit) => unit.railAttackingTrain)) {
      return 'Rail gun aiming at the last coach';
    }
    if (run.contacts.any(
      (unit) => unit.rearPursuit && unit.demolitionTarget != null,
    )) {
      return 'Rear scout lining up on a gun';
    }
    if (run.contacts.any((unit) => unit.demolitionTarget != null)) {
      return 'Demolition targeting a gun';
    }
    if (run.berthing) return 'Entering the berth · protect the last coach';
    if (run.railArrivals.firstOrNull case final arrival?
        when arrival.opensIn(run.elapsed) <= 10 || run.raidOpensIn == null) {
      final time = arrival.opensIn(run.elapsed).ceil();
      final label = arrival.splits ? 'Depot wave / bypass' : 'Depot rail wave';
      return '$label · ${arrival.remaining} incoming${time == 0 ? '' : ' · ${time}s'}';
    }
    if (run.raidOpensIn case final seconds? when seconds > 0) {
      return 'Raid opens in ${seconds.ceil()}s · ${run.waveName.toLowerCase()}';
    }
    final rear = run.rearArrivals.toList();
    if (rear.isNotEmpty) {
      final incoming = rear.fold(
        0,
        (total, arrival) => total + arrival.remaining,
      );
      if (rear.length == 1) {
        return 'Rear column · $incoming incoming · ${rear.single.opensIn(run.elapsed).ceil()}s';
      }
      return '${rear.length} rear columns · $incoming incoming';
    }
    if (run.reserveOpensIn case final time?) {
      return 'Pursuit reserve in ${time.ceil()}s · keep moving';
    }
    if (run.contacts.any((unit) => unit.alive && unit.railCutoff)) {
      return 'Cutoff trains are headed for the terminal';
    }
    if (run.contacts.any((unit) => unit.onRails && run.huntsTrain(unit))) {
      return 'Enemy trains are closing from behind';
    }
    if (run.contacts.any(run.huntsTrain)) {
      return 'Interceptors are hunting the train';
    }
    if (!run.docked && run.contacts.any((unit) => unit.scouting)) {
      return 'Rear scouts sweeping for guns';
    }
    if (run.contacts.isNotEmpty) {
      final count = run.contacts.length;
      if (run.docked) {
        return count == 1 ? '1 attacker left' : '$count attackers left';
      }
      return 'Attackers are heading for ${run.mission.to}';
    }
    if (run.raidOpensIn == 0) {
      return 'More attackers inbound at the marked entries';
    }
    if (run.distanceToRaid case final remaining?) {
      final seconds =
          (remaining / (run.weaponsOnline ? run.coastLimit : run.driveLimit))
              .ceil();
      return run.weaponsOnline
          ? 'Clear track · Drive${_nativeMobile ? '' : ' [D]'} advances faster'
          : 'Clear track · next raid in about ${seconds}s';
    }
    if (run.nextWave case final whenReady? when !run.mission.usesSectorRaids) {
      final wait = math.max(0, whenReady - run.elapsed).ceil();
      if (wait > 0) return 'Clear track · next wave in ${wait}s';
    }

    return run.docked
        ? 'Clear the remaining attackers'
        : 'Continue to ${run.mission.to}';
  }

  Widget _sectorControls() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 14,
    children: [
      if (run.canSwitch)
        _MapText('${run.alternateRouteName}  R', () => _act(run.throwSwitch)),
    ],
  );

  Widget _waveReadout(bool wide) {
    final staging = run.phase == Phase.staging;
    final statusInk = _missionStatusInk;
    final shortfall =
        statusInk == consoleMuted &&
        run.noticeFor > 0 &&
        (run.notice?.startsWith('Need ') ?? false);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConsoleLabel(
          staging
              ? (widget.leg == null
                    ? 'TRAINING'
                    : 'LEG ${widget.leg! + 1} / $campaignLegCount')
              : 'WAVE ${run.wave} / ${run.mission.waves.length}   ${_clock(run.elapsed)}',
          color: consoleAccent,
          size: 10,
        ),
        const SizedBox(height: 3),
        Text(
          run.mission.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: consoleTitle.copyWith(fontSize: wide ? 25 : 18),
        ),
        const SizedBox(height: 3),
        Text(
          shortfall ? run.notice! : _missionStatus(),
          maxLines: wide ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: shortfall ? consoleWarning : statusInk,
            fontSize: wide ? 14 : 12,
          ),
        ),
      ],
    );
  }

  String _refitStatus(Tower tower) {
    final start = run.phase == Phase.staging ? ' on dispatch' : '';
    return 'Refit Mk ${tower.level + 1} · ${tower.refitRemaining.ceil()}s$start';
  }

  Widget _emplacements(bool wide) {
    final tower = run.towers[map.selectedPad];
    final hasAimWeapons = run.towers.values.any(
      (tower) => tower.kind.supportsDriveAim,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tower != null && _practiceIsOpen) ...[
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 5),
                child: ConsoleLabel(
                  '${tower.kind.label.toUpperCase()}  MK ${tower.level}'
                  '${tower.assembling
                      ? '  SETUP ${tower.setupRemaining.ceil()}S'
                      : tower.recovering
                      ? '  RECOVER ${tower.recoveryRemaining.ceil()}S'
                      : '  ${tower.hull} HULL'}',
                  size: 10,
                  color: tower.hull < Tower.maxHull
                      ? consoleWarning
                      : consoleText,
                ),
              ),
              if (tower.refitting)
                ConsoleLabel(
                  _refitStatus(tower).toUpperCase(),
                  color: consoleAccent,
                  size: 10,
                )
              else if (tower.upgradeCost case final cost?
                  when !tower.assembling && !tower.recovering)
                _OrderLink(
                  'Upgrade · $cost',
                  'U',
                  onTap: () => _act(() => run.upgrade(tower.pad)),
                ),
              if (!tower.assembling && !tower.recovering)
                _OrderLink(
                  'Recover +${tower.resale}',
                  '',
                  onTap: () => _act(() => run.recover(tower.pad)),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        const ConsoleLabel('EMPLACEMENTS', size: 10),
        const SizedBox(height: 5),
        _gunRoster(
          (gun) => _WeaponSlot(
            gun: gun,
            selected: map.buildGun == gun,
            showName: wide,
            highlighted: _tutorial?.requestedGun == gun,
            onTap: () => _selectGun(gun),
          ),
        ),
        if (_practiceIsOpen && hasAimWeapons)
          _OrderLink(
            run.railOrder == Order.drive ? 'Aim at drive' : 'Aim at hull',
            'X',
            onTap: () => _act(_swapAim, sound: ConsoleSound.select, pan: .26),
          ),
      ],
    );
  }

  Widget _trainControls(bool wide) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!wide) ...[
        Row(
          children: [
            Expanded(child: _hullReading()),
            const SizedBox(width: 8),
            Expanded(child: _terminalReading()),
          ],
        ),
      ] else
        ConsoleLabel(
          run.docked ? 'TRAIN DOCKED' : 'POWER DISTRIBUTION',
          size: 10,
        ),
      const SizedBox(height: 5),
      if (run.phase == Phase.staging)
        _Key(
          'Dispatch train',
          hint: 'ENTER',
          solid: _canDispatch,
          selected: _canDispatch,
          onTap: _canDispatch ? () => _act(run.dispatch) : null,
        )
      else if (!run.docked)
        Row(
          children: [
            Expanded(
              child: _OrderLink(
                'Drive',
                'D',
                highlighted: _tutorial?.lesson == TutorialLesson.drive,
                selected: !run.weaponsOnline,
                onTap: () => _act(() => run.transfer(Power.drive)),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: _OrderLink(
                'Weapons',
                'C',
                highlighted: _tutorial?.lesson == TutorialLesson.weapons,
                selected: run.weaponsOnline,
                onTap: () => _act(() => run.transfer(Power.guns)),
              ),
            ),
          ],
        ),
      if (run.facilityLabel case final label? when run.mission.facility != null)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: _OrderLink(
            run.loadingRemaining > 0
                ? 'Loading ${run.loadingRemaining.ceil()}s'
                : label,
            'G',
            selected: run.canUseFacility,
            onTap: run.canUseFacility ? () => _act(run.useFacility) : null,
          ),
        ),
      if (!wide && run.canSwitch)
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: _OrderLink(
            run.alternateRouteName,
            'R',
            onTap: () => _act(run.throwSwitch),
          ),
        ),
    ],
  );

  Widget _inspection({bool compact = false}) {
    final unit = run.priority;
    final tower = map.clock < _gunPreviewUntil
        ? null
        : run.towers[map.selectedPad];
    final gun = tower?.kind ?? map.buildGun;
    final label = unit?.type.label ?? gun.label;
    final cycle = gun.cycle(
      powered: run.weaponsOnline || gun.needsWeapons,
      mark: tower?.level ?? 1,
    );
    final firingCycle = gun == Gun.phalanx
        ? 'CONTINUOUS FIRE · 1S RELOAD'
        : '${cycle.toStringAsFixed(2)}S CYCLE';
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tint = unit == null ? consoleAccent : consoleDanger;
    final target = unit == null
        ? null
        : unit.demolitionTarget != null
        ? 'GUN ${unit.demolitionTarget!.pad + 1}'
        : run.huntsTrain(unit)
        ? 'TRAIN'
        : unit.scouting && !run.docked
        ? 'SCOUTING'
        : run.mission.to.toUpperCase();
    final contactStatus = switch (unit) {
      Bogey(disabled: true) => 'DRIVE OUT',
      Bogey(tetherRemaining: > 0) => 'TETHERED',
      Bogey(type: Contact.ward, suppressed: > 0) => 'SHIELD OFF',
      Bogey(type: Contact.jammer, suppressed: > 0) => 'JAM OFF',
      Bogey(type: Contact.ram, surged: true) => 'CHARGING',
      Bogey(driveWear: > 0) => 'DRIVE DAMAGED',
      _ => '',
    };
    final contactModel = _contactModels[unit?.type];
    return SizedBox(
      width: compact ? 148 : 242,
      child: ChartSurface(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 7 : 12,
            compact ? 5 : 10,
            compact ? 7 : 12,
            compact ? 7 : 12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConsoleLabel(
                unit != null
                    ? 'PRIORITY CONTACT'
                    : tower != null
                    ? 'MK ${tower.level}'
                    : '${gun.cost} SALVAGE',
                color: tint,
                size: compact ? 8 : 10,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: consoleTitle.copyWith(fontSize: compact ? 14 : 20),
              ),
              RepaintBoundary(
                child: SizedBox(
                  height: compact ? 62 : 112,
                  width: double.infinity,
                  child: CustomPaint(
                    key: compact
                        ? const ValueKey('touch-inspection-model')
                        : null,
                    painter: unit == null
                        ? _InspectionPainter(
                            _gunModels[(gun, tower?.level ?? 1)]!,
                            yaw:
                                -.52 +
                                (reduced ? 0 : math.sin(map.clock * .68) * .22),
                          )
                        : contactModel != null
                        ? _InspectionPainter(
                            contactModel,
                            yaw: -.65,
                            tint: consoleDanger,
                            driveOut: unit.disabled,
                            jamOut: unit.suppressed > 0,
                          )
                        : _ContactReadout(
                            unit.type,
                            unit.disabled
                                ? amber
                                : unit.suppressed > 0
                                ? arcInk
                                : red,
                          ),
                  ),
                ),
              ),
              if (unit != null) ...[
                ConsoleLabel(
                  '${unit.hp.ceil()} / ${unit.maxHp.toInt()} HULL',
                  size: compact ? 8 : 10,
                ),
                if (contactStatus.isNotEmpty)
                  ConsoleLabel(
                    contactStatus,
                    size: compact ? 8 : 9,
                    color: tint,
                  ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: unit.hullFraction,
                  minHeight: 3,
                  backgroundColor: consoleTrack,
                  color: tint,
                ),
                if (!compact) ...[
                  const SizedBox(height: 7),
                  ConsoleLabel('TARGET  $target', size: 9),
                ],
              ],
              if (unit == null)
                ConsoleLabel(
                  '${(tower?.range ?? gun.range).round()} RANGE  ·  $firingCycle',
                  size: compact ? 8 : 9,
                  color: consoleMuted,
                ),
              if (unit == null && !compact)
                ConsoleLabel('REFIT  ${gun.refitNote.toUpperCase()}', size: 9),
              if (!compact || unit != null) ...[
                const SizedBox(height: 4),
                Text(
                  unit?.fieldNote ?? gun.description,
                  maxLines: compact ? 2 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: consoleMuted,
                    fontSize: compact ? 11 : 13,
                    height: 1.25,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _overlay() {
    if (abortPrompt) {
      return ConsoleConfirmation(
        label: run.mission.name.toUpperCase(),
        title: 'Restart run?',
        description: 'Return to deployment and discard progress in this run.',
        cancelLabel: 'Cancel',
        confirmLabel: 'Restart run',
        onCancel: () => _act(
          () {
            abortPrompt = false;
            map.helpOpen = false;
          },
          sound: ConsoleSound.close,
          pan: .26,
        ),
        onConfirm: () => _act(_reset, sound: ConsoleSound.close, pan: .26),
      );
    }
    final completed = run.terminal && !map.helpOpen;
    if (completed &&
        run.phase == Phase.won &&
        run.mission.to == destinationStation &&
        widget.leg != null &&
        widget.onContinue != null) {
      return CampaignFinale(
        legs: widget.leg! + 1,
        hull: run.trainHull,
        terminal: run.integrity,
        elapsed: _clock(run.elapsed),
        intercepted: run.destroyed,
        disabled: run.drivesDisabled,
        onViewRoute: widget.onContinue!,
        onMainMenu: widget.onMenu,
        saveWarning: widget.saveWarning,
      );
    }
    final title = map.helpOpen
        ? 'Field controls'
        : completed
        ? _resultTitle()
        : 'Dispatch paused';
    return ConsoleOverlay(
      scaleDesktopPanel: !completed,
      label: completed
          ? run.phase == Phase.won
                ? (_tutorial == null ? 'OPERATION CLEARED' : 'FIELD TUTORIAL')
                : 'OPERATION FAILED'
          : run.mission.name.toUpperCase(),
      title: title,
      body: map.helpOpen
          ? _fieldGuide()
          : completed
          ? _missionReport()
          : _pauseOrders(),
      actions: map.helpOpen
          ? [
              CommandButton(
                'Back to pause',
                primary: true,
                onPressed: () =>
                    _act(() => map.helpOpen = false, sound: ConsoleSound.close),
              ),
            ]
          : completed
          ? _missionReportActions()
          : const [],
    );
  }

  String _resultTitle() => run.phase == Phase.won
      ? _tutorial != null
            ? 'Tutorial complete'
            : widget.leg == null
            ? 'Evacuation complete'
            : run.mission.to == destinationStation
            ? 'Relay core delivered'
            : '${run.mission.to} reached'
      : run.trainHull == 0
      ? 'Train disabled'
      : 'Terminal overrun';

  Widget _pauseOrders() {
    final viewport = MediaQuery.sizeOf(context);
    final desktop = viewport.width >= 920 && viewport.height >= 540;
    final scale = desktop ? desktopMenuScale(viewport) : 1.0;
    final controls = CommandButton(
      'Controls',
      icon: _nativeMobile
          ? Icons.help_outline_rounded
          : Icons.keyboard_outlined,
      onPressed: () =>
          _act(() => map.helpOpen = true, sound: ConsoleSound.open),
      height: 44 * scale,
      labelSize: 14 * scale,
    );
    final mute = CommandButton(
      audio.muted ? 'Unmute' : 'Mute',
      icon: audio.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
      onPressed: () => _act(() => audio.toggleMute(pan: .26)),
      height: 44 * scale,
      labelSize: 14 * scale,
    );
    final restart = CommandButton(
      'Restart',
      icon: Icons.replay_rounded,
      onPressed: () => _act(
        () {
          abortPrompt = true;
          map.helpOpen = true;
        },
        sound: ConsoleSound.hold,
        pan: .26,
      ),
      height: 44 * scale,
      labelSize: 14 * scale,
    );
    final home = CommandButton(
      widget.onSkipTutorial == null ? 'Return to main menu' : 'Skip tutorial',
      onPressed: widget.onSkipTutorial ?? widget.onMenu,
      quiet: true,
      height: 44 * scale,
      labelSize: 14 * scale,
    );
    final resume = CommandButton(
      'Resume',
      icon: Icons.play_arrow_rounded,
      hint: _nativeMobile ? '' : 'ESC',
      primary: true,
      height: 47 * scale,
      labelSize: 16 * scale,
      onPressed: () =>
          _act(() => run.paused = false, sound: ConsoleSound.resume, pan: .26),
    );
    return Column(
      crossAxisAlignment: desktop
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        Text(
          '${_clock(run.elapsed)} elapsed  ·  ${run.trainHull}% train hull',
          style: TextStyle(color: consoleMuted, fontSize: 15 * scale),
        ),
        SizedBox(height: 16 * scale),
        resume,
        SizedBox(height: 8 * scale),
        if (desktop) ...[
          Row(
            children: [
              Expanded(child: controls),
              SizedBox(width: 8 * scale),
              Expanded(child: mute),
            ],
          ),
          SizedBox(height: 8 * scale),
          const Divider(height: 1, color: Color(0xff2c2926)),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 8 * scale, children: [restart, home]),
          ),
        ] else
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [controls, mute, restart, home],
          ),
      ],
    );
  }

  Widget _fieldGuide() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Keep the train and terminal intact. Interceptors hunt the train. Lit raid markers show where the next column enters.',
        style: const TextStyle(color: consoleMuted, fontSize: 15, height: 1.28),
      ),
      const SizedBox(height: 14),
      const ConsoleLabel('GUNS & POWER', color: consoleAccent),
      const SizedBox(height: 5),
      _HelpRow(
        _nativeMobile ? 'Build' : '1–8',
        _nativeMobile
            ? 'Choose a gun, select a pad, then tap Build.'
            : 'Choose a gun, then click an empty pad to build.',
      ),
      _HelpRow(
        _nativeMobile ? 'Aim' : 'X / U',
        _nativeMobile
            ? 'Tap a contact to prioritize it. Select a gun to upgrade or recover it.'
            : 'Switch precision weapons between Hull and Drive aim or upgrade the selected gun. Click a contact to prioritize it.',
      ),
      _HelpRow(
        _nativeMobile ? 'Power' : 'D / C',
        'Drive moves the train faster. Weapons powers Rail Lances, Arc Projectors and Rocket Batteries.',
      ),
      if (run.facilityLabel != null)
        _HelpRow(
          _nativeMobile ? 'Facility' : 'G',
          'Use the marked facility when its action becomes available.',
        ),
      if (run.mission.bypass != null)
        _HelpRow(
          _nativeMobile ? 'Route' : 'R',
          'Change tracks before the train reaches the switch.',
        ),
      const SizedBox(height: 9),
      const ConsoleLabel('CHART & TIME', color: consoleAccent),
      const SizedBox(height: 5),
      _HelpRow(
        _nativeMobile ? 'Map' : '0 / F',
        'Fit the full chart or return to the train.',
      ),
      if (_nativeMobile)
        const _HelpRow('Pan', 'Drag to pan. Pinch to zoom.')
      else ...[
        const _HelpRow('Q / E', 'Zoom out / in. Hold to keep zooming.'),
        const _HelpRow(
          'Pan / Zoom',
          'Trackpad: slide to pan and pinch to zoom. Mouse: drag and scroll.',
        ),
      ],
      if (_nativeMobile)
        const _HelpRow(
          'Raid alerts',
          'Tap to fly to the fight. Return restores your previous view.',
        )
      else
        const _HelpRow('Esc', 'Pause the operation.'),
      _HelpRow(
        _nativeMobile ? 'Speed' : 'T',
        'Cycle 1×, 2× and 3× during play.',
      ),
    ],
  );

  Widget _missionReport() {
    final won = run.phase == Phase.won;
    final summary = won
        ? _tutorial != null
              ? 'Opening batteries held. The route to Switchyard is ready.'
              : widget.leg == null
              ? '$passengers passengers reached safety.'
              : run.mission.to == destinationStation
              ? 'The replacement relay core reached Aster Station.'
              : 'The train secured ${run.mission.to}.'
        : run.trainHull == 0
        ? 'The train lost its remaining hull.'
        : 'Hostile units breached ${run.mission.to}.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          summary,
          style: const TextStyle(color: consoleMuted, fontSize: 16),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: ConsoleReading(
                'TRAIN HULL',
                '${run.trainHull}%',
                progress: run.trainHull / maxTrainHull,
                color: _hullInk(run.trainHull),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ConsoleReading(
                'TERMINAL',
                '${run.integrity}%',
                progress: run.integrity / maxGate,
                color: run.integrity == 0 ? consoleDanger : consoleText,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: ConsoleReading('ELAPSED', _clock(run.elapsed))),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          '${run.destroyed} contacts intercepted  ·  ${run.drivesDisabled} drives disabled',
          style: const TextStyle(color: consoleMuted, fontSize: 13),
        ),
        if (widget.saveWarning case final warning?) ...[
          const SizedBox(height: 6),
          Text(warning, style: const TextStyle(color: consoleWarning)),
        ],
      ],
    );
  }

  List<Widget> _missionReportActions() {
    if (_tutorial != null) {
      final won = run.phase == Phase.won;
      return [
        if (won)
          CommandButton(
            'Continue to Campaign',
            primary: true,
            onPressed: widget.onContinue ?? widget.onMenu,
          ),
        CommandButton(
          won ? 'Replay tutorial' : 'Restart tutorial',
          icon: Icons.replay_rounded,
          primary: !won,
          onPressed: () => _act(_reset, sound: ConsoleSound.close),
        ),
        CommandButton(
          'Return to main menu',
          quiet: true,
          onPressed: widget.onMenu,
        ),
      ];
    }

    final continuing = run.phase == Phase.won && widget.leg != null;
    return [
      if (continuing)
        CommandButton(
          'Campaign',
          icon: Icons.east_rounded,
          primary: true,
          onPressed: widget.onContinue ?? widget.onMenu,
        )
      else
        CommandButton(
          'Run again',
          icon: Icons.replay_rounded,
          primary: true,
          onPressed: () => _act(_reset, sound: ConsoleSound.close, pan: .26),
        ),
      if (!continuing || widget.onContinue != null)
        CommandButton(
          'Return to main menu',
          onPressed: widget.onMenu,
          quiet: true,
        ),
    ];
  }
}

const _miniSize = Size(180, 95);

String _clock(double seconds) {
  final whole = seconds.ceil().clamp(0, 5999);
  return '${(whole ~/ 60).toString().padLeft(2, '0')}:${(whole % 60).toString().padLeft(2, '0')}';
}

class _Key extends StatelessWidget {
  const _Key(
    this.label, {
    this.hint = '',
    this.selected = false,
    this.solid = false,
    required this.onTap,
  });
  final String label, hint;
  final bool selected, solid;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => CommandButton(
    label,
    onPressed: onTap,
    hint: hint,
    selected: selected,
    primary: solid,
    height: 41,
  );
}

class _OrderLink extends StatelessWidget {
  const _OrderLink(
    this.title,
    this.shortcut, {
    this.selected = false,
    this.highlighted = false,
    required this.onTap,
  });

  final String title, shortcut;
  final bool selected, highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => CommandButton(
    title,
    hint: shortcut,
    selected: selected,
    primary: highlighted,
    onPressed: onTap,
    height: 36,
  );
}

class _WeaponSlot extends StatelessWidget {
  const _WeaponSlot({
    required this.gun,
    required this.selected,
    required this.showName,
    required this.highlighted,
    required this.onTap,
  });
  final Gun gun;
  final bool selected, showName, highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tint = selected ? consoleAccent : consoleMuted;
    final control = Tooltip(
      message: '${gun.label} · ${gun.cost} salvage',
      child: Semantics(
        selected: selected,
        label: gun.label,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: tint,
            backgroundColor: Colors.transparent,
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          ).copyWith(overlayColor: consoleControlOverlay),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CustomPaint(
                    size: const Size(25, 14),
                    painter: _GunGlyph(gun, tint),
                  ),
                  const SizedBox(width: 4),
                  ConsoleLabel('${gun.index + 1}', color: tint, size: 9),
                ],
              ),
              if (showName) ...[
                const SizedBox(height: 3),
                SizedBox(
                  height: 14,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      gun.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: tint,
                        fontFamily: consoleUiFont,
                        fontSize: 11,
                        decoration: selected ? TextDecoration.underline : null,
                        decorationThickness: selected
                            ? consoleSelectionUnderline
                            : null,
                      ),
                    ),
                  ),
                ),
              ],
              ConsoleLabel(
                '${gun.cost}',
                color: tint,
                size: 9,
                underlined: selected && !showName,
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TutorialControlOutline(active: highlighted, child: control),
    );
  }
}

class _GunGlyph extends CustomPainter {
  const _GunGlyph(this.gun, this.color);

  final Gun gun;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width * .38, size.height / 2);
    canvas.scale(.48);
    drawGunMark(canvas, gun, color);
  }

  @override
  bool shouldRepaint(_GunGlyph old) => old.gun != gun || old.color != color;
}

const _hullCriticalInk = Color(0xffff625e);

Color _hullInk(int hull) => switch (hullCondition(hull)) {
  HullCondition.sound => const Color(0xff86d79f),
  HullCondition.damaged => const Color(0xffffcc68),
  HullCondition.critical => _hullCriticalInk,
};

class _HullWarningFrame extends CustomPainter {
  const _HullWarningFrame({
    required this.critical,
    required this.hit,
    required this.time,
    required this.reducedMotion,
  });

  final bool critical, reducedMotion;
  final double hit, time;

  @override
  void paint(Canvas canvas, Size size) {
    final pulse = reducedMotion
        ? .55
        : .5 + .5 * math.cos(time * (2 * math.pi) / 1.45);
    final strength = math.max(critical ? .14 + pulse * .12 : 0.0, hit * .28);
    final depth = math.min(66.0, size.shortestSide * .17);
    if (depth <= 0) return;
    final paint = Paint();
    for (final (from, to, bounds) in [
      (Offset.zero, Offset(0, depth), Rect.fromLTWH(0, 0, size.width, depth)),
      (
        Offset(0, size.height),
        Offset(0, size.height - depth),
        Rect.fromLTWH(0, size.height - depth, size.width, depth),
      ),
      (Offset.zero, Offset(depth, 0), Rect.fromLTWH(0, 0, depth, size.height)),
      (
        Offset(size.width, 0),
        Offset(size.width - depth, 0),
        Rect.fromLTWH(size.width - depth, 0, depth, size.height),
      ),
    ]) {
      paint.shader = ui.Gradient.linear(from, to, [
        _hullCriticalInk.withValues(alpha: strength),
        _hullCriticalInk.withValues(alpha: 0),
      ]);
      canvas.drawRect(bounds, paint);
    }
    canvas.drawRect(
      (Offset.zero & size).deflate(1),
      Paint()
        ..color = _hullCriticalInk.withValues(alpha: strength * 2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_HullWarningFrame old) =>
      critical != old.critical ||
      hit != old.hit ||
      reducedMotion != old.reducedMotion ||
      !reducedMotion && critical && time != old.time;
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, this.onTap, {this.shortcut});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final keyHint = shortcut;
    final glyph = Icon(icon, size: 18, semanticLabel: label);
    final button = IconButton(
      icon: keyHint == null
          ? glyph
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  glyph,
                  const SizedBox(width: 2),
                  Text(
                    '($keyHint)',
                    style: TextStyle(
                      fontSize: 11,
                      color: onTap == null
                          ? Theme.of(context).disabledColor
                          : consoleText,
                    ),
                  ),
                ],
              ),
            ),
      tooltip: keyHint == null ? label : null,
      onPressed: onTap,
      color: consoleText,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(32, 33),
        fixedSize: Size(keyHint == null ? 36 : 56, 38),
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const RoundedRectangleBorder(),
      ),
    );

    if (keyHint == null) return button;
    return Tooltip(
      message: '$label ($keyHint). Hold $keyHint to keep zooming.',
      child: button,
    );
  }
}

class _MapText extends StatelessWidget {
  const _MapText(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) =>
      CommandButton(label, onPressed: onTap, quiet: true, height: 37);
}

class _InspectionPainter extends CustomPainter {
  const _InspectionPainter(
    this.model, {
    required this.yaw,
    this.tint = white,
    this.driveOut = false,
    this.jamOut = false,
  });

  final MachineProjection model;
  final double yaw;
  final Color tint;
  final bool driveOut, jamOut;

  @override
  void paint(Canvas canvas, Size size) {
    model.render(
      canvas,
      size,
      yaw: yaw,
      driveOut: driveOut,
      hit: false,
      jamOut: jamOut,
      tint: tint,
    );
  }

  @override
  bool shouldRepaint(_InspectionPainter old) =>
      old.model != model ||
      old.yaw != yaw ||
      old.tint != tint ||
      old.driveOut != driveOut ||
      old.jamOut != jamOut;
}

class _ContactReadout extends CustomPainter {
  const _ContactReadout(this.type, this.ink);

  final Contact type;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final width = math.min(size.width * .68, size.height);
    final field = Rect.fromCenter(
      center: center,
      width: width,
      height: width * .76,
    );
    final trace = Paint()
      ..color = consoleTrack
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawOval(field, trace);
    canvas.drawLine(
      field.centerLeft - const Offset(9, 0),
      field.centerLeft,
      trace,
    );
    canvas.drawLine(
      field.centerRight,
      field.centerRight + const Offset(9, 0),
      trace,
    );
    canvas.translate(center.dx, center.dy);
    canvas.scale(width / 42);
    drawRadarContact(canvas, type, ink);
  }

  @override
  bool shouldRepaint(_ContactReadout old) => old.type != type || old.ink != ink;
}

class _MiniMap extends CustomPainter {
  _MiniMap(this.map);
  final ConsoleMap map;
  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = const Color(0x9e000000));
    canvas.save();
    canvas.clipRect(area);
    canvas.scale(size.width / map.field.width, size.height / map.field.height);
    canvas.translate(-map.field.left, -map.field.top);
    for (final path in map.run.mission.approaches) {
      canvas.drawPath(
        Path()..addPolygon(path.points, false),
        Paint()
          ..color = const Color(0xff8f4238)
          ..strokeWidth = 8
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.drawPath(
      map.run.track.alignment(),
      Paint()
        ..color = const Color(0xff74777a)
        ..strokeWidth = 8
        ..style = PaintingStyle.stroke,
    );
    for (final unit in map.run.contacts) {
      canvas.drawCircle(unit.at, 13, Paint()..color = red);
    }
    if (map.run.visibleTrainMarker case final marker?) {
      canvas.drawCircle(marker, 15, Paint()..color = white);
    }
    canvas.drawRect(
      map.visibleField.deflate(5),
      Paint()
        ..color = white
        ..strokeWidth = 7
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniMap oldDelegate) => true;
}

class _HelpRow extends StatelessWidget {
  const _HelpRow(this.keyName, this.label);
  final String keyName, label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 78,
          child: ConsoleLabel(
            keyName,
            color: consoleAccent,
            size: 10,
            maxLines: 2,
          ),
        ),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: consoleText,
              fontSize: 13,
              height: 1.28,
            ),
          ),
        ),
      ],
    ),
  );
}
