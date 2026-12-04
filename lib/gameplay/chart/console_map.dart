import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../ui/display_scale.dart';
import '../simulation/field_tutorial.dart';
import '../simulation/operation.dart';
import '../../ui/rail_ui.dart' show consoleUiFont;

part 'map_terrain.dart';
part 'battlefield_machines.dart';
part 'battlefield_effects.dart';
part 'battlefield_rail.dart';
part 'tactical_camera.dart';

const voidColor = Color(0xff000000);
const inset = Color(0xff0b0b0c);
const rule = Color(0xff343436);
const white = Color(0xffefeeeb);
const dim = Color(0xffadaeb1);
const friendly = Color(0xffe5e6e8);
const scopeInk = Color(0xff9bc3c8);
const amber = Color(0xffffc56f);
const arcInk = Color(0xffb7bcff);
const red = Color(0xffff6857);

enum ChartControl { route, facility, sector }

class ConsoleMap extends FlameGame {
  ConsoleMap(
    this.onFrame, {
    Operation Function()? createRun,
    this.compact = false,
    this.onAudioFrame,
  }) : createRun = createRun ?? Operation.new {
    run = this.createRun();
    if (!mission.usesSaltlandTerrain) {
      zoom = _departureZoom;
      cameraCenter = _departureCenter;
    } else {
      cameraCenter = field.center;
    }
  }

  final Operation Function() createRun;
  late Operation run;
  Mission get mission => run.mission;
  Rect get field => mission.chart;
  List<Offset> get hardpoints => mission.pads;
  List<RailPath> get approaches => mission.approaches;
  double get maxZoom => mission.usesSaltlandTerrain ? 3.6 : 7.2;
  final VoidCallback onFrame;
  final VoidCallback? onAudioFrame;
  final bool compact;
  List<Path>? _contours;
  int? selectedPad;
  bool trainSelected = false;
  double get _trainGunRadius =>
      TrainDefense.range(weaponsOnline: run.weaponsOnline);
  Rect? get trainGunCoverage => !trainSelected || run.visibleTrainMarker == null
      ? null
      : Rect.fromCircle(center: run.coachPose(1).$1, radius: _trainGunRadius);
  Rect? get trainRailGunCoverage {
    final coverage = trainGunCoverage;
    if (!run.weaponsOnline || coverage == null) return null;
    return Rect.fromCircle(
      center: coverage.center,
      radius: TrainDefense.range(weaponsOnline: true, againstRail: true),
    );
  }

  int? hoverPad;
  int? get padWithRange =>
      hoverPad ??
      selectedPad ??
      (trainSelected || mission == switchyard ? null : suggestedPad);
  Gun buildGun = Gun.repeater;
  bool helpOpen = false;
  (int, Gun)? get placementPreview {
    if (helpOpen || run.paused || run.terminal) return null;
    final pad = hoverPad ?? (compact ? selectedPad : null);
    if (pad == null || run.towers.containsKey(pad)) return null;
    if (run case final FieldTutorial tutorial
        when !tutorial.acceptsPlacement(pad, buildGun)) {
      return null;
    }
    return (pad, buildGun);
  }

  int _simulationSpeed = 1;
  int get simulationSpeed => _simulationSpeed;

  void cycleSimulationSpeed() => _simulationSpeed = _simulationSpeed % 3 + 1;
  bool reducedMotion = false;

  final _paragraphs = <(String, Color, double, double, bool), ui.Paragraph>{};
  ui.Picture? _mapPlate;
  ui.Image? _webMapPlate;
  late final _webMapBounds = field.inflate(192);
  final _webMapPaint = Paint()..filterQuality = FilterQuality.medium;
  late final _approachInk = [
    for (final approach in approaches) approach.alignment(),
  ];
  final _rangeFeederInk = Expando<Path>();
  late final _padLanes = [
    for (final pad in hardpoints)
      approaches[0].distanceTo(pad) <= approaches[1].distanceTo(pad)
          ? Lane.upper
          : Lane.lower,
  ];
  double clock = 0;
  double zoom = 1;
  Offset _panVelocity = Offset.zero;
  late Offset cameraCenter;
  _CameraMove? _cameraMove;
  Offset get _departureCenter {
    final batteryCenter = (hardpoints[0] + hardpoints[1]) / 2;
    return Offset.lerp(run.train.$1, batteryCenter, .58)! +
        Offset(0, compact ? -10 : -30);
  }

  double get _departureZoom => compact ? 4.8 : 5.2;

  int? get suggestedPad {
    if (run case final FieldTutorial tutorial) return tutorial.suggestedPad;
    if (run.phase != Phase.staging ||
        !mission.usesSaltlandTerrain && mission != switchyard) {
      return null;
    }
    final covered = {for (final pad in run.towers.keys) _padLanes[pad]};
    if (!covered.contains(Lane.upper)) return 0;
    if (!covered.contains(Lane.lower)) return 1;
    return null;
  }

  double _hud = 0;
  double _hullDamageUntil = 0;
  int _hullLoss = 0;
  int get recentHullDamage => hullFlash > 0 ? _hullLoss : 0;
  double get hullFlash => ((_hullDamageUntil - clock) / 1.65).clamp(0.0, 1.0);
  double _terminalDamageUntil = 0;
  int _terminalLoss = 0;
  int get recentTerminalDamage =>
      clock < _terminalDamageUntil ? _terminalLoss : 0;
  double _audioFrame = 0;
  static const _simulationRate = 90;
  static const _maxStepsPerFrame = 9;
  double _pendingSteps = 0;

  @override
  Color backgroundColor() => voidColor;

  double get _fit =>
      math.min(canvasSize.x / field.width, canvasSize.y / field.height);
  double get magnification => _fit * zoom;
  Offset get viewportCenter => Offset(canvasSize.x / 2, canvasSize.y / 2);
  Offset get origin => viewportCenter - cameraCenter * magnification;
  Offset toWorld(Offset point) => (point - origin) / magnification;
  Rect get visibleField => Rect.fromPoints(
    toWorld(Offset.zero),
    toWorld(viewportCenter * 2),
  ).intersect(field);

  CameraView get cameraView => (center: cameraCenter, zoom: zoom);
  bool get inOverview => zoom <= 1.15;
  bool get _smallOverview => compact && inOverview && canvasSize.x < 620;
  double get focusZoom {
    final preferred = mission.usesSaltlandTerrain ? 2.5 : 5.2;
    if (!compact || _fit <= 0) return preferred;
    return math.max(preferred, (.92 / _fit).clamp(1.0, maxZoom));
  }

  void flyToView(CameraView view) => _fly(() => view);

  void flyToOverview() => flyToView((center: field.center, zoom: 1));

  void flyZoom(double ratio) {
    final next = ((_cameraMove?.destination().zoom ?? zoom) * ratio).clamp(
      1.0,
      maxZoom,
    );
    if (next == 1) {
      flyToOverview();
    } else {
      flyToPoint(cameraCenter, zoom: next);
    }
  }

  void flyToTrain() => _fly(
    () => (center: run.visibleTrainMarker ?? mission.exit, zoom: focusZoom),
  );

  void flyToPoint(Offset at, {double? zoom}) =>
      flyToView((center: at, zoom: zoom ?? focusZoom));

  void flyToAlert(TacticalAlert alert, {Rect? frame}) {
    final zoom = focusZoom;
    final mag = _fit * zoom;
    final available =
        frame ??
        Rect.fromCenter(
          center: viewportCenter,
          width: canvasSize.x * .84,
          height: canvasSize.y * .52,
        );
    final maxWidth = available.width * .82 / mag;
    final maxHeight = available.height * .82 / mag;
    Offset? battery;
    var best = double.infinity;
    for (final (id, pad) in hardpoints.indexed) {
      final delta = pad - alert.at;
      if (delta.dx.abs() > maxWidth || delta.dy.abs() > maxHeight) continue;
      final path = alert.approach;
      final coverage = path == null
          ? delta.distance
          : (pad - path.nearestPose(pad).$1).distance;
      final score =
          delta.distance * .65 + coverage - (run.towers[id] != null ? 45 : 0);
      if (score >= best) continue;
      best = score;
      battery = pad;
    }
    final focus = battery == null ? alert.at : (alert.at + battery) / 2;
    final correction = (available.center - viewportCenter) / mag;
    flyToPoint(focus - correction, zoom: zoom);
  }

  void _fly(CameraView Function() destination) {
    cancelCameraMotion();
    if (magnification <= 0) return;
    final end = destination();
    if (reducedMotion) {
      _applyView(end);
      return;
    }
    final travel = (end.center - cameraCenter).distance * magnification;
    final distance = (travel / math.min(canvasSize.x, canvasSize.y) - .35)
        .clamp(0.0, 1.0);
    final pullBack =
        math.max(0.0, math.min(zoom, end.zoom) - 1.2) * distance * .68;
    _cameraMove = _CameraMove(
      cameraView,
      destination,
      .29 + .31 * distance,
      pullBack,
    );
  }

  void _applyView(CameraView view) {
    zoom = view.zoom.clamp(1.0, maxZoom);
    recenter(view.center);
  }

  void cancelCameraMotion() {
    _cameraMove = null;
    stopPanGlide();
  }

  void _advanceCamera(double dt) {
    final move = _cameraMove;
    if (move == null) {
      _advancePanGlide(dt);
      return;
    }
    move.elapsed += dt;
    _applyView(
      reducedMotion || move.elapsed >= move.duration
          ? move.destination()
          : move.view,
    );
    if (reducedMotion || move.elapsed >= move.duration) _cameraMove = null;
  }

  void overview() {
    cancelCameraMotion();
    zoom = 1;
    cameraCenter = field.center;
  }

  void focusAt(Offset at) {
    cancelCameraMotion();
    zoom = mission.usesSaltlandTerrain ? 2.5 : 5.2;
    if (mission.usesSaltlandTerrain) {
      recenter(at);
    } else {
      cameraCenter = at;
    }
  }

  void zoomAt(double factor, Offset at) => moveCamera(at, scale: factor);

  void pan(Offset delta) => moveCamera(viewportCenter, travel: delta);

  void moveCamera(Offset at, {double scale = 1, Offset travel = Offset.zero}) {
    if (magnification <= 0) return;
    _cameraMove = null;
    final nextZoom = (zoom * scale).clamp(1.0, maxZoom);
    if (nextZoom == 1) {
      overview();
      return;
    }
    final pinned = toWorld(at);
    zoom = nextZoom;
    recenter(pinned - (at + travel - viewportCenter) / magnification);
  }

  void stopPanGlide() => _panVelocity = Offset.zero;

  void glidePan(Offset pixelsPerSecond) {
    final speed = pixelsPerSecond.distance;
    if (zoom <= 1 || !speed.isFinite || speed < 90) return;
    _panVelocity = pixelsPerSecond * (math.min(speed, 2000) / speed);
  }

  void _advancePanGlide(double dt) {
    if (_panVelocity == Offset.zero || dt <= 0) return;
    const decaySeconds = .16;
    final retain = math.exp(-math.min(dt, .05) / decaySeconds);
    final travel = _panVelocity * (decaySeconds * (1 - retain));
    final before = cameraCenter;
    final scale = magnification;
    pan(travel);
    final applied = (before - cameraCenter) * scale;
    // A chart edge stops that axis while the other one can keep gliding.
    _panVelocity = Offset(
      (travel.dx - applied.dx).abs() < .01 ? _panVelocity.dx * retain : 0,
      (travel.dy - applied.dy).abs() < .01 ? _panVelocity.dy * retain : 0,
    );
    if (_panVelocity.distance < 22) stopPanGlide();
  }

  Offset? get _facilityAnchor => mission.facilityPoint ?? mission.sluice;
  final _controlMarkers = <Offset, Offset>{};
  double _controlMarkerScale = 0;

  Offset _controlMarker(Offset anchor) {
    final mag = magnification;
    if (_controlMarkerScale != mag) {
      _controlMarkers.clear();
      _controlMarkerScale = mag;
    }
    return _controlMarkers.putIfAbsent(anchor, () {
      final clearance = math.max(40 / mag, 43.0);
      final clearanceSquared = clearance * clearance;
      double room(Offset point) => hardpoints.fold(
        double.infinity,
        (nearest, pad) => math.min(nearest, (point - pad).distanceSquared),
      );

      var best = anchor;
      var bestRoom = room(anchor);
      if (bestRoom >= clearanceSquared) return anchor;
      for (var step = 0; step < 8; step++) {
        final candidate =
            anchor +
            Offset.fromDirection(-math.pi / 2 + step * math.pi / 4, clearance);
        if (!field.deflate(12 / mag).contains(candidate)) continue;
        final available = room(candidate);
        if (available >= clearanceSquared) return candidate;
        if (available > bestRoom) {
          best = candidate;
          bestRoom = available;
        }
      }
      return best;
    });
  }

  Offset _sectorPin(Offset anchor) =>
      anchor -
      Offset(
        0,
        13 *
            desktopInterfaceScale(Size(canvasSize.x, canvasSize.y)) /
            magnification,
      );

  (ChartControl, Offset, double)? controlAt(Offset at, {required bool touch}) {
    final mag = magnification;
    (ChartControl, Offset, double)? closest;
    var best = double.infinity;
    void consider(
      ChartControl kind,
      Offset anchor,
      Offset marker,
      double size,
    ) {
      final distance = (marker - at).distanceSquared;
      if (distance >= best || distance > size * size) return;
      closest = (kind, anchor, distance);
      best = distance;
    }

    if (mission.switchPoint case final point? when run.canSwitch) {
      consider(
        ChartControl.route,
        point,
        _controlMarker(point),
        math.max(25, (touch ? 24 : 13) / mag),
      );
    }
    if (_facilityAnchor case final point? when run.canUseFacility) {
      consider(
        ChartControl.facility,
        point,
        _controlMarker(point),
        math.max(30, (touch ? 24 : 12) / mag),
      );
    }
    if (!mission.usesSaltlandTerrain && inOverview) {
      for (final (_, anchor) in mission.sectors) {
        consider(
          ChartControl.sector,
          anchor,
          _controlMarker(_sectorPin(anchor)),
          (touch ? 24 : 18) / mag,
        );
      }
    }
    return closest;
  }

  void _controlLeader(Canvas canvas, Offset anchor, Offset marker, Color ink) {
    if (anchor == marker) return;
    final stroke = Paint()
      ..color = ink.withValues(alpha: .44)
      ..strokeWidth = 1 / magnification;
    canvas.drawLine(anchor, marker, stroke);
    canvas.drawCircle(anchor, 2 / magnification, stroke);
  }

  void recenter(Offset center) {
    if (magnification <= 0) return;
    if (!mission.usesSaltlandTerrain && zoom > 1) {
      cameraCenter = Offset(
        center.dx.clamp(field.left, field.right),
        center.dy.clamp(field.top, field.bottom),
      );
      return;
    }
    final half = viewportCenter / magnification;
    cameraCenter = Offset(
      half.dx * 2 >= field.width
          ? field.center.dx
          : center.dx.clamp(half.dx, field.width - half.dx),
      half.dy * 2 >= field.height
          ? field.center.dy
          : center.dy.clamp(half.dy, field.height - half.dy),
    );
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    cancelCameraMotion();
    recenter(cameraCenter);
  }

  int? padAt(Offset at, {bool touch = false}) {
    int? closest;
    final radius = touch ? math.max(29.0, 24 / magnification) : 29.0;
    var best = radius * radius;
    for (var i = 0; i < hardpoints.length; i++) {
      final distance = (hardpoints[i] - at).distanceSquared;
      if (distance >= best) continue;
      best = distance;
      closest = i;
    }
    return closest;
  }

  void reset() {
    run = createRun();
    selectedPad = null;
    trainSelected = false;
    hoverPad = null;
    if (mission.usesSaltlandTerrain) {
      overview();
    } else {
      focusAt(_departureCenter);
      zoom = _departureZoom;
    }
    buildGun = Gun.repeater;
    _pendingSteps = 0;
    _hud = 0;
    _simulationSpeed = 1;
    _hullDamageUntil = 0;
    _hullLoss = 0;
    _terminalDamageUntil = 0;
    _terminalLoss = 0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (run.paused || run.terminal || helpOpen) {
      cancelCameraMotion();
    } else {
      _advanceCamera(dt);
    }
    if (!run.paused && !helpOpen) {
      clock += dt;
      // Sustain 3× at 30 FPS. Give unusually slow frames a bounded budget
      // and keep fractional progress without carrying missed work forward.
      final requested = math.min(dt, .085) * simulationSpeed * _simulationRate;
      _pendingSteps += math.min(requested, _maxStepsPerFrame);
      final steps = _pendingSteps.floor();
      _pendingSteps -= steps;
      final hullBefore = run.trainHull;
      final terminalBefore = run.integrity;
      for (var step = 0; step < steps; step++) {
        run.tick(1 / _simulationRate);
      }
      final lost = hullBefore - run.trainHull;
      if (lost > 0) {
        _hullLoss = recentHullDamage + lost;
        _hullDamageUntil = clock + 1.65;
        _hud = 1;
      }
      final terminalLost = terminalBefore - run.integrity;
      if (terminalLost > 0) {
        _terminalLoss = recentTerminalDamage + terminalLost;
        _terminalDamageUntil = clock + 1.65;
        _hud = 1;
      }
    }
    _audioFrame += dt;
    if (_audioFrame >= 1 / 30) {
      _audioFrame %= 1 / 30;
      onAudioFrame?.call();
    }
    _hud += dt;
    if (_hud >= (compact ? .10 : .07)) {
      _hud = 0;
      onFrame();
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (magnification <= 0) return;
    canvas.save();
    canvas.clipRect(Offset.zero & Size(canvasSize.x, canvasSize.y));
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(magnification);
    _drawGrid(canvas);
    final plate = _mapPlate ??= _createMapPlate();
    final image = _webMapPlate;
    if (image == null) {
      canvas.drawPicture(plate);
    } else {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        _webMapBounds,
        _webMapPaint,
      );
    }
    if (mission.sluice != null) {
      if (mission.usesSaltlandTerrain) {
        _floodway(canvas);
      } else {
        _floodworks(canvas);
      }
    }
    if (mission.facilityPoint case final anchor?
        when mission.facility != null) {
      final ink = run.canUseFacility ? amber : scopeInk;
      final point = _controlMarker(anchor);
      _controlLeader(canvas, anchor, point, ink);
      _signalRing(canvas, point, 22, ink);
      _label(
        canvas,
        '${run.facilityLabel!.toUpperCase()}${compact ? '' : ' [G]'}',
        point - const Offset(0, 30),
        color: ink,
        size: 13,
        center: true,
      );
    }
    if (mission.switchPoint != null) _routeControl(canvas);
    _gate(canvas);
    if (mission.usesSectorRaids) _raidMarkers(canvas);
    if (!mission.usesSaltlandTerrain && zoom <= 1.15) _sectorMarkers(canvas);
    final view = Rect.fromPoints(
      toWorld(Offset.zero),
      toWorld(viewportCenter * 2),
    );
    for (final patch in run.incendiaryPatches) {
      if (view.inflate(patch.radius).contains(patch.at)) {
        _incendiaryGround(canvas, patch, reducedMotion);
      }
    }
    final activePad = padWithRange;
    if (activePad != null) {
      final tower = run.towers[activePad];
      final gun = tower?.kind ?? buildGun;
      final center = hardpoints[activePad];
      final radius = tower?.range ?? gun.range;
      if (view.overlaps(Rect.fromCircle(center: center, radius: radius))) {
        _range(
          canvas,
          center,
          radius,
          mortar: gun == Gun.mortar,
          highlightRoads: activePad != suggestedPad,
          selected: activePad == selectedPad,
        );
      }
    } else {
      if (trainGunCoverage case final coverage? when view.overlaps(coverage)) {
        _range(canvas, coverage.center, _trainGunRadius, selected: true);
      }
      if (trainRailGunCoverage case final coverage?
          when view.overlaps(coverage)) {
        final ink = scopeInk.withValues(alpha: .65);
        _signalRing(canvas, coverage.center, coverage.width / 2, ink);
        _label(
          canvas,
          'RAIL RANGE',
          coverage.topCenter,
          color: ink,
          center: true,
        );
      }
    }
    final detail = view.inflate(165);
    _railWarnings(canvas, detail);
    for (final wreck in run.railWrecks) {
      if (!detail.contains(wreck.at)) continue;
      final opacity = (wreck.remaining / RailWreck.fadeTime).clamp(0.0, 1.0);
      _drawRailConsist(
        canvas,
        wreck.kind,
        wreck.route,
        wreck.progress,
        dim.withValues(alpha: opacity * .65),
      );
    }
    final preview = placementPreview;
    for (var i = 0; i < hardpoints.length; i++) {
      if (i != preview?.$1 &&
          !run.towers.containsKey(i) &&
          detail.contains(hardpoints[i])) {
        _pad(canvas, i);
      }
    }
    for (final contact in run.contacts) {
      if (contact.pursuit != null &&
          detail.overlaps(
            Rect.fromPoints(
              contact.at,
              contact.demolitionTarget?.at ?? run.pursuitTarget(contact),
            ).inflate(24),
          )) {
        _pursuit(canvas, contact);
      }
    }

    // Keep the same depth order for silhouettes and overview markers.
    final showMarkers = compact && inOverview;
    _contacts(canvas, detail, airborne: false);
    if (showMarkers) _contactMarkers(canvas, airborne: false);
    if (detail.contains(run.train.$1) ||
        Operation.coachOffsets.asMap().keys.any(
          (i) => detail.contains(run.coachPose(i).$1),
        )) {
      _train(canvas);
    }
    if (showMarkers) _trainMarker(canvas);
    for (final pad in run.towers.keys) {
      if (detail.contains(hardpoints[pad])) _pad(canvas, pad);
    }
    if (preview case (final pad, final gun)
        when detail.contains(hardpoints[pad])) {
      _pad(canvas, pad, placement: gun);
    }
    final prompt = suggestedPad;
    if (prompt != null && detail.contains(hardpoints[prompt])) {
      _placementCue(canvas, prompt);
    }
    _contacts(canvas, detail, airborne: true);
    if (showMarkers) _contactMarkers(canvas, airborne: true);
    final activeRun = run;
    final scout = activeRun is FieldTutorial ? activeRun.scout : null;
    if (scout != null && detail.contains(scout.at)) {
      _tutorialTarget(canvas, scout.at);
    }

    for (final shot in run.rounds) {
      if (detail.overlaps(
        Rect.fromPoints(shot.endpoint, shot.origin).inflate(44),
      )) {
        _shot(canvas, shot);
      }
    }
    for (final effect in run.effects) {
      if (detail.contains(effect.at) ||
          (effect.from != null && detail.contains(effect.from!))) {
        _signal(canvas, effect);
      }
    }
    canvas.restore();
  }

  void _contacts(Canvas canvas, Rect visible, {required bool airborne}) {
    for (final contact in run.contacts) {
      if (contact.fliesAttackPass == airborne && visible.contains(contact.at)) {
        _contact(canvas, contact);
      }
    }
  }

  void _contactMarkers(Canvas canvas, {required bool airborne}) {
    final scale = 1 / magnification;
    final paint = Paint();
    final marked = <Offset>[];
    for (final unit in run.contacts) {
      if (!unit.alive ||
          unit.fliesAttackPass != airborne ||
          marked.any(
            (at) => (at - unit.at).distanceSquared < 100 * scale * scale,
          )) {
        continue;
      }
      marked.add(unit.at);
      canvas.drawCircle(unit.at, 5.8 * scale, paint..color = voidColor);
      canvas.drawCircle(
        unit.at,
        3.1 * scale,
        paint
          ..color = unit.onRails
              ? _railInk
              : unit.rearPursuit
              ? amber
              : red,
      );
    }
  }

  void _trainMarker(Canvas canvas) {
    final scale = 1 / magnification;
    final at = run.visibleTrainMarker;
    if (at == null) return;
    final (_, heading) = run.berthing ? run.coachPose(1) : run.train;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(heading);
    canvas.scale(scale);
    _plate(canvas, voidColor, [(-10, -5), (5, -5), (11, 0), (5, 5), (-10, 5)]);
    _plate(canvas, white, [(-8, -3), (5, -3), (9, 0), (5, 3), (-8, 3)]);
    canvas.restore();
  }

  ui.Picture _createMapPlate() {
    final plate = _recordMap();
    if (kIsWeb) unawaited(_rasterizeMapPlate(plate));
    return plate;
  }

  Future<void> _rasterizeMapPlate(ui.Picture plate) async {
    final bounds = _webMapBounds;
    final scale = math.min(1.25, 4096 / bounds.longestSide);
    final width = (bounds.width * scale).ceil();
    final height = (bounds.height * scale).ceil();
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(width / bounds.width, height / bounds.height)
      ..translate(-bounds.left, -bounds.top)
      ..drawPicture(plate);
    final raster = recorder.endRecording();
    try {
      final image = await raster.toImage(width, height);
      if (!identical(_mapPlate, plate)) {
        image.dispose();
        return;
      }
      _webMapPlate = image;
    } on Exception {
      // Keep the vector chart on browsers that cannot allocate this texture.
    } finally {
      raster.dispose();
    }
  }

  ui.Picture _recordMap() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, field.inflate(1700));
    _ground(canvas);
    canvas.save();
    _ChartTerrain(canvas, mission).paint();
    canvas.restore();
    if (mission.usesSaltlandTerrain) {
      _approach(
        canvas,
        approaches[0],
        const Offset(78, 117),
        'KNIFE CUT   /   INBOUND',
      );
      _approach(
        canvas,
        approaches[1],
        const Offset(84, 575),
        'SPILLWAY   /   INBOUND',
      );
      _rails(canvas, mission.track);
      _junction(canvas);
    } else {
      for (final route in approaches) {
        _approach(canvas, route, route.points.first, '');
      }
      final feeder = Paint()
        ..color = const Color(0xff6b332f)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      for (final entrance in mission.roadEntrances) {
        canvas.drawPath(
          entrance.path.alignment(to: entrance.path.lengths[2]),
          feeder,
        );
      }
      _rails(canvas, mission.track);
      if (mission.bypass case final bypass?) {
        _rails(canvas, bypass, from: mission.switchDistance, markDepot: false);
      }
    }
    return recorder.endRecording();
  }

  @override
  void onRemove() {
    _webMapPlate?.dispose();
    _webMapPlate = null;
    _mapPlate?.dispose();
    _mapPlate = null;
    for (final paragraph in _paragraphs.values) {
      paragraph.dispose();
    }
    _paragraphs.clear();
    super.onRemove();
  }

  void _drawGrid(Canvas canvas) {
    final view = Rect.fromPoints(
      toWorld(Offset.zero),
      toWorld(viewportCenter * 2),
    );
    final spacing = (100 / magnification / 100).ceil() * 100.0;
    final grid = Paint()
      ..color = const Color(0xff121417)
      ..strokeWidth = .6 / magnification;
    for (
      double x = (view.left / spacing).floor() * spacing;
      x <= view.right;
      x += spacing
    ) {
      canvas.drawLine(Offset(x, view.top), Offset(x, view.bottom), grid);
    }
    for (
      double y = (view.top / spacing).floor() * spacing;
      y <= view.bottom;
      y += spacing
    ) {
      canvas.drawLine(Offset(view.left, y), Offset(view.right, y), grid);
    }
  }

  void _ground(Canvas canvas) {
    final contours = _contours ??= _makeContours(mission);
    for (var i = 0; i < contours.length; i++) {
      canvas.drawPath(
        contours[i],
        Paint()
          ..color = i.isEven ? const Color(0xff11191b) : const Color(0xff0b1113)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i.isEven ? .84 : .61,
      );
    }
    if (!mission.usesSaltlandTerrain) return;
    for (final (name, at) in mission.sectors) {
      _label(
        canvas,
        name,
        at,
        color: const Color(0xff8c9096),
        size: mission.usesSaltlandTerrain ? 18 : 27,
        spacing: 3.6,
        center: true,
      );
    }
  }

  void _raidMarkers(Canvas canvas) {
    final mag = magnification;
    final viewport = Rect.fromPoints(
      toWorld(Offset.zero),
      toWorld(viewportCenter * 2),
    ).inflate(40 / mag);
    final stage = run.raidIndex;
    final upcoming = stage == null
        ? const <RaidEntrance>[]
        : mission.raidEntrances[stage].values;
    final reinforcement = run.roadReinforcement;
    final loadingEntrance = run.loadingEntrance;
    for (final source in mission.roadEntrances) {
      if (!viewport.contains(source.at)) continue;
      final supplyRaid = identical(source, loadingEntrance);
      final reopened = identical(source, reinforcement?.entrance);
      final current = supplyRaid || reopened || upcoming.contains(source);
      final opensIn = supplyRaid
          ? run.loadingOpensIn
          : reopened
          ? reinforcement!.opensIn(run.elapsed)
          : run.raidOpensIn;
      final tint = current
          ? (opensIn == 0 ? red : amber)
          : const Color(0xff58302c);
      final radius = current ? 10 / mag : 5 / mag;
      final shape = Path()
        ..addPolygon([
          source.at - Offset(0, radius),
          source.at + Offset(radius, 0),
          source.at + Offset(0, radius),
          source.at - Offset(radius, 0),
        ], true);
      canvas.drawPath(shape, Paint()..color = voidColor);
      canvas.drawPath(
        shape,
        Paint()
          ..color = tint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 / mag,
      );
      if (current) {
        final side = source.lane == Lane.upper ? -1.0 : 1.0;
        final label = switch ((supplyRaid, reopened, opensIn)) {
          (true, _, final double time) => 'REAR RAID IN ${time.ceil()}S',
          (_, true, final double time) => 'REINFORCEMENTS · ${time.ceil()}S',
          (_, _, null) => 'RAID ENTRY',
          (_, _, final double time) when time > 0 => 'RAID FORMING',
          _ => 'RAID ENTERING',
        };
        _screenTag(
          canvas,
          label,
          source.at + Offset(13 / mag, 11 * side / mag),
          color: tint,
          size: 11,
        );
      }
    }
    for (final arrival in run.rearArrivals) {
      _rearFeeder(
        canvas,
        arrival.entrance,
        arrival.remaining,
        arrival.opensIn(run.elapsed),
        viewport,
      );
    }
    if (run.reserveEntrance case final source?) {
      _rearFeeder(canvas, source, 2, run.reserveOpensIn, viewport);
    }
    if (run.nextRaidMarker case final position?
        when viewport.contains(position) && (run.distanceToRaid ?? 0) > 0) {
      final pin = position + Offset(0, -23 / mag);
      canvas.drawLine(
        position,
        pin,
        Paint()
          ..color = amber
          ..strokeWidth = 1 / mag,
      );
      _screenTag(
        canvas,
        'NEXT RAID',
        pin - Offset(0, 8 / mag),
        color: amber,
        size: 11,
        center: true,
      );
    }
  }

  void _rearFeeder(
    Canvas canvas,
    RaidEntrance source,
    int count,
    double? countdown,
    Rect viewport,
  ) {
    if (!viewport.contains(source.at)) return;
    final mag = magnification;
    final ink = countdown == 0 ? red : amber;
    canvas.drawPath(
      source.path.alignment(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3 / mag
        ..color = ink.withValues(alpha: .6),
    );
    final r = 9 / mag;
    final at = source.at;
    final marker = Path()
      ..addPolygon([
        at + Offset(-r, 0),
        at + Offset(0, -r),
        at + Offset(r, 0),
        at + Offset(0, r),
      ], true);
    canvas.drawPath(marker, Paint()..color = voidColor);
    canvas.drawPath(
      marker,
      Paint()
        ..color = ink
        ..strokeWidth = 1.4 / mag
        ..style = PaintingStyle.stroke,
    );
    final label = countdown == null || countdown <= 1
        ? 'REAR COLUMN  $count'
        : 'REAR COLUMN  $count  /  ${countdown.ceil()}S';
    _screenTag(
      canvas,
      label,
      at - Offset(0, 23 / mag),
      color: ink,
      size: 11,
      center: true,
    );
  }

  void _screenTag(
    Canvas canvas,
    String text,
    Offset at, {
    required Color color,
    double size = 12,
    bool center = false,
  }) {
    if (_smallOverview) return;
    final mag = magnification;
    final scale = desktopInterfaceScale(Size(canvasSize.x, canvasSize.y));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(1 / mag);
    _label(
      canvas,
      text,
      Offset.zero,
      color: color,
      size: size * scale,
      spacing: .8,
      center: center,
    );
    canvas.restore();
  }

  void _sectorMarkers(Canvas canvas) {
    final mag = magnification;
    final scale = desktopInterfaceScale(Size(canvasSize.x, canvasSize.y));
    for (final (index, (name, at)) in mission.sectors.indexed) {
      final anchor = _sectorPin(at);
      final pin = _controlMarker(anchor);
      final radius = (_smallOverview ? 4 : 11) * scale / mag;
      final tint = friendly.withValues(alpha: .92);
      _controlLeader(canvas, anchor, pin, tint);
      canvas.drawCircle(pin, radius, Paint()..color = voidColor);
      canvas.drawCircle(
        pin,
        radius,
        Paint()
          ..color = tint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / mag,
      );
      if (compact) {
        canvas.drawCircle(pin, 2 * scale / mag, Paint()..color = tint);
      } else {
        _screenTag(
          canvas,
          '${index + 5}',
          pin,
          color: tint,
          size: 11,
          center: true,
        );
      }
      _screenTag(
        canvas,
        name,
        pin + Offset(0, 23 * scale / mag),
        color: tint,
        size: 13,
        center: true,
      );
    }
  }

  void _routeControl(Canvas canvas) {
    final anchor = mission.switchPoint!;
    final point = _controlMarker(anchor);
    final route = run.track;
    final color = run.switchCommitted ? friendly : white;
    canvas.drawPath(
      route.alignment(from: mission.switchDistance),
      Paint()
        ..color = color.withValues(alpha: .48)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final radius = math.max(20.0, 9.0 / magnification);
    _controlLeader(canvas, anchor, point, color);
    _signalRing(canvas, point, radius, color);
    if (_smallOverview) return;
    _label(
      canvas,
      run.switchCommitted
          ? 'ROUTE COMMITTED'
          : '${run.routeName.toUpperCase()}${compact ? '' : '   [R]'}',
      point + Offset(0, -radius - 18),
      color: color,
      size: math.max(13.0, 8.0 / magnification),
      center: true,
    );
  }

  void _approach(Canvas canvas, RailPath route, Offset label, String title) {
    if (title.isNotEmpty) {
      _label(canvas, title, label, color: red, size: 14, spacing: 1.7);
    }
    final line = route.alignment();
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xff160a09)
        ..strokeWidth = 9
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xff7e332d)
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    final tint = Paint()
      ..color = red.withValues(alpha: .65)
      ..strokeWidth = 1.65
      ..style = PaintingStyle.stroke;
    for (var d = 14.0; d < route.total - 10; d += 96) {
      final (at, yaw) = route.sample(d);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(yaw);
      canvas.drawPath(
        Path()
          ..moveTo(-8, -5)
          ..lineTo(-1, 0)
          ..lineTo(-8, 5),
        tint,
      );
      canvas.drawPath(
        Path()
          ..moveTo(-1, -5)
          ..lineTo(6, 0)
          ..lineTo(-1, 5),
        tint,
      );
      canvas.restore();
    }
  }

  void _rails(
    Canvas canvas,
    RailPath transit, {
    double from = -65,
    bool markDepot = true,
  }) {
    final alignment = transit.alignment(from: from);
    canvas.drawPath(
      alignment,
      Paint()
        ..color = const Color(0xff111416)
        ..strokeWidth = 23
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    final nearRail = Path();
    final farRail = Path();
    final ties = Paint()
      ..strokeWidth = 1.65
      ..color = const Color(0xff555a5d);
    final steps = ((transit.total - from) / 8).ceil();
    for (var step = 0; step <= steps; step++) {
      final distance = math.min(transit.total, from + step * 8);
      final (at, yaw) = transit.sample(distance);
      final normal = Offset(-math.sin(yaw), math.cos(yaw));
      final near = at + normal * 4;
      final far = at - normal * 4;
      if (step == 0) {
        nearRail.moveTo(near.dx, near.dy);
        farRail.moveTo(far.dx, far.dy);
      } else {
        nearRail.lineTo(near.dx, near.dy);
        farRail.lineTo(far.dx, far.dy);
      }
      if (step.isEven) {
        canvas.drawLine(at - normal * 9, at + normal * 9, ties);
      }
    }
    final steel = Paint()
      ..color = const Color(0xffb2b6b7)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(nearRail, steel);
    canvas.drawPath(farRail, steel);
    if (!markDepot) return;
    _label(
      canvas,
      mission.from.toUpperCase(),
      transit.points.first - const Offset(0, 48),
      color: friendly,
      size: 12,
      center: true,
      spacing: 1.65,
    );
    canvas.drawRect(
      Rect.fromCenter(center: transit.points.first, width: 63, height: 37),
      Paint()
        ..color = const Color(0xff86878c)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.45,
    );
    if (!mission.usesSaltlandTerrain) return;
    _label(
      canvas,
      'EVACUATION LINE',
      const Offset(501, 320),
      color: const Color(0xffacacb0),
      size: 10,
      spacing: 1.45,
    );
  }

  void _junction(Canvas canvas) {
    final ink = Paint()
      ..color = red.withValues(alpha: .68)
      ..strokeWidth = 1.15
      ..style = PaintingStyle.stroke;
    final fork = interceptTurn;
    final leader = _path([
      fork - const Offset(0, 5),
      fork - const Offset(0, 24),
      fork - const Offset(-16, 40),
      fork - const Offset(-32, 40),
    ]);
    canvas.drawCircle(fork, 6, ink);
    canvas.drawPath(leader, ink);
    _label(
      canvas,
      'INTERCEPT POINT',
      fork + const Offset(39, -40),
      color: red,
      size: 10,
    );

    // The two gate-bound columns share the track bed after the junction.
    final finalApproach = approaches[Lane.upper.index];
    for (
      var d = finalApproach.total - 229;
      d < finalApproach.total - 31;
      d += 12
    ) {
      final a = finalApproach.sample(d).$1 + const Offset(0, 13);
      final b = finalApproach.sample(d + 5).$1 + const Offset(0, 13);
      canvas.drawLine(a, b, ink);
    }
    _label(
      canvas,
      'GATE ASSAULT',
      const Offset(1050, 380),
      color: red,
      size: 10,
    );
  }

  void _floodworks(Canvas canvas) {
    final center = mission.sluice!;
    final radius = Operation.floodworksRadius;
    final active = run.floodRemaining > 0;
    final boundary = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.drawPath(
      boundary,
      Paint()
        ..color = const Color(0xff5f9ec1).withValues(alpha: active ? .65 : .18)
        ..strokeWidth = 1.3
        ..style = PaintingStyle.stroke,
    );
    if (!active) return;
    canvas.save();
    canvas.clipPath(boundary);
    final channel = approaches[Lane.lower.index].alignment();
    canvas.drawPath(
      channel,
      Paint()
        ..color = const Color(0x884b9abd)
        ..strokeWidth = 44
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  void _floodway(Canvas canvas) {
    final sluice = mission.sluice!;
    final lane = approaches[Lane.lower.index];
    final flooded = run.floodRemaining > 0;
    final area = _path(lane.points.sublist(2, 6));
    const coldWater = Color(0xffa3c7e0);
    final tint = flooded ? coldWater : const Color(0xff898c94);
    canvas.drawPath(
      area,
      Paint()
        ..color = flooded ? const Color(0xb81b4968) : const Color(0x361e242a)
        ..strokeWidth = flooded ? 52 : 41
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    for (var d = floodStart + 3; d < floodEnd; d += 13) {
      final (p, yaw) = lane.sample(d);
      final side = Offset(-math.sin(yaw), math.cos(yaw));
      final shift = flooded ? math.sin(clock * 10 - d * .14) * 5 : 0.0;
      final width = flooded ? 26 : 22;
      final ink = Paint()
        ..color = tint.withValues(
          alpha: flooded ? .37 + .2 * math.sin(clock * 7 - d * .24) : .48,
        );
      for (final sign in [-1, 1]) {
        canvas.drawLine(
          p + side * (width * sign + shift),
          p + side * ((width + (flooded ? 7 : 5)) * sign + shift),
          ink,
        );
      }
    }
    final water = flooded
        ? coldWater
        : run.canFlood
        ? amber
        : dim;
    final outlet = lane.points[4] - const Offset(0, 28);
    final feed = Path()
      ..moveTo(sluice.dx, sluice.dy + 17)
      ..lineTo(sluice.dx, outlet.dy - 12)
      ..lineTo(outlet.dx, outlet.dy - 12)
      ..lineTo(outlet.dx, outlet.dy);
    canvas.drawPath(
      feed,
      Paint()
        ..color = water.withValues(alpha: flooded ? .80 : .32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = flooded ? 1.9 : 1.2,
    );
    final marker = _controlMarker(sluice);
    _controlLeader(canvas, sluice, marker, water);
    final box = Rect.fromCenter(center: marker, width: 27, height: 25);
    canvas.drawRect(box, Paint()..color = voidColor);
    _signalRing(canvas, marker, 15, water);
    final icon = Paint()
      ..color = water
      ..strokeWidth = 1.8;
    canvas.drawLine(
      marker + const Offset(-9, -5),
      marker + const Offset(9, -5),
      icon,
    );
    canvas.drawLine(
      marker + const Offset(-9, 4),
      marker + const Offset(9, 4),
      icon,
    );
    canvas.drawLine(
      marker + const Offset(-5, -7),
      marker + const Offset(-5, 7),
      icon,
    );
    canvas.drawLine(
      marker + const Offset(5, -7),
      marker + const Offset(5, 7),
      icon,
    );
    _label(
      canvas,
      flooded
          ? 'FLOODING'
          : run.canFlood
          ? 'OPEN FLOODGATE  G'
          : 'FLOODGATE',
      marker + const Offset(0, -27),
      color: water,
      size: 11,
      center: true,
    );
  }

  void _gate(Canvas canvas) {
    final tint = run.integrity < 42 ? red : friendly;
    canvas.save();
    canvas.translate(mission.exit.dx, mission.exit.dy);
    final (_, heading) = mission.berth.sample(0);
    canvas.rotate(heading);
    final roof = Path()
      ..addPolygon(const [
        Offset(0, -24),
        Offset(10, -33),
        Offset(65, -33),
        Offset(76, -22),
        Offset(76, 22),
        Offset(65, 33),
        Offset(10, 33),
        Offset(0, 24),
      ], true);
    canvas.drawPath(roof, Paint()..color = const Color(0xff1d1d1d));
    canvas.drawPath(
      roof,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff555555)
        ..strokeWidth = 1.6,
    );
    final seam = Paint()
      ..color = const Color(0xff353535)
      ..strokeWidth = 1.2;
    for (final x in [14.0, 30.0, 46.0, 62.0]) {
      canvas.drawLine(Offset(x, -29), Offset(x, 29), seam);
    }
    canvas.drawLine(const Offset(9, 0), const Offset(69, 0), seam);
    // A dark mouth across the incoming rail marks the roof's occlusion line.
    canvas.drawRect(
      const Rect.fromLTRB(-3, -14, 4, 14),
      Paint()..color = voidColor,
    );
    final jamb = Paint()
      ..color = tint
      ..strokeWidth = 2.5;
    canvas.drawLine(const Offset(0, -25), const Offset(0, -14), jamb);
    canvas.drawLine(const Offset(0, 14), const Offset(0, 25), jamb);
    for (var i = 0; i < 5; i++) {
      final y = -17.0 + i * 8;
      canvas.drawLine(
        Offset(67, y),
        Offset(71, y),
        Paint()
          ..color = run.integrity > i * 20 ? tint : rule
          ..strokeWidth = 2,
      );
    }
    canvas.restore();
    final marker = mission.exit;
    final mag = magnification;
    final screenX = origin.dx + marker.dx * mag;
    final canvasWidth = canvasSize.x;
    if (screenX < 0 || screenX > canvasWidth) return;
    final labelX = screenX.clamp(
      math.min(105.0, canvasWidth / 2),
      math.max(canvasWidth - 105, canvasWidth / 2),
    );
    final at = Offset((labelX - origin.dx) / mag, marker.dy);
    final gap = 43 + 17 / mag;
    _screenTag(
      canvas,
      mission.to.toUpperCase(),
      at - Offset(0, gap),
      color: tint,
      size: 12,
      center: true,
    );
    _screenTag(
      canvas,
      '${run.integrity}% INTEGRITY',
      at + Offset(0, gap),
      color: tint,
      size: 11,
      center: true,
    );
  }

  void _range(
    Canvas canvas,
    Offset center,
    double radius, {
    bool mortar = false,
    bool highlightRoads = false,
    bool selected = false,
  }) {
    final shape = _rangeShape(radius, mortar);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.drawPath(shape.coverage, _rangeShade);
    if (highlightRoads) {
      canvas.save();
      canvas.clipPath(shape.coverage);
      canvas.translate(-center.dx, -center.dy);
      for (final road in _approachInk) {
        canvas.drawPath(road, _rangeRoad);
      }
      for (final arrival in run.rearArrivals) {
        final route = arrival.entrance.path;
        canvas.drawPath(
          _rangeFeederInk[route] ??= route.alignment(),
          _rangeRoad,
        );
      }
      if (run.roadReinforcement case final arrival?) {
        final route = arrival.entrance.path;
        canvas.drawPath(
          _rangeFeederInk[route] ??= route.alignment(),
          _rangeRoad,
        );
      }
      canvas.restore();
    }
    if (selected) {
      canvas.drawPath(shape.grid, _rangeGrid);
      if (!reducedMotion && !run.paused && !run.terminal && !helpOpen) {
        final pulse = (clock % _rangePulsePeriod) / _rangePulsePeriod;
        final strength = math.min(1.0, pulse * 10) * (1 - pulse);
        final pulseRadius =
            shape.pulseStart + (radius - shape.pulseStart) * pulse;
        canvas.drawCircle(
          Offset.zero,
          pulseRadius,
          _rangePulse
            ..color = scopeInk.withValues(
              alpha: .32 * _rangeInkOpacity * strength,
            ),
        );

        canvas.save();
        canvas.rotate(
          2 * math.pi * (clock % _rangeSweepPeriod) / _rangeSweepPeriod,
        );
        canvas.drawPath(shape.sweep, _rangeSweep);
        canvas.drawPath(shape.beam, _rangeBeam);
        canvas.restore();
      }
    }
    if (mortar) canvas.drawCircle(Offset.zero, mortarMinimumRange, _rangeRim);
    canvas.drawPath(shape.rim, _rangeRim);
    canvas.restore();
  }

  void _placementCue(Canvas canvas, int index) {
    final at = hardpoints[index];
    final color = white.withValues(
      alpha: reducedMotion ? 1 : .82 + .16 * math.sin(clock * 3),
    );
    final leader = Path()
      ..moveTo(at.dx + 28, at.dy - 2)
      ..lineTo(at.dx + 45, at.dy - 15)
      ..lineTo(at.dx + 59, at.dy - 15);
    canvas.drawPath(
      leader,
      Paint()
        ..color = color
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke,
    );
    final active = run;
    final gun = active is FieldTutorial
        ? active.requestedGun ?? buildGun
        : buildGun;
    if (active is FieldTutorial) _tutorialTarget(canvas, at);
    _label(
      canvas,
      'PLACE ${gun.label.toUpperCase()}',
      at + const Offset(67, -15),
      size: 13,
      spacing: 1.3,
      color: color,
    );
  }

  void _tutorialTarget(Canvas canvas, Offset at) {
    final radius = math.max(28.0, 19 / magnification);
    final paint = Paint()
      ..color = amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 / magnification;
    final arc = Rect.fromCircle(center: at, radius: radius);
    for (var side = 0; side < 4; side++) {
      canvas.drawArc(arc, side * math.pi / 2 + .16, .96, false, paint);
    }
  }

  void _pad(Canvas canvas, int index, {Gun? placement}) {
    final at = hardpoints[index];
    final tower = run.towers[index];
    final active = selectedPad == index || hoverPad == index;
    final tint = tower == null
        ? (suggestedPad == index || active ? white : const Color(0xff8a8a8e))
        : tower.kind == Gun.arc
        ? (run.weaponsOnline ? arcInk : const Color(0xff8d8daf))
        : tower.kind.needsWeapons
        ? (run.weaponsOnline ? amber : const Color(0xffa08464))
        : friendly;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final outline = tower == null ? _emptyPadOutline : _occupiedPadOutline;
    canvas.drawPath(outline, Paint()..color = const Color(0xff111113));
    canvas.drawPath(
      outline,
      Paint()
        ..color = tint.withValues(alpha: active ? .95 : .61)
        ..strokeWidth = active ? 1.85 : 1.25
        ..style = PaintingStyle.stroke,
    );
    if (placement != null) {
      // Keep the outline legible in overview at the same map anchor.
      canvas.save();
      canvas.scale(math.max(1, .68 / magnification));
      if (!reducedMotion) canvas.rotate(clock * math.pi / 6);
      canvas.drawPicture(_placementGunPlan(placement));
      canvas.restore();
    } else if (tower == null) {
      final paint = Paint()
        ..color = tint
        ..strokeWidth = 1.35;
      canvas.drawLine(const Offset(-4, 0), const Offset(4, 0), paint);
      canvas.drawLine(const Offset(0, -4), const Offset(0, 4), paint);
    } else {
      _tower(canvas, tower, tint);
    }
    canvas.restore();
  }

  void _tower(Canvas canvas, Tower tower, Color tint) {
    if (!tower.assembling && !tower.recovering && !tower.refitting) {
      final mount = Paint()
        ..color = tint.withValues(alpha: .33)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(Offset.zero, 11, mount);
      for (final side in [-1.0, 1.0]) {
        canvas.drawLine(Offset(-3, side * 11), Offset(3, side * 11), mount);
      }
    }
    canvas.save();
    canvas.rotate(tower.aim);
    drawGunMark(
      canvas,
      tower.kind,
      tower.assembling || tower.recovering || tower.refitting
          ? tint.withValues(alpha: .38)
          : tint,
      recoil: reducedMotion ? 0 : _gunRecoil(tower.kind, tower.kick),
      charge: run.weaponsOnline || !tower.kind.needsWeapons ? tower.charge : 0,
      level: tower.level,
      phalanxRotation: tower.phalanxFiring
          ? (reducedMotion ? 0 : tower.phalanxRotation)
          : null,
    );
    canvas.restore();
    final service = tower.assembling || tower.recovering || tower.refitting;
    if (service || tower.hull < Tower.maxHull) {
      _label(
        canvas,
        tower.assembling
            ? 'SETUP ${tower.setupRemaining.ceil()}S'
            : tower.recovering
            ? 'RECOVER ${tower.recoveryRemaining.ceil()}S'
            : tower.refitting
            ? 'REFIT MK ${tower.level + 1} · ${tower.refitRemaining.ceil()}S'
            : '${tower.hull} HULL',
        const Offset(0, 24),
        color: service ? amber : red,
        size: 11,
        center: true,
      );
    }
    final driveAim =
        (tower.kind == Gun.phalanx ||
            tower.kind.supportsDriveAim && run.railOrder == Order.drive) &&
        !tower.assembling &&
        !tower.recovering &&
        !tower.refitting;
    if (driveAim) {
      final sight = Paint()..color = _driveInk;
      canvas.drawCircle(const Offset(-7, -13), 1.5, sight);
      canvas.drawCircle(const Offset(0, -13), 1.5, sight);
      canvas.drawCircle(const Offset(7, -13), 1.5, sight);
    }
    if (tower.lock case final target? when target.alive) {
      final drive = driveAim && !target.disabled;
      final point = (drive ? target.drivePoint : target.at) - tower.at;
      final ink = drive ? _driveInk : amber;
      final sight = Paint()
        ..color = ink.withValues(alpha: .66)
        ..strokeWidth = 1.35;
      canvas.drawLine(Offset.zero, point, sight);
      if (drive) {
        for (final side in [-1, 1]) {
          final marker = point + Offset(side * 6, 0);
          canvas.drawLine(
            marker - const Offset(0, 4),
            marker + const Offset(0, 4),
            sight,
          );
        }
      } else {
        canvas.drawCircle(point, 7, sight..style = PaintingStyle.stroke);
      }
    }
    if (tower.kind == Gun.tether && !tower.recovering && !tower.assembling) {
      final attached = run.contacts
          .where((unit) => unit.alive && unit.tetherOwner == tower)
          .length;
      for (var i = 0; i < tower.level; i++) {
        final x = (i - (tower.level - 1) / 2) * 5;
        canvas.drawRect(
          Rect.fromCenter(center: Offset(x, 14), width: 3, height: 2),
          Paint()..color = i < attached ? _tetherInk : _edgeSteel,
        );
      }
    }
    if (!tower.assembling &&
        !tower.recovering &&
        !tower.refitting &&
        tower.kind.needsWeapons &&
        run.weaponsOnline) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 21),
        -math.pi * .5,
        2 * math.pi * tower.charge,
        false,
        Paint()
          ..color = tint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7,
      );
    }
    if (tower.jammed) {
      _label(
        canvas,
        'JAM',
        const Offset(0, -26),
        color: red,
        size: 9,
        center: true,
      );
    }
  }

  void _train(Canvas canvas) {
    if (run.docked) return;
    final (at, yaw) = run.train;
    final clipped = run.distance >= run.track.total - 24;
    if (clipped) {
      final entrance = mission.exit;
      final (_, heading) = mission.berth.sample(0);
      final span = mission.chart.longestSide * 2;
      canvas.save();
      canvas.translate(entrance.dx, entrance.dy);
      canvas.rotate(heading);
      canvas.clipRect(Rect.fromLTRB(-span, -span, 0, span));
      canvas.rotate(-heading);
      canvas.translate(-entrance.dx, -entrance.dy);
    }
    final tint = run.weaponsOnline ? amber : friendly;
    Offset end(Offset center, double angle, double along) =>
        center + Offset(math.cos(angle), math.sin(angle)) * along;

    final coaches = [
      for (var i = 0; i < Operation.coachOffsets.length; i++) run.coachPose(i),
    ];
    var coupling = end(at, yaw, -12);
    final steel = Paint()
      ..color = _edgeSteel
      ..strokeWidth = 2;
    for (final (coach, heading) in coaches) {
      canvas.drawLine(coupling, end(coach, heading, 9.5), steel);
      coupling = end(coach, heading, -9.5);
    }

    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(yaw);
    canvas.drawPicture(_locomotivePlan);
    if (run.weaponsOnline) _drawWeaponsBus(canvas);
    canvas.restore();

    for (final (i, (coach, heading)) in coaches.indexed) {
      canvas.save();
      canvas.translate(coach.dx, coach.dy);
      canvas.rotate(heading);
      canvas.drawPicture(_coachPlans[i]);
      if (i == coaches.length - 1) _drawRoofSaddle(canvas);
      for (final hit in run.effects.reversed) {
        if (hit.coachIndex != i) continue;
        final alpha = (.78 * (1 - hit.age / .42)).clamp(0.0, 1.0);
        canvas.drawRect(
          _coachBounds,
          Paint()
            ..color = red.withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
        break;
      }
      canvas.restore();
    }
    final defense = run.trainDefense;
    final (rear, rearHeading) = coaches.last;
    canvas.save();
    canvas.translate(rear.dx, rear.dy);
    canvas.rotate(defense.headingFor(rearHeading));
    _drawRoofRepeater(
      canvas,
      weapons: run.weaponsOnline,
      recoil: reducedMotion ? 0 : defense.recoil,
    );
    canvas.restore();
    if (clipped) canvas.restore();
    final marker = run.visibleTrainMarker;
    if (marker == null) return;
    _screenTag(
      canvas,
      run.berthing
          ? 'BERTHING'
          : mission.usesSaltlandTerrain
          ? 'EVAC 07'
          : 'FREIGHT',
      marker +
          Offset(run.trainProgress < .06 ? 34 : 0, 12 + 12 / magnification),
      color: tint,
      size: 11,
      center: true,
    );
  }

  void _pursuit(Canvas canvas, Bogey unit) {
    if (unit.fliesAttackPass && unit.windup == 0) return;
    final target = unit.demolitionTarget?.at ?? run.pursuitTarget(unit);
    final delta = target - unit.at;
    final length = delta.distance;
    if (length <= 25) return;
    final heading = delta / length;
    final charge = (unit.windup / unit.attackWindup).clamp(0.0, 1.0);
    final ink = Paint()
      ..color = red.withValues(
        alpha: unit.windup > 0 ? .36 + charge * .59 : .48,
      )
      ..strokeWidth = unit.windup > 0 ? 1 + charge * .55 : 1;
    for (var d = 16.0; d < length - 12; d += 10) {
      canvas.drawLine(
        unit.at + heading * d,
        unit.at + heading * math.min(d + 4, length - 9),
        ink,
      );
    }
    if (unit.windup > 0) {
      _signalRing(canvas, target, 24 - charge * 10, red);
    }
  }

  void _contact(Canvas canvas, Bogey unit) {
    if (unit.onRails) {
      _railContact(canvas, unit);
      return;
    }
    final (at, yaw) = unit.pose;
    final color = unit.disabled
        ? const Color(0xffdaae7c)
        : unit.type == Contact.jammer
        ? const Color(0xfffaaba4)
        : red;
    final chosen = identical(run.priority, unit);
    if (unit.fliesAttackPass &&
        unit.pursuit != null &&
        !reducedMotion &&
        !unit.disabled) {
      final wake = Paint()
        ..color = color.withValues(alpha: .4)
        ..strokeWidth = 1.2;
      final tail = Offset.fromDirection(yaw, -10);
      for (final side in [-1, 1]) {
        final offset = Offset.fromDirection(yaw + math.pi / 2, side * 3.2);
        final start = at + tail + offset;
        canvas.drawLine(start, start + tail * 1.35, wake);
      }
    }
    _contactDriveDetails(canvas, unit, reducedMotion);
    if (run.isScreening(unit)) {
      canvas.drawCircle(
        at,
        shieldRadius,
        Paint()
          ..color = _screenInk.withValues(alpha: chosen ? .55 : .26)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
    if (chosen && unit.type == Contact.tender && unit.repairReserve > 0) {
      canvas.drawCircle(
        at,
        repairRadius,
        Paint()
          ..color = _repairInk.withValues(alpha: .32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
    }
    if (unit.demolitionTarget case final target?
        when identical(run.towers[target.pad], target)) {
      _signalRing(canvas, target.at, 23, red);
      canvas.drawLine(
        at,
        target.at,
        Paint()
          ..color = red.withValues(alpha: .75)
          ..strokeWidth = 1.4,
      );
    }
    if (run.isJamming(unit)) {
      final radius = 91.0;
      final field = Rect.fromCircle(center: at, radius: radius);
      canvas.drawCircle(
        at,
        radius,
        Paint()..color = color.withValues(alpha: .035),
      );
      final line = Paint()
        ..color = color.withValues(alpha: .25 + math.sin(clock * 5) * .06)
        ..strokeWidth = 1.15
        ..style = PaintingStyle.stroke;
      for (var i = 0; i < 24; i++) {
        canvas.drawArc(field, i * math.pi / 12, .071, false, line);
      }
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(yaw);
    canvas.scale(math.max(1, .84 / magnification));
    final double size = unit.type.radius;
    drawRadarContact(canvas, unit.type, color);
    _contactLamp(canvas, unit, color, reducedMotion);
    canvas.restore();
    final width = unit.type == Contact.armor ? 24.0 : 16.0;
    if (unit.hp < unit.maxHp || chosen || unit.type == Contact.armor) {
      final top = at - Offset(width / 2, size + 7);
      canvas.drawRect(
        Rect.fromLTWH(top.dx, top.dy, width, 2.4),
        Paint()..color = const Color(0xff4b4040),
      );
      canvas.drawRect(
        Rect.fromLTWH(top.dx, top.dy, width * unit.hullFraction, 2.4),
        Paint()..color = color,
      );
    }
    if (chosen) {
      _signalRing(canvas, at, size + 8, amber);
    }
    if (unit.suppressed > 0 && !unit.disabled) {
      _screenTag(
        canvas,
        'JAM OFF',
        at + const Offset(13, -17),
        color: arcInk,
        size: 10,
      );
    }
    if (!run.terminal &&
        (unit.windup > 0 ||
            unit.strafing ||
            unit.evading ||
            chosen ||
            mission.usesSectorRaids && zoom > 1.35)) {
      final charging = unit.windup > 0;
      _screenTag(
        canvas,
        unit.evading
            ? 'EVADING'
            : unit.strafing
            ? unit.demolitionTarget == null
                  ? 'STRAFING TRAIN'
                  : 'STRAFING GUN'
            : charging
            ? unit.fliesAttackPass
                  ? 'LINING UP'
                  : 'FIRING IN ${(unit.attackWindup - unit.windup).toStringAsFixed(1)}'
            : run.huntsTrain(unit)
            ? 'HUNTING TRAIN'
            : unit.scouting
            ? 'SCOUTING'
            : mission.usesSectorRaids
            ? '→ TERMINAL'
            : unit.type.label.toUpperCase(),
        at +
            Offset(
              17 + 7 / magnification,
              charging ? -size - 8 / magnification : size + 8 / magnification,
            ),
        color: charging || unit.evading || unit.strafing ? red : amber,
        size: 12,
      );
    }
  }

  void _shot(Canvas canvas, Round shot) {
    final bearing = shot.bearing;
    var origin = bearing == null || shot.roofMounted
        ? shot.origin
        : _muzzleAt(shot.origin, shot.gun, bearing, shot.mark);
    if (bearing != null && shot.gun == Gun.flechette) {
      origin += _bearing(shot.launchHeading + math.pi / 2) * shot.muzzleOffset;
    }
    if (shot.gun == Gun.flechette ||
        shot.gun == Gun.tether ||
        shot.gun == Gun.rocket ||
        shot.gun == Gun.phalanx) {
      _newProjectile(canvas, shot, origin, reducedMotion);
      return;
    }
    final point = Offset.lerp(origin, shot.endpoint, shot.fraction)!;
    final size = _shotScale(shot.mark);
    final ink = shot.roofMounted
        ? friendly
        : shot.order == Order.drive
        ? _driveInk
        : _weaponInk(shot.gun);
    final core = _shotCore(ink, shot.mark);
    final delta = shot.endpoint - origin;
    final heading = delta.distance == 0 ? Offset.zero : delta / delta.distance;
    if (shot.gun == Gun.mortar) {
      final t = shot.fraction;
      final mark = Paint()
        ..color = amber.withValues(alpha: .5 + .35 * t)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;
      final area = Rect.fromCircle(
        center: shot.endpoint,
        radius: mortarBlastRadius(shot.mark),
      );
      for (int i = 0; i < 4; i++) {
        canvas.drawArc(area, i * math.pi / 2, .46 + t * .7, false, mark);
      }
      final raised = point - Offset(0, 42 * math.sin(math.pi * t));
      canvas.drawLine(
        point,
        raised,
        Paint()..color = amber.withValues(alpha: .18),
      );
      canvas.drawCircle(
        raised,
        4.5 * size,
        Paint()..color = ink.withValues(alpha: .32),
      );
      canvas.drawCircle(raised, 2.85 * size, Paint()..color = core);
      return;
    }
    if (shot.gun == Gun.arc) return;
    final lance = shot.gun == Gun.lance;
    final tail =
        point -
        heading *
            math.min(
              (point - origin).distance,
              (lance ? 94 : 17) * math.sqrt(size),
            );
    final mantle = Paint()
      ..color = ink.withValues(alpha: lance ? .53 : .39)
      ..strokeWidth = (lance ? 6.0 : 3.5) * size;
    if (!reducedMotion || shot.mark > 1) canvas.drawLine(tail, point, mantle);
    canvas.drawLine(
      tail,
      point,
      Paint()
        ..color = core
        ..strokeWidth = (lance ? 2.7 : 1.65) * size,
    );
  }

  void _signal(Canvas canvas, Signal event) {
    if (event.cue == Cue.trainCritical) return;
    if (event.cue == Cue.trainRepeater) {
      if (event.age < .085) {
        final tip = event.at + Offset.fromDirection(event.heading, 6);
        canvas.drawLine(
          event.at,
          tip,
          Paint()
            ..color = friendly.withValues(alpha: 1 - event.age / .085)
            ..strokeWidth = 2.3,
        );
      }
      return;
    }
    final t = (event.age / event.life).clamp(0.0, 1.0);
    final opacity = 1 - t;
    if (event.from case final source? when event.cue == Cue.rearStrafe) {
      final front = Offset.lerp(source, event.at, t)!;
      final tail = Offset.lerp(source, event.at, math.max(0, t - .32))!;
      canvas.drawLine(
        tail,
        front,
        Paint()
          ..color = red.withValues(alpha: .94 - t * .32)
          ..strokeWidth = 2.1,
      );
      return;
    }
    if (event.from == null &&
        (event.cue == Cue.trainHit || event.cue == Cue.gunHit)) {
      return;
    }
    if (event.cue == Cue.railFire || event.cue == Cue.railCrash) {
      _railCombatEffect(canvas, event, t, reducedMotion);
      return;
    }
    if (event.cue == Cue.arcLink) {
      final from = event.from;
      if (from == null) return;
      final origin = event.gun == Gun.arc
          ? _muzzleAt(from, Gun.arc, event.heading, event.mark)
          : from;
      final delta = event.at - origin;
      final side = Offset(-delta.dy, delta.dx) / math.max(delta.distance, 1);
      final jagged = _path([
        origin,
        for (int i = 1; i < 8; i++)
          origin +
              delta * (i / 8) +
              side *
                  math.sin(i * 4 + (reducedMotion ? 0 : event.age * 24)) *
                  (i.isOdd ? 6 : 3),
        event.at,
      ]);
      final primary = event.gun == Gun.arc;
      final size = _shotScale(event.mark) * (primary ? 1 : .73);
      final electric = Paint()
        ..color = arcInk.withValues(alpha: opacity * .72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.3 * size;
      canvas.drawPath(jagged, electric);
      electric
        ..color = _shotCore(arcInk, event.mark).withValues(alpha: opacity)
        ..strokeWidth = 1.15 * size;
      canvas.drawPath(jagged, electric);
      return;
    }
    if (event.cue == Cue.mortarImpact) {
      _mortarDust(
        canvas,
        event.at,
        t,
        reducedMotion,
        mortarBlastRadius(event.mark),
      );
      return;
    }
    if (event.cue == Cue.rocketImpact) {
      _rocketBurst(canvas, event, t, reducedMotion);
      return;
    }
    if (event.cue == Cue.tetherLatch ||
        event.cue == Cue.repairLink ||
        event.cue == Cue.screenHit ||
        event.cue == Cue.ramSurge) {
      final ink = switch (event.cue) {
        Cue.tetherLatch => _tetherInk,
        Cue.repairLink => _repairInk,
        Cue.screenHit => _screenInk,
        _ => _rocketInk,
      };
      if (event.from case final from?
          when event.cue == Cue.repairLink || event.cue == Cue.screenHit) {
        canvas.drawLine(
          from,
          event.at,
          Paint()
            ..color = ink.withValues(alpha: opacity * .55)
            ..strokeWidth = 1.4,
        );
      }
      _signalRing(
        canvas,
        event.at,
        reducedMotion ? 17 : 13 + 8 * t,
        ink.withValues(alpha: opacity),
      );
      return;
    }
    if (event.gun != null &&
        (event.cue == Cue.repeater ||
            event.cue == Cue.lance ||
            event.cue == Cue.mortar ||
            event.cue == Cue.arc ||
            event.cue == Cue.flechette ||
            event.cue == Cue.tether ||
            event.cue == Cue.rocket ||
            event.cue == Cue.phalanx)) {
      _muzzleFlash(canvas, event, opacity, reducedMotion);
      return;
    }
    final contactEffect =
        event.cue == Cue.hit ||
        event.cue == Cue.kill ||
        event.cue == Cue.disable;
    if (contactEffect) _contactImpact(canvas, event, t, reducedMotion);
    if (event.cue == Cue.hit) return;
    if (!const {
      Cue.build,
      Cue.upgrade,
      Cue.recover,
      Cue.supplies,
      Cue.kill,
      Cue.disable,
      Cue.breach,
      Cue.trainHit,
      Cue.gunHit,
    }.contains(event.cue)) {
      return;
    }
    if (event.from case final origin?
        when event.cue == Cue.trainHit || event.cue == Cue.gunHit) {
      final beam = math.max(0.0, 1 - event.age / .24);
      canvas.drawLine(
        origin,
        event.at,
        Paint()
          ..color = red.withValues(alpha: beam)
          ..strokeWidth = 3.2 * beam + .5,
      );
      canvas.drawLine(
        origin,
        event.at,
        Paint()
          ..color = white.withValues(alpha: beam * .9)
          ..strokeWidth = 1,
      );
    }
    final hostile =
        event.cue == Cue.breach ||
        event.cue == Cue.trainHit ||
        event.cue == Cue.gunHit;
    final construction =
        event.cue == Cue.build ||
        event.cue == Cue.upgrade ||
        event.cue == Cue.recover ||
        event.cue == Cue.supplies;
    final tint = construction
        ? friendly
        : hostile
        ? red
        : amber;
    final heavy = event.heavy || event.cue == Cue.breach;
    final radius = heavy ? 43.0 : 22.0;
    final paint = Paint()
      ..color = tint.withValues(alpha: opacity * .75)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    if (!contactEffect && !hostile) {
      canvas.drawCircle(event.at, 5 + radius * (reducedMotion ? 1 : t), paint);
    }
    final fragments = reducedMotion || contactEffect ? 0 : (heavy ? 8 : 4);
    for (var i = 0; i < fragments; i++) {
      final angle = 2.4 * i + event.at.dx;
      final travel = (radius + (i % 3) * 11) * t;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        event.at + direction * travel,
        event.at + direction * (travel + 7 * opacity),
        paint,
      );
    }
    if (event.cue == Cue.disable) {
      _label(
        canvas,
        'DRIVE OUT',
        event.at - Offset(0, 27 + t * 13),
        color: amber.withValues(alpha: opacity),
        size: 11,
        center: true,
      );
    } else if (event.value != 0) {
      final note = switch (event.cue) {
        Cue.trainHit => '${event.value} TRAIN HULL',
        Cue.gunHit => '${event.value} GUN HULL',
        Cue.breach => '${event.value} GATE',
        _ => event.value > 0 ? '+${event.value}' : '${event.value}',
      };
      _label(
        canvas,
        note,
        event.at - Offset(0, 14 + t * 24),
        color: tint.withValues(alpha: opacity),
        size: 11,
        center: true,
      );
    }
  }

  void _label(
    Canvas canvas,
    String value,
    Offset at, {
    required Color color,
    double size = 11,
    double spacing = 1.2,
    bool center = false,
  }) {
    final key = (value, color, size, spacing, center);
    final paragraph = _paragraphs[key] ?? _createParagraph(key);
    canvas.drawParagraph(paragraph, at - Offset(center ? 155 : 0, size * .52));
  }

  ui.Paragraph _createParagraph((String, Color, double, double, bool) key) {
    final (value, color, size, spacing, center) = key;
    if (_paragraphs.length >= 256) {
      _paragraphs.remove(_paragraphs.keys.first)?.dispose();
    }
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: center ? TextAlign.center : TextAlign.left,
              fontFamily: consoleUiFont,
              fontSize: size,
              fontWeight: FontWeight.w500,
            ),
          )
          ..pushStyle(ui.TextStyle(color: color, letterSpacing: spacing))
          ..addText(value);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: 310));
    _paragraphs[key] = paragraph;
    return paragraph;
  }

  void _signalRing(Canvas canvas, Offset point, double radius, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    final orbit = Rect.fromCircle(center: point, radius: radius);
    for (var quadrant = 0; quadrant < 4; quadrant++) {
      canvas.drawArc(orbit, quadrant * math.pi / 2 + .23, .95, false, paint);
    }
  }
}

Path _path(List<Offset> points) => Path()..addPolygon(points, false);

final _emptyPadOutline = _octagon(Offset.zero, 15);
final _occupiedPadOutline = _octagon(Offset.zero, 18);

Path _octagon(Offset at, double size) => Path()
  ..addPolygon([
    for (var i = 0; i < 8; i++)
      at +
          Offset(
                math.cos((i + .5) * math.pi / 4),
                math.sin((i + .5) * math.pi / 4),
              ) *
              size,
  ], true);

List<Path> _makeContours(Mission mission) {
  final area = mission.chart;
  final authoredOrigin = mission.authoredTrack.points.first;
  final relief = _missionRelief[mission.id] ?? const <_Relief>[];
  double height(double x, double y) {
    final wx = x + 29 * math.sin(y * .019) + 14 * math.sin((x + y) * .032);
    final wy = y + 25 * math.sin(x * .013) + 13 * math.sin((x - y) * .029);
    double ridge(
      double cx,
      double cy,
      double long,
      double short,
      double angle,
      double elevation,
    ) {
      final dx = wx - cx;
      final dy = wy - cy;
      final u = (dx * math.cos(angle) + dy * math.sin(angle)) / long;
      final v = (-dx * math.sin(angle) + dy * math.cos(angle)) / short;
      return elevation * math.exp(-(u * u + v * v));
    }

    if (!mission.usesSaltlandTerrain) {
      final localX = x / mission.longitudinalScale - authoredOrigin.dx;
      final localY = y - authoredOrigin.dy;
      var height = .21 * math.sin(localX * .018 + localY * .023);
      for (final (cx, cy, long, short, angle, altitude) in relief) {
        final dx = localX - cx;
        final dy = localY - cy;
        final u = (dx * math.cos(angle) + dy * math.sin(angle)) / long;
        final v = (-dx * math.sin(angle) + dy * math.cos(angle)) / short;
        height += altitude * math.exp(-(u * u + v * v));
      }
      return height;
    }

    return ridge(132, -5, 260, 67, .23, 7.9) +
        ridge(621, 60, 350, 72, -.24, 7.7) +
        ridge(890, 65, 194, 42, .51, 4.5) +
        ridge(1132, 156, 210, 76, -.83, 8.1) +
        ridge(533, 263, 161, 47, -.12, 4.3) +
        ridge(951, 441, 169, 59, .54, 4.4) +
        ridge(154, 683, 257, 86, .23, 7.3) +
        ridge(1052, 701, 338, 103, -.19, 7.3) +
        ridge(607, 682, 123, 50, -.43, 3.1) +
        .23 * math.sin(x * .057 + y * .037) +
        .25 * math.sin(y * .041 - x * .049);
  }

  final step = area == field ? 12 : 21;
  final bounds = area.inflate(1540);
  final matrix = [
    for (double y = bounds.top; y <= bounds.bottom + step; y += step)
      [
        for (double x = bounds.left; x <= bounds.right + step; x += step)
          height(x, y),
      ],
  ];
  return [
    for (var level = 1.2; level < 10.8; level += 1.65)
      terrainContour(matrix, level, step).shift(bounds.topLeft),
  ];
}

Path terrainContour(List<List<double>> data, double level, int step) {
  final result = Path();
  for (var y = 0; y < data.length - 1; y++) {
    for (var x = 0; x < data[y].length - 1; x++) {
      final values = [
        data[y][x],
        data[y][x + 1],
        data[y + 1][x + 1],
        data[y + 1][x],
      ];
      if (values.every((height) => height < level) ||
          values.every((height) => height >= level)) {
        continue;
      }
      final corners = [
        Offset(x * step.toDouble(), y * step.toDouble()),
        Offset((x + 1) * step.toDouble(), y * step.toDouble()),
        Offset((x + 1) * step.toDouble(), (y + 1) * step.toDouble()),
        Offset(x * step.toDouble(), (y + 1) * step.toDouble()),
      ];
      Offset? last;
      for (var i = 0; i < 4; i++) {
        final next = (i + 1) % 4;
        if ((values[i] >= level) == (values[next] >= level)) continue;
        final point = Offset.lerp(
          corners[i],
          corners[next],
          (level - values[i]) / (values[next] - values[i]),
        )!;
        if (last == null) {
          last = point;
        } else {
          result
            ..moveTo(last.dx, last.dy)
            ..lineTo(point.dx, point.dy);
          last = null;
        }
      }
    }
  }
  return result;
}
