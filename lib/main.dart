import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'campaign_front.dart';
import 'campaign_progress.dart';
import 'console_map.dart';
import 'contact_projection.dart';
import 'display_scale.dart';
import 'operation.dart';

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
  runApp(IronMeridian(initialProgress: saved, prefs: prefs));
}

bool get _nativeMobile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

const _campaignKey = 'iron_meridian.campaign.v1';

class IronMeridian extends StatelessWidget {
  const IronMeridian({
    super.key,
    required this.initialProgress,
    required this.prefs,
  });
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Iron Meridian',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Barlow')
          .copyWith(
            scaffoldBackgroundColor: voidColor,
            colorScheme: const ColorScheme.dark(
              primary: white,
              surface: inset,
              onSurface: white,
            ),
          ),
      home: _Journey(initialProgress, prefs),
    );
  }
}

class _Journey extends StatefulWidget {
  const _Journey(this.initialProgress, this.prefs);
  final CampaignProgress? initialProgress;
  final SharedPreferencesAsync prefs;

  @override
  State<_Journey> createState() => _JourneyState();
}

class _JourneyState extends State<_Journey> {
  late CampaignProgress? saved = widget.initialProgress;
  CampaignProgress? current;
  bool atlasOpen = false;
  Mission? replay;
  bool training = false;
  bool playing = false;
  String? saveWarning;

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
    training = false;
    playing = false;
    atlasOpen = false;
    replay = null;
    current = null;
  });

  void _openAtlas() => setState(() {
    current = null;
    replay = null;
    playing = false;
    atlasOpen = true;
  });

  @override
  Widget build(BuildContext context) {
    if (training || playing) {
      final active = current;
      final practice = replay;
      return DispatchScreen(
        key: ValueKey(
          training ? 'training' : practice?.id ?? active!.mission.id,
        ),
        createRun: training
            ? Operation.new
            : practice == null
            ? active!.open
            : () => Operation(mission: practice),
        leg: training ? null : active?.leg ?? 0,
        onMenu: practice != null ? _openAtlas : _menu,
        saveWarning: saveWarning,
        onCleared: active == null || practice != null
            ? null
            : (result) {
                setState(() => _save(active.finish(result)));
              },
        onContinue: active == null || practice != null ? null : _openAtlas,
      );
    }
    if (atlasOpen) {
      return CampaignAtlas(
        progress: saved ?? initialCampaign,
        onBack: _menu,
        onDeploy: (mission) => setState(() {
          current = (saved ?? initialCampaign).choose(mission);
          _save(current!);
          playing = true;
        }),
        onReplay: (mission) => setState(() {
          replay = mission;
          playing = true;
        }),
        onRepair: () =>
            setState(() => _save((saved ?? initialCampaign).repair())),
        onRestart: () => setState(() => _save(initialCampaign)),
      );
    }
    return CampaignFront(
      progress: saved,
      onPlan: _openAtlas,
      onTraining: () => setState(() => training = true),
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
    this.saveWarning,
  });

  final Operation Function() createRun;
  final VoidCallback onMenu;
  final int? leg;
  final ValueChanged<Operation>? onCleared;
  final VoidCallback? onContinue;
  final String? saveWarning;

  @override
  State<DispatchScreen> createState() => _DispatchScreenState();
}

class _DispatchScreenState extends State<DispatchScreen>
    with WidgetsBindingObserver {
  final focus = FocusNode();
  final audio = DispatchAudio();
  late final ConsoleMap map;
  late final Widget battlefield;
  bool abortPrompt = false;
  bool _reportedWin = false;
  double _gunPreviewUntil = 0;
  static final _gunModels = {
    for (final gun in Gun.values) gun: MachineProjection.gun(gun),
  };
  static final _contactModels = {
    for (final kind in Contact.values) kind: MachineProjection.contact(kind),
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    map = ConsoleMap(
      _frame,
      createRun: widget.createRun,
      compact: _nativeMobile,
    );
    battlefield = GameWidget(game: map, autofocus: false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _trackpad = null;
      map.stopPanGlide();
      _cancelPointer();
      if (run.phase == Phase.running) setState(() => run.paused = true);
      audio.motor(0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    focus.dispose();
    unawaited(audio.dispose());
    super.dispose();
  }

  void _frame() {
    if (!mounted) return;
    for (final event in run.audioEvents) {
      audio.play(event.cue);
    }
    run.audioEvents.clear();
    if (!_reportedWin && run.phase == Phase.won) {
      _reportedWin = true;
      widget.onCleared?.call(run);
    }
    audio.motor(
      run.phase == Phase.running && !run.paused && !map.helpOpen
          ? run.speed / run.driveLimit
          : 0,
    );
    setState(() {});
  }

  void _act(VoidCallback action) {
    map.stopPanGlide();
    focus.requestFocus();
    unawaited(audio.prepare());
    setState(action);
  }

  void _reset() {
    map.helpOpen = false;
    abortPrompt = false;
    map.reset();
    _reportedWin = false;
    _gunPreviewUntil = 0;
    _cancelPointer();
    _trackpad = null;
  }

  void _inspect(Offset pos, {bool touch = false}) {
    if (!map.isLoaded || map.magnification <= 0 || run.terminal || run.paused) {
      return;
    }
    final at = map.toWorld(pos);
    if (!map.field.contains(at)) return;
    if (!touch && map.focusSectorAt(at)) {
      _camera(() {});
      return;
    }
    if (run.mission.switchPoint case final point?
        when (at - point).distance < math.max(25, 13 / map.magnification)) {
      _act(run.throwSwitch);
      return;
    }
    if ((run.mission.facilityPoint ?? run.mission.sluice) case final point?
        when (at - point).distance <
            math.max(30, (touch ? 21 : 12) / map.magnification)) {
      _act(run.useFacility);
      return;
    }
    Bogey? closest;
    var best = double.infinity;
    for (final enemy in run.contacts) {
      if (!enemy.alive) continue;
      final range = (enemy.at - at).distanceSquared;
      final hitRadius = math.max(
        enemy.type.radius + 10,
        (touch ? 22 : 12) / map.magnification,
      );
      if (range >= best || range > hitRadius * hitRadius) continue;
      best = range;
      closest = enemy;
    }
    final pad = map.padAt(at, touch: touch);
    // Prefer the closer symbol where ships and emplacements are adjacent.
    if (closest != null &&
        (pad == null || (run.mission.pads[pad] - at).distanceSquared >= best)) {
      _act(() {
        run.designate(closest);
        map.selectedPad = null;
      });
      return;
    }
    if (pad != null) {
      _act(() {
        map.selectedPad = pad;
        _gunPreviewUntil = 0;
        if (run.priority != null) run.designate(run.priority);
        if (!touch && !run.towers.containsKey(pad)) {
          run.place(pad, map.buildGun);
        }
      });
    } else {
      setState(() {
        map.selectedPad = null;
        if (run.priority != null) run.designate(run.priority);
      });
    }
  }

  void _hover(Offset? pos) {
    if (!map.isLoaded || map.magnification <= 0) return;
    map.hoverPad = pos == null || run.terminal || run.paused
        ? null
        : map.padAt(map.toWorld(pos));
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
    map.stopPanGlide();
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
    map.stopPanGlide();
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
    map.stopPanGlide();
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
      map.stopPanGlide();
      map.hoverPad = null;
      if (wheel.kind == PointerDeviceKind.trackpad &&
          !HardwareKeyboard.instance.isControlPressed) {
        map.pan(-wheel.scrollDelta);
      } else {
        map.zoomAt(math.exp(-wheel.scrollDelta.dy / 480), wheel.localPosition);
      }
    });
  }

  void _camera(VoidCallback update) {
    if (!map.isLoaded) return;
    map.stopPanGlide();
    focus.requestFocus();
    setState(() {
      update();
      map.hoverPad = null;
    });
  }

  void _zoom(double ratio) =>
      _camera(() => map.zoomAt(ratio, map.viewportCenter));

  void _swapAim() =>
      run.railOrder = run.railOrder == Order.hull ? Order.drive : Order.hull;

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _act(() {
        if (map.helpOpen) {
          map.helpOpen = false;
          abortPrompt = false;
        } else if (!run.terminal) {
          run.paused = !run.paused;
        }
      });
    } else if (map.helpOpen || run.terminal) {
      return KeyEventResult.ignored;
    } else if (_gunKeys.contains(key)) {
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
      _act(_swapAim);
    } else if (key == LogicalKeyboardKey.keyG) {
      _act(run.useFacility);
    } else if (key == LogicalKeyboardKey.keyR) {
      _act(run.throwSwitch);
    } else if (key == LogicalKeyboardKey.keyF) {
      _camera(() => map.focusAt(run.train.$1));
    } else if (_sectorKeys.contains(key) &&
        _sectorKeys.indexOf(key) < run.mission.sectors.length) {
      _camera(
        () => map.focusAt(run.mission.sectors[_sectorKeys.indexOf(key)].$2),
      );
    } else if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.home) {
      _camera(map.overview);
    } else if (key == LogicalKeyboardKey.equal) {
      _zoom(1.27);
    } else if (key == LogicalKeyboardKey.minus) {
      _zoom(.79);
    } else if (key == LogicalKeyboardKey.keyT) {
      _act(() => map.fast = !map.fast);
    } else if (key == LogicalKeyboardKey.keyM) {
      _act(() => audio.muted = !audio.muted);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  static const _sectorKeys = [
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
  ];

  static const _gunKeys = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
  ];

  void _selectGun(Gun gun) => _act(() {
    map.buildGun = gun;
    if (run.priority != null) run.designate(run.priority);
    _gunPreviewUntil = map.clock + 3.5;
  });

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
        if (_nativeMobile)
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
      ],
    );
  }

  Widget _touchInstruments(Size size) {
    if (map.helpOpen || run.paused || run.terminal) return _overlay();
    final pad = map.selectedPad;
    final tower = run.towers[pad];
    final selected = run.priority;
    final action = run.facilityLabel;
    final land = size.width >= 620;
    final showInspection =
        selected != null || tower != null || map.clock < _gunPreviewUntil;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 8,
          right: 8,
          top: 2,
          child: Row(
            children: [
              Expanded(
                child: IgnorePointer(
                  child: Text(
                    '${run.trainHull}% train   ·   ${run.integrity}% terminal',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              _touchControl('−', () => _zoom(.79), label: 'Zoom out'),
              _touchControl('+', () => _zoom(1.27), label: 'Zoom in'),
              _touchControl('Map', () => _camera(map.overview)),
              _touchControl(
                'Train',
                () => _camera(() => map.focusAt(run.train.$1)),
              ),
              _touchControl('Pause', () => _act(() => run.paused = true)),
            ],
          ),
        ),
        Positioned(
          left: 9,
          right: 10,
          top: 47,
          child: IgnorePointer(
            child: Text(
              _missionStatus(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: amber),
            ),
          ),
        ),
        if (showInspection)
          Positioned(
            top: 72,
            right: 10,
            child: IgnorePointer(child: _touchInspection(selected)),
          ),
        if (_offscreenThreat() case final threat? when map.zoom > 1)
          _contactBearing(threat.$1, threat.$2, false, size.height * .78),
        Positioned(
          left: 6,
          right: 6,
          bottom: 2,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pad != null)
                DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xb2000000), Color(0xda000000)],
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tower == null
                              ? 'Pad ${pad + 1} · ${map.buildGun.label}'
                              : '${tower.kind.label} Mk ${tower.level} · ${tower.hull} hull',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: amber, fontSize: 13),
                        ),
                      ),
                      if (tower == null)
                        _touchControl(
                          'Build · ${map.buildGun.cost}',
                          () => _act(() => run.place(pad, map.buildGun)),
                          active: true,
                        )
                      else if (tower.assembling || tower.recovering)
                        Text(
                          tower.assembling
                              ? 'Setup ${tower.setupRemaining.ceil()}s'
                              : 'Recovering ${tower.recoveryRemaining.ceil()}s',
                          style: const TextStyle(color: dim),
                        )
                      else ...[
                        if (tower.upgradeCost case final cost?)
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
                        () => _act(() => map.selectedPad = null),
                        label: 'Deselect pad',
                      ),
                    ],
                  ),
                ),
              if (land)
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
      ],
    );
  }

  Widget _touchInspection(Bogey? unit) {
    final gun = map.clock < _gunPreviewUntil
        ? map.buildGun
        : run.towers[map.selectedPad]?.kind ?? map.buildGun;
    final model = unit == null ? _gunModels[gun]! : _contactModels[unit.type]!;
    final frozen = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: 140,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: const Color(0xc0000000),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
              child: Text(
                unit == null
                    ? gun.label
                    : '${unit.type.label} · ${unit.hp.ceil()} hull',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: white, fontSize: 12),
              ),
            ),
          ),
          RepaintBoundary(
            child: SizedBox(
              height: 78,
              child: CustomPaint(
                key: const ValueKey('touch-inspection-model'),
                painter: _InspectionPainter(
                  model,
                  yaw: -.52 + (frozen ? 0 : math.sin(map.clock * .68) * .22),
                  hit: (unit?.flash ?? 0) > 0,
                  driveOut: unit?.disabled ?? false,
                  jamOut: (unit?.suppressed ?? 0) > 0,
                ),
              ),
            ),
          ),
          if (unit != null)
            ColoredBox(
              color: const Color(0xc0000000),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
                child: Text(
                  unit.fieldNote,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: dim, fontSize: 11),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _touchGuns() => Row(
    children: [
      for (final gun in Gun.values)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 3),
            child: _touchControl(
              switch (gun) {
                Gun.repeater => 'Repeater',
                Gun.lance => 'Lance',
                Gun.mortar => 'Mortar',
                Gun.arc => 'Arc',
              },
              () => _selectGun(gun),
              label: '${gun.label}, ${gun.cost} salvage',
              active: map.buildGun == gun,
              model: RepaintBoundary(
                child: CustomPaint(
                  key: ValueKey('touch-weapon-model-${gun.name}'),
                  size: const Size(59, 37),
                  painter: _WeaponModel(
                    _gunModels[gun]!,
                    map.buildGun == gun ? amber : white,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  List<Widget> _touchOrders(String? facility) => [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        '${run.salvage}',
        semanticsLabel: '${run.salvage} salvage',
        style: const TextStyle(
          color: amber,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    if (run.phase == Phase.staging)
      _touchControl('Dispatch', () => _act(run.dispatch), active: true)
    else if (!run.docked) ...[
      _touchControl(
        'Drive',
        () => _act(() => run.transfer(Power.drive)),
        active: !run.weaponsOnline,
      ),
      _touchControl(
        'Weapons',
        () => _act(() => run.transfer(Power.guns)),
        active: run.weaponsOnline,
      ),
    ],
    if (run.canSwitch)
      _touchControl(
        run.bypass ? 'Bypass' : 'Direct',
        () => _act(run.throwSwitch),
      ),
    if (run.towers.values.any((tower) => tower.kind == Gun.lance))
      _touchControl(
        run.railOrder == Order.drive ? 'Aim Drive' : 'Aim Hull',
        () => _act(_swapAim),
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
    VoidCallback tap, {
    bool active = false,
    String? label,
    Widget? model,
  }) {
    final caption = Text(
      text,
      semanticsLabel: label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    return TextButton(
      onPressed: tap,
      style: TextButton.styleFrom(
        foregroundColor: active ? amber : white,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        shape: const RoundedRectangleBorder(),
        backgroundColor: active
            ? const Color(0x32ffc56f)
            : model != null
            ? const Color(0x60000000)
            : const Color(0xa6000000),
      ),
      child: model == null
          ? caption
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(child: model),
                caption,
              ],
            ),
    );
  }

  Widget _fieldInstruments(Size size) {
    final panelOpen = map.helpOpen || run.paused || run.terminal;
    final wide = size.width >= 970;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(child: CustomPaint(painter: _ScopeReticle())),
          Positioned(
            top: 17,
            left: wide ? 28 : 10,
            child: IgnorePointer(child: _waveReadout()),
          ),
          if (!panelOpen)
            Positioned(
              top: 12,
              right: wide ? 21 : 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MapTool(
                    Icons.remove_rounded,
                    'Zoom out',
                    map.zoom > 1 ? () => _zoom(.79) : null,
                  ),
                  _MapTool(
                    Icons.add_rounded,
                    'Zoom in',
                    map.zoom < map.maxZoom ? () => _zoom(1.27) : null,
                  ),
                  _MapText(
                    map.zoom == 1
                        ? 'Overview'
                        : '${map.zoom.toStringAsFixed(1)}×  Overview',
                    () => _camera(map.overview),
                  ),
                  const SizedBox(width: 10),
                  _Tool(
                    Icons.pause,
                    'Field menu',
                    () => _act(() => run.paused = true),
                  ),
                ],
              ),
            ),
          if (wide &&
              !panelOpen &&
              (run.priority != null ||
                  run.phase == Phase.staging ||
                  map.clock < _gunPreviewUntil))
            Positioned(
              right: 27,
              top: 61,
              child: IgnorePointer(child: _inspection()),
            ),
          if (!panelOpen) ...[
            Positioned(
              bottom: 18,
              left: wide ? 28 : 10,
              child: _emplacements(wide),
            ),
            Positioned(
              bottom: 18,
              right: wide ? 28 : 10,
              child: _trainControls(wide),
            ),
          ],
          if (!panelOpen && map.zoom > 1.06 && wide)
            Positioned(
              right: 28,
              bottom: 130,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (event) {
                  final at = event.localPosition;
                  _camera(
                    () => map.recenter(
                      Offset(
                        map.field.left +
                            at.dx / _miniSize.width * map.field.width,
                        map.field.top +
                            at.dy / _miniSize.height * map.field.height,
                      ),
                    ),
                  );
                },
                child: CustomPaint(size: _miniSize, painter: _MiniMap(map)),
              ),
            ),
          if (!panelOpen && widget.leg != null) ...[
            Positioned(
              bottom: wide ? 18 : 116,
              left: wide ? 260 : 10,
              right: wide ? 265 : 10,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: _sectorControls(),
              ),
            ),
            if (_offscreenThreat() case final threat? when map.zoom > 1)
              _contactBearing(threat.$1, threat.$2, wide, size.height),
          ],
          if (panelOpen) _overlay(),
        ],
      ),
    );
  }

  Widget _contactBearing(
    Offset threat,
    String label,
    bool wide,
    double height,
  ) {
    final direction = threat - map.cameraCenter;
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
          foregroundColor: red,
          backgroundColor: const Color(0xcb000000),
          padding: const EdgeInsets.fromLTRB(5, 6, 8, 6),
          shape: const RoundedRectangleBorder(),
        ),
        onPressed: () => _camera(() => map.focusAt(threat)),
        icon: Transform.rotate(
          angle: heading,
          child: const Icon(Icons.east, size: 14),
        ),
        label: _Mark(label, color: red, size: 10),
      ),
    );
  }

  (Offset, String)? _offscreenThreat() {
    if (!map.isLoaded) return null;
    final visible = map.visibleField;
    for (final unit in run.contacts) {
      if (unit.demolitionTarget case final target?
          when unit.alive && !visible.contains(target.at)) {
        return (target.at, 'GUN TARGETED');
      }
    }
    if (run.loadingOpensIn case final time?) {
      final at = run.loadingEntrance!.at;
      if (!visible.contains(at)) return (at, 'REAR RAID IN ${time.ceil()}S');
    }
    if (run.reserveOpensIn case final time?) {
      final at = run.reserveEntrance!.at;
      if (!visible.contains(at)) return (at, 'RESERVE IN ${time.ceil()}S');
    }
    if (run.rearOpensIn case final time?) {
      final at = run.rearEntrance!.at;
      if (!visible.contains(at)) {
        return (at, 'REAR COLUMN ${run.rearRemaining} · ${time.ceil()}S');
      }
    }
    for (final unit in run.contacts) {
      if (unit.alive && !visible.contains(unit.at)) {
        return (
          unit.at,
          run.huntsTrain(unit) ? 'TRAIN HUNTER' : 'TERMINAL ATTACKER',
        );
      }
    }
    if (run.raidOpensIn case final time? when time > 0) {
      final index = run.raidIndex!;
      final lane = run.mission.waves[index].contacts.first.$2;
      final at = run.mission.raidEntrances[index][lane]!.at;
      if (!visible.contains(at)) return (at, 'RAID IN ${time.ceil()}S');
    }
    return null;
  }

  String _missionStatus() {
    if (run.trainHitFor > 0) return 'Train hit · ${run.trainHull}% hull';
    if (run.phase == Phase.staging) {
      return 'Place guns on the marked + positions.';
    }
    if (run.loadingOpensIn case final seconds?) {
      return 'Loading supplies · rear raid in ${seconds.ceil()}s';
    }
    if (run.loadingRemaining > 0) {
      return 'Loading supplies · ${run.loadingRemaining.ceil()}s';
    }
    if (run.contacts.any((unit) => unit.demolitionTarget != null)) {
      return 'Demolition targeting a gun';
    }
    if (run.raidOpensIn case final seconds? when seconds > 0) {
      return 'Raid opens in ${seconds.ceil()}s · ${run.waveName.toLowerCase()}';
    }
    if (run.rearOpensIn case final time?) {
      return 'Rear column · ${run.rearRemaining} incoming · ${time.ceil()}s';
    }
    if (run.reserveOpensIn case final time?) {
      return 'Pursuit reserve in ${time.ceil()}s · keep moving';
    }
    if (run.contacts.any(run.huntsTrain)) {
      return 'Interceptors are hunting the train';
    }
    if (run.contacts.isNotEmpty) {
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
          ? 'Clear track · Drive [D] advances faster'
          : 'Clear track · next raid in about ${seconds}s';
    }
    if (run.nextWave case final whenReady? when !run.mission.usesSectorRaids) {
      final wait = math.max(0, whenReady - run.elapsed).ceil();
      if (wait > 0) return 'Clear track · next wave in ${wait}s';
    }

    if (run.docked &&
        run.mission.facility == Facility.requiredScan &&
        !run.relayOnline) {
      return 'Power the terminal relay [G]';
    }
    if (run.transferRemaining > 0) {
      return 'Core transfer · ${run.transferRemaining.ceil()}s';
    }
    return run.docked
        ? 'Clear the remaining attackers'
        : 'Continue to ${run.mission.to}';
  }

  Widget _sectorControls() => Wrap(
    alignment: WrapAlignment.center,
    spacing: 14,
    children: [
      _MapText('↖  Train  F', () => _camera(() => map.focusAt(run.train.$1))),
      if (run.canSwitch)
        _MapText(
          run.bypass ? 'Direct line  R' : 'Bypass  R',
          () => _act(run.throwSwitch),
        ),
    ],
  );

  Widget _waveReadout() {
    final staging = run.phase == Phase.staging;
    final hit = run.trainHitFor > 0;
    final shortfall =
        run.noticeFor > 0 && (run.notice?.startsWith('Need ') ?? false);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xea000000), Color(0x00000000)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 3, 11, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Mark('IRON MERIDIAN', color: scopeInk, size: 10),
            const SizedBox(height: 6),
            Text(
              run.mission.name.toUpperCase(),
              style: const TextStyle(
                color: white,
                fontFamily: 'Oxanium',
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(height: 7),
            _Mark(
              staging
                  ? (widget.leg == null
                        ? 'EVACUATE 48 PASSENGERS'
                        : 'DELIVER ASTER RELAY CORE')
                  : 'WAVE ${run.wave} / ${run.mission.waves.length}   ·   ${_clock(run.elapsed)}',
              color: dim,
              size: 10,
            ),
            const SizedBox(height: 5),
            Text(
              shortfall ? run.notice! : _missionStatus(),
              style: TextStyle(
                color: hit
                    ? red
                    : shortfall
                    ? amber
                    : white,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emplacements(bool wide) {
    final tower = run.towers[map.selectedPad];
    final hasLance = run.towers.values.any((tower) => tower.kind == Gun.lance);
    return _edgeField(
      width: wide ? 205 : 150,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Mark('${run.salvage} SALVAGE', size: 10, color: amber),
          const SizedBox(height: 4),
          if (run.phase == Phase.staging) ...[
            _Key(
              'Dispatch train',
              hint: '↵',
              solid: map.suggestedPad == null,
              tint: amber,
              selected: map.suggestedPad == null,
              onTap: () => _act(run.dispatch),
            ),
            const SizedBox(height: 11),
          ],
          if (tower != null) ...[
            _Mark(
              '${tower.kind.label.toUpperCase()} · MK ${tower.level}',
              size: 9,
              color: scopeInk,
            ),
            if (run.mission.usesSectorRaids)
              _Mark(
                tower.assembling
                    ? 'SETUP ${tower.setupRemaining.ceil()}S'
                    : tower.recovering
                    ? 'RECOVERING ${tower.recoveryRemaining.ceil()}S'
                    : '${tower.hull}/${Tower.maxHull} HULL',
                size: 10,
                color: tower.hull < Tower.maxHull ? red : dim,
              ),
            if (tower.upgradeCost case final cost?
                when !tower.assembling && !tower.recovering)
              _OrderLink(
                'Upgrade · $cost salvage',
                'U',
                onTap: () => _act(() => run.upgrade(tower.pad)),
              ),
            if (!tower.assembling && !tower.recovering)
              _OrderLink(
                'Recover +${tower.resale}',
                '',
                onTap: () => _act(() => run.recover(tower.pad)),
              ),
            const SizedBox(height: 4),
          ],
          Row(
            children: [
              for (final gun in Gun.values)
                Expanded(
                  child: _WeaponSlot(
                    gun: gun,
                    selected: map.buildGun == gun,
                    onTap: () => _selectGun(gun),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _Mark(map.buildGun.label.toUpperCase(), size: 9, color: scopeInk),
          if (hasLance)
            _OrderLink(
              run.railOrder == Order.drive ? 'Aim at drive' : 'Aim at hull',
              'X',
              onTap: () => _act(_swapAim),
            ),
        ],
      ),
    );
  }

  Widget _trainControls(bool wide) => _edgeField(
    width: wide ? 192 : 150,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TrainReadout(run),
        if (run.facilityLabel case final label?
            when run.mission.facility != null)
          _OrderLink(
            run.loadingRemaining > 0
                ? 'Loading ${run.loadingRemaining.ceil()}s'
                : label,
            'G',
            selected: run.canUseFacility,
            onTap: () => _act(run.useFacility),
          ),
        if (!run.docked)
          Row(
            children: [
              Expanded(
                child: _OrderLink(
                  'Drive',
                  'D',
                  selected: !run.weaponsOnline,
                  onTap: () => _act(() => run.transfer(Power.drive)),
                ),
              ),
              Expanded(
                child: _OrderLink(
                  'Weapons',
                  'C',
                  selected: run.weaponsOnline,
                  onTap: () => _act(() => run.transfer(Power.guns)),
                ),
              ),
            ],
          ),
      ],
    ),
  );

  Widget _edgeField({required double width, required Widget child}) =>
      Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 1),
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 1.05,
            colors: [Color(0xeb000000), Color(0xa1000000), Color(0x00000000)],
          ),
        ),
        child: child,
      );

  Widget _inspection() {
    final unit = run.priority;
    final gun = map.buildGun;
    final attackingTrain = unit != null && run.huntsTrain(unit);
    final model = unit == null ? _gunModels[gun]! : _contactModels[unit.type]!;
    final label = unit?.type.label ?? gun.label;
    final tint = unit == null
        ? amber
        : unit.windup > 0
        ? red
        : white;
    final frozen = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: 223,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xaf000000),
            padding: const EdgeInsets.fromLTRB(10, 9, 8, 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: tint,
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 1.7,
                  ),
                ),
                _Mark(
                  unit == null ? '${gun.cost} SALVAGE' : 'LOCKED',
                  color: unit == null ? dim : red,
                  size: 9,
                ),
              ],
            ),
          ),
          SizedBox(
            height: 136,
            child: CustomPaint(
              painter: _InspectionPainter(
                model,
                yaw: -.52 + (frozen ? 0 : math.sin(map.clock * .68) * .22),
                hit: unit != null && unit.flash > 0,
                driveOut: unit?.disabled ?? false,
                jamOut: (unit?.suppressed ?? 0) > 0,
              ),
            ),
          ),
          if (unit == null)
            ColoredBox(
              color: const Color(0xaf000000),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Text(
                  gun.description,
                  style: const TextStyle(color: dim, fontSize: 11, height: 1.4),
                ),
              ),
            ),
          if (unit != null)
            ColoredBox(
              color: const Color(0xaf000000),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 8, 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Mark(
                      attackingTrain
                          ? widget.leg == null
                                ? 'TARGET  EVAC 07'
                                : 'TARGET  MERIDIAN'
                          : unit.demolitionTarget != null
                          ? 'TARGET  GUN ${unit.demolitionTarget!.pad + 1}'
                          : 'TARGET  ${run.mission.to.toUpperCase()}',
                      size: 10,
                      color: dim,
                    ),
                    Text(
                      unit.fieldNote,
                      style: const TextStyle(
                        color: dim,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: unit.hp / unit.type.hp,
                      minHeight: 2,
                      backgroundColor: rule,
                      color: tint,
                    ),
                    const SizedBox(height: 5),
                    _Mark(
                      unit.disabled
                          ? 'DRIVE OUT   ·   ${unit.hp.ceil()} HULL'
                          : unit.suppressed > 0
                          ? 'JAM OFF   ·   ${unit.hp.ceil()} HULL'
                          : '${unit.hp.ceil()} HULL',
                      size: 9,
                      color: unit.disabled ? amber : dim,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _overlay() {
    final won = run.phase == Phase.won;
    final title = abortPrompt
        ? 'Restart evacuation?'
        : map.helpOpen
        ? 'Field orders'
        : run.paused
        ? 'Dispatch paused'
        : won
        ? widget.leg == null
              ? 'Evacuation complete.'
              : run.mission.to == destinationStation
              ? 'Relay core delivered.'
              : '${run.mission.to} reached.'
        : run.trainHull == 0
        ? 'Train disabled.'
        : widget.leg == null
        ? 'Gate overrun.'
        : 'Terminal overrun.';
    return ColoredBox(
      color: const Color(0xb9000000),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Container(
            width: 495,
            padding: const EdgeInsets.fromLTRB(25, 22, 25, 21),
            decoration: BoxDecoration(
              color: voidColor,
              border: Border(bottom: const BorderSide(color: rule)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: white,
                    fontFamily: 'Oxanium',
                    fontWeight: FontWeight.w700,
                    fontSize: 28,
                  ),
                ),
                const SizedBox(height: 9),
                if (abortPrompt)
                  const Text(
                    'The current run will end.',
                    style: TextStyle(color: dim),
                  ),
                if (map.helpOpen && !abortPrompt) ...[
                  const Text(
                    'Deliver the train with its hull intact and keep the terminal standing. Red roads lead attackers to the terminal. Interceptors leave the road to hunt the train. Marked raid entries show where reinforcements emerge. Rear columns enter along rail the train has already passed and chase it.',
                    style: TextStyle(color: white, fontSize: 14),
                  ),
                  const SizedBox(height: 13),
                  const _HelpRow(
                    '1–4',
                    'Repeater, Rail Lance, Mortar, Arc. Click a + on the map to build the selected gun.',
                  ),
                  const _HelpRow(
                    'D / C',
                    'Drive moves the train faster. Weapons brings lances, arc projectors and the floodgate online.',
                  ),
                  if (widget.leg == null)
                    const _HelpRow(
                      'G',
                      'Open the floodgate to slow contacts and suppress jammers.',
                    )
                  else
                    const _HelpRow(
                      'R',
                      'Throw the track switch before the train reaches it.',
                    ),
                  const _HelpRow(
                    'X',
                    'Switch rail lances between hull damage and slowing a target. Click a contact to prioritize it.',
                  ),
                  const _HelpRow(
                    'TRACKPAD',
                    'Pinch to zoom. Slide two fingers to pan. With a mouse, scroll to zoom and drag to pan.',
                  ),
                  const _HelpRow(
                    '0 / F',
                    'Full chart / return to the train. Click numbered sector markers in overview.',
                  ),
                  const _HelpRow(
                    'U',
                    'Upgrade the selected gun for more range and damage.',
                  ),
                  const _HelpRow('T / ESC', 'Double speed / pause.'),
                ] else if (run.terminal && !map.helpOpen) ...[
                  Text(
                    won
                        ? widget.leg == null
                              ? '$passengers passengers made it out.'
                              : run.mission.to == destinationStation
                              ? 'The replacement relay core reached Aster Station.'
                              : '${run.mission.to} secured with ${run.trainHull}% train hull.'
                        : run.trainHull == 0
                        ? 'Interceptors destroyed the train.'
                        : 'Hostile units breached ${run.mission.to}.',
                    style: const TextStyle(color: dim),
                  ),
                  const SizedBox(height: 12),
                  _HelpRow(_clock(run.elapsed), 'Run time'),
                  _HelpRow('${run.destroyed}', 'Contacts intercepted'),
                  _HelpRow('${run.drivesDisabled}', 'Drives disabled'),
                  _HelpRow('${run.integrity}%', 'Gate integrity'),
                  _HelpRow('${run.trainHull}%', 'Train hull'),
                  if (widget.saveWarning case final warning?)
                    Text(warning, style: const TextStyle(color: amber)),
                ],
                const SizedBox(height: 13),
                if (abortPrompt)
                  Row(
                    children: [
                      _Key(
                        'Cancel',
                        onTap: () => _act(() {
                          abortPrompt = false;
                          map.helpOpen = false;
                        }),
                      ),
                      const SizedBox(width: 7),
                      _Key(
                        'Restart run',
                        solid: true,
                        selected: true,
                        tint: amber,
                        onTap: () => _act(_reset),
                      ),
                    ],
                  )
                else
                  _Key(
                    map.helpOpen
                        ? 'Back to map'
                        : run.paused
                        ? 'Resume'
                        : won && widget.onContinue != null
                        ? 'Campaign map'
                        : won && widget.leg != null
                        ? 'Campaign map'
                        : 'Run again',
                    selected: true,
                    onTap: () => _act(() {
                      if (map.helpOpen) {
                        map.helpOpen = false;
                      } else if (run.paused) {
                        run.paused = false;
                      } else if (won && widget.onContinue != null) {
                        widget.onContinue!();
                      } else if (won && widget.leg != null) {
                        widget.onMenu();
                      } else {
                        _reset();
                      }
                    }),
                  ),
                if (run.paused && !map.helpOpen && !abortPrompt) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Key(
                        'Controls',
                        onTap: () => _act(() => map.helpOpen = true),
                      ),
                      _Key(
                        map.fast ? 'Set speed 1×' : 'Set speed 2×',
                        onTap: () => _act(() => map.fast = !map.fast),
                      ),
                      _Key(
                        audio.muted ? 'Unmute' : 'Mute',
                        onTap: () => _act(() => audio.muted = !audio.muted),
                      ),
                      _Key(
                        'Restart',
                        onTap: () => _act(() {
                          abortPrompt = true;
                          map.helpOpen = true;
                        }),
                      ),
                    ],
                  ),
                ],
                if (!abortPrompt &&
                    !map.helpOpen &&
                    (run.paused || run.terminal) &&
                    !(won &&
                        widget.leg != null &&
                        widget.onContinue == null)) ...[
                  const SizedBox(height: 9),
                  _Key('Return to main menu', onTap: widget.onMenu),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _miniSize = Size(180, 95);

String _clock(double seconds) {
  final whole = seconds.ceil().clamp(0, 5999);
  return '${(whole ~/ 60).toString().padLeft(2, '0')}:${(whole % 60).toString().padLeft(2, '0')}';
}

class _Mark extends StatelessWidget {
  const _Mark(this.value, {this.color = dim, this.size = 11});
  final String value;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Text(
    value,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: color,
      fontFamily: 'Oxanium',
      fontWeight: FontWeight.bold,
      fontSize: size,
      letterSpacing: size >= 13 ? .82 : 1.05,
    ),
  );
}

class _Key extends StatelessWidget {
  const _Key(
    this.label, {
    this.hint = '',
    this.selected = false,
    this.solid = false,
    this.tint = white,
    required this.onTap,
  });
  final String label, hint;
  final bool selected, solid;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = solid && onTap != null
        ? tint
        : selected
        ? const Color(0xff1b1b1d)
        : Colors.transparent;
    final ink = solid && onTap != null
        ? voidColor
        : onTap == null
        ? const Color(0xff939399)
        : selected
        ? tint
        : white;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: fill,
        shape: Border(
          bottom: BorderSide(
            width: selected ? 2 : 1,
            color: selected ? tint : const Color(0xff48484c),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 8, 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (hint.isNotEmpty) ...[
                      const SizedBox(width: 9),
                      _Mark(hint, size: 10, color: solid ? voidColor : dim),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderLink extends StatelessWidget {
  const _OrderLink(
    this.title,
    this.shortcut, {
    this.selected = false,
    required this.onTap,
  });

  final String title, shortcut;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 8, 3, 6),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: selected ? amber : rule)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: selected ? white : dim, fontSize: 11),
              ),
            ),
            if (shortcut.isNotEmpty) ...[
              const SizedBox(width: 5),
              _Mark(shortcut, color: selected ? amber : dim, size: 9),
            ],
          ],
        ),
      ),
    ),
  );
}

class _ScopeReticle extends CustomPainter {
  const _ScopeReticle();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = scopeInk.withValues(alpha: .44)
      ..strokeWidth = .8;
    final center = Offset(size.width / 2, 24);
    if (size.width >= 900) {
      for (var step = -14; step <= 14; step++) {
        final pin = center + Offset(step * 8, 0);
        canvas.drawLine(pin, pin + Offset(0, step % 7 == 0 ? 7 : 3), ink);
      }
      final north = TextPainter(
        text: const TextSpan(
          text: 'N',
          style: TextStyle(color: scopeInk, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      north.paint(canvas, center - Offset(north.width / 2, 14));
      north.dispose();
    }
    for (final (corner, dx, dy) in [
      (const Offset(13, 13), 1.0, 1.0),
      (Offset(size.width - 13, 13), -1.0, 1.0),
      (Offset(13, size.height - 13), 1.0, -1.0),
      (Offset(size.width - 13, size.height - 13), -1.0, -1.0),
    ]) {
      canvas.drawLine(corner, corner + Offset(13 * dx, 0), ink);
      canvas.drawLine(corner, corner + Offset(0, 13 * dy), ink);
    }
  }

  @override
  bool shouldRepaint(_ScopeReticle oldDelegate) => false;
}

class _WeaponSlot extends StatelessWidget {
  const _WeaponSlot({
    required this.gun,
    required this.selected,
    required this.onTap,
  });
  final Gun gun;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tint = selected ? amber : scopeInk;
    return Tooltip(
      message: '${gun.label} · ${gun.cost} salvage',
      child: Semantics(
        selected: selected,
        button: true,
        label: gun.label,
        child: InkWell(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(right: 3),
            height: 43,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0x2fffbd5b)
                  : const Color(0xc3000000),
              border: Border(bottom: BorderSide(color: selected ? tint : rule)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CustomPaint(
                  size: const Size(25, 12),
                  painter: _GunGlyph(gun, tint),
                ),
                const SizedBox(height: 3),
                _Mark('${gun.index + 1}', color: tint, size: 8),
              ],
            ),
          ),
        ),
      ),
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

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 16),
    tooltip: label,
    onPressed: onTap,
    color: dim,
    style: IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(32, 33),
      fixedSize: const Size(32, 33),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const RoundedRectangleBorder(),
    ),
  );
}

class _MapTool extends StatelessWidget {
  const _MapTool(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: voidColor,
    shape: const Border(bottom: BorderSide(color: rule)),
    child: _Tool(icon, label, onTap),
  );
}

class _MapText extends StatelessWidget {
  const _MapText(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: voidColor,
    shape: const Border(bottom: BorderSide(color: rule)),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: _Mark(label, color: white, size: 10),
      ),
    ),
  );
}

class _WeaponModel extends CustomPainter {
  const _WeaponModel(this.model, this.tint);

  final MachineProjection model;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    model.render(
      canvas,
      size,
      yaw: -.52,
      driveOut: false,
      hit: false,
      jamOut: false,
      tint: tint,
    );
  }

  @override
  bool shouldRepaint(_WeaponModel oldDelegate) =>
      oldDelegate.model != model || oldDelegate.tint != tint;
}

class _InspectionPainter extends CustomPainter {
  const _InspectionPainter(
    this.model, {
    required this.yaw,
    required this.hit,
    required this.driveOut,
    required this.jamOut,
  });

  final MachineProjection model;
  final double yaw;
  final bool hit, driveOut, jamOut;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final space = Rect.fromCenter(
      center: center,
      width: size.width,
      height: size.height * 1.8,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xfe000000), Color(0xd4000000), Color(0x05000000)],
          stops: [0, .59, 1],
        ).createShader(space),
    );
    final mark = Paint()
      ..color = scopeInk.withValues(alpha: .6)
      ..strokeWidth = .8;
    for (final x in [12.0, size.width - 12]) {
      for (final y in [9.0, size.height - 10]) {
        final edge = Offset(x, y);
        canvas.drawLine(edge, edge + Offset(x < center.dx ? 12 : -12, 0), mark);
        canvas.drawLine(edge, edge + Offset(0, y < center.dy ? 9 : -9), mark);
      }
    }
    model.render(
      canvas,
      size,
      yaw: yaw,
      driveOut: driveOut,
      hit: hit,
      jamOut: jamOut,
    );
  }

  @override
  bool shouldRepaint(_InspectionPainter old) =>
      old.model != model ||
      old.yaw != yaw ||
      old.hit != hit ||
      old.driveOut != driveOut ||
      old.jamOut != jamOut;
}

class _TrainReadout extends StatelessWidget {
  const _TrainReadout(this.run);
  final Operation run;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 174,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: _Mark(
                run.mission == saltland ? 'EVAC 07' : 'MERIDIAN',
                size: 9,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: _Mark(
                run.docked ? 'DOCKED' : '${run.trainHull}% HULL',
                size: 9,
                color: run.trainHull < 55 || run.trainHitFor > 0 ? red : dim,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        CustomPaint(
          size: const Size(174, 27),
          painter: _TrainProfile(
            run.trainHull,
            run.weaponsOnline,
            run.trainHitFor > .24,
          ),
        ),
      ],
    ),
  );
}

class _TrainProfile extends CustomPainter {
  _TrainProfile(this.hull, this.powered, this.impact);

  final int hull;
  final bool powered;
  final bool impact;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 174, size.height / 27);
    final outline = Paint()
      ..color = const Color(0xff999ba0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85;
    for (final x in [1.0, 54.0]) {
      canvas.drawPath(
        Path()..addPolygon([
          Offset(x, 9),
          Offset(x + 5, 5),
          Offset(x + 45, 5),
          Offset(x + 49, 9),
          Offset(x + 49, 17),
          Offset(x, 17),
        ], true),
        outline,
      );
      for (var window = x + 9; window <= x + 40; window += 7) {
        canvas.drawRect(Rect.fromLTWH(window, 9, 3, 3), outline);
      }
    }
    canvas.drawPath(
      Path()..addPolygon(const [
        Offset(108, 17),
        Offset(108, 7),
        Offset(128, 7),
        Offset(134, 3),
        Offset(151, 3),
        Offset(172, 14),
        Offset(172, 17),
      ], true),
      outline,
    );
    canvas.drawPath(
      Path()..addPolygon(const [
        Offset(140, 7),
        Offset(150, 7),
        Offset(158, 11),
        Offset(140, 11),
      ], true),
      outline,
    );
    for (final x in [10.0, 41.0, 63.0, 94.0, 121.0, 157.0]) {
      canvas.drawCircle(Offset(x, 19), 2, outline);
    }
    final track = Paint()..color = rule;
    final active = Paint()
      ..color = impact || hull < 45
          ? red
          : powered
          ? amber
          : white;
    for (var i = 0; i < 20; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * 8.7, 24, 6.8, 1.7),
        i * 5 < hull ? active : track,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrainProfile oldDelegate) =>
      oldDelegate.hull != hull ||
      oldDelegate.powered != powered ||
      oldDelegate.impact != impact;
}

class _MiniMap extends CustomPainter {
  _MiniMap(this.map);
  final ConsoleMap map;
  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = voidColor);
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
    canvas.drawCircle(map.run.train.$1, 15, Paint()..color = white);
    canvas.drawRect(
      map.visibleField.deflate(5),
      Paint()
        ..color = white
        ..strokeWidth = 7
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
    canvas.drawRect(
      area.deflate(.5),
      Paint()
        ..color = rule
        ..style = PaintingStyle.stroke,
    );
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
        SizedBox(width: 75, child: _Mark(keyName, color: amber, size: 10)),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: white, fontSize: 12, height: 1.37),
          ),
        ),
      ],
    ),
  );
}

class DispatchAudio {
  bool muted = false;
  bool _closed = false;
  bool _engineReady = false;
  bool _enginePlaying = false;
  double _lastMotor = -1;
  Future<void>? _load;
  final _motor = AudioPlayer();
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
    _prepareMotor(),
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

  Future<void> _prepareMotor() async {
    try {
      await _motor.setReleaseMode(ReleaseMode.loop);
      if (!_closed) _engineReady = true;
    } catch (_) {
      debugPrint('Traction sound unavailable');
    }
  }

  void motor(double speed) {
    if (!_engineReady || _closed) return;
    final throttle = speed.clamp(0.0, 1.0);
    final gain = muted ? 0.0 : throttle * .17;
    if (!_enginePlaying && gain > .01) {
      _enginePlaying = true;
      unawaited(
        _motor
            .play(AssetSource('audio/traction.wav'), volume: gain)
            .catchError((Object _) {}),
      );
    }
    if (_enginePlaying && (gain - _lastMotor).abs() > .018) {
      _lastMotor = gain;
      unawaited(_motor.setVolume(gain).catchError((Object _) {}));
      if (gain > 0) {
        unawaited(
          _motor
              .setPlaybackRate(.74 + throttle * .26)
              .catchError((Object _) {}),
        );
      }
    }
  }

  void play(Cue cue) {
    if (muted || _closed || cue == Cue.arcLink) return;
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
      _motor.dispose(),
      for (final pool in _pools.values) pool.dispose(),
    ]);
    _pools.clear();
  }
}
