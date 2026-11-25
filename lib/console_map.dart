import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import 'display_scale.dart';
import 'operation.dart';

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

class ConsoleMap extends FlameGame {
  ConsoleMap(
    this.onFrame, {
    Operation Function()? createRun,
    this.compact = false,
  }) : createRun = createRun ?? Operation.new {
    run = this.createRun();
    if (mission != saltland) {
      zoom = 5.2;
      cameraCenter = run.train.$1 + const Offset(95, -30);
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
  double get maxZoom => mission == saltland ? 3.6 : 7.2;
  final VoidCallback onFrame;
  final bool compact;
  List<Path>? _contours;
  int? selectedPad;
  int? hoverPad;
  Gun buildGun = Gun.repeater;
  bool helpOpen = false;
  bool fast = false;
  ui.Picture? _mapPlate;
  double clock = 0;
  double zoom = 1;
  Offset _panVelocity = Offset.zero;
  late Offset cameraCenter;

  int? get suggestedPad {
    if (run.phase != Phase.staging) return null;
    if (!run.towers.keys.any((pad) => pad.isEven)) return 0;
    if (!run.towers.keys.any((pad) => pad.isOdd)) return 1;
    return null;
  }

  double _hud = 0;
  double _pending = 0;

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

  void overview() {
    stopPanGlide();
    zoom = 1;
    cameraCenter = field.center;
  }

  void focusAt(Offset at) {
    stopPanGlide();
    zoom = mission == saltland ? 2.5 : 5.2;
    if (mission == saltland) {
      recenter(at);
    } else {
      cameraCenter = at;
    }
  }

  void zoomAt(double factor, Offset at) => moveCamera(at, scale: factor);

  void pan(Offset delta) => moveCamera(viewportCenter, travel: delta);

  void moveCamera(Offset at, {double scale = 1, Offset travel = Offset.zero}) {
    if (magnification <= 0) return;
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

  bool focusSectorAt(Offset at) {
    if (mission == saltland || zoom > 1.15) return false;
    final selected = mission.sectors
        .where((sector) => ((sector.$2 - at) * magnification).distance < 34)
        .firstOrNull;
    if (selected == null) return false;
    focusAt(selected.$2);
    return true;
  }

  void recenter(Offset center) {
    if (magnification <= 0) return;
    if (mission != saltland && zoom > 1) {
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
    stopPanGlide();
    recenter(cameraCenter);
  }

  int? padAt(Offset at, {bool touch = false}) {
    int? closest;
    final radius = touch ? math.max(29.0, 22 / magnification) : 29.0;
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
    hoverPad = null;
    if (mission == saltland) {
      overview();
    } else {
      focusAt(run.train.$1 + const Offset(95, -30));
    }
    buildGun = Gun.repeater;
    _pending = 0;
    _hud = 0;
    fast = false;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (run.paused || run.terminal || helpOpen) {
      stopPanGlide();
    } else {
      _advancePanGlide(dt);
    }
    if (!run.paused && !helpOpen) {
      clock += dt;
      _pending += math.min(dt, .085) * (fast ? 2 : 1);
      const step = 1 / 90;
      while (_pending >= step) {
        run.tick(step);
        _pending -= step;
      }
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
    canvas.drawPicture(_mapPlate ??= _recordMap());
    _scopeRings(canvas);
    if (mission.sluice != null) {
      if (mission == saltland) {
        _floodway(canvas);
      } else {
        _floodworks(canvas);
      }
    }
    if (mission.facilityPoint case final point? when mission.facility != null) {
      final ink = run.canUseFacility ? amber : scopeInk;
      _brace(canvas, point, 22, ink);
      _label(
        canvas,
        '${run.facilityLabel!.toUpperCase()} [G]',
        point - const Offset(0, 30),
        color: ink,
        size: 13,
        center: true,
      );
    }
    if (mission.switchPoint != null) _routeControl(canvas);
    _gate(canvas);
    if (mission.usesSectorRaids) _raidMarkers(canvas);
    if (mission != saltland && zoom <= 1.15) _sectorMarkers(canvas);
    final view = Rect.fromPoints(
      toWorld(Offset.zero),
      toWorld(viewportCenter * 2),
    );
    final activePad = hoverPad ?? selectedPad ?? suggestedPad;
    if (activePad != null &&
        view.inflate(285).contains(hardpoints[activePad])) {
      _range(canvas, activePad, suggested: activePad == suggestedPad);
    }
    final detail = view.inflate(165);
    for (var i = 0; i < hardpoints.length; i++) {
      if (detail.contains(hardpoints[i])) _pad(canvas, i);
    }
    final prompt = suggestedPad;
    if (prompt != null && detail.contains(hardpoints[prompt])) {
      _placementCue(canvas, prompt);
    }
    for (final contact in run.contacts) {
      if (contact.pursuit != null &&
          detail.overlaps(
            Rect.fromPoints(contact.at, run.pursuitTarget(contact)).inflate(24),
          )) {
        _pursuit(canvas, contact);
      }
    }
    for (final contact in run.contacts) {
      if (detail.contains(contact.at)) _contact(canvas, contact);
    }
    if (detail.contains(run.train.$1)) _train(canvas);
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

  void _scopeRings(Canvas canvas) {
    final center = run.train.$1;
    final scale = magnification;
    final stroke = Paint()
      ..color = scopeInk.withValues(alpha: .25)
      ..strokeWidth = .75 / scale
      ..style = PaintingStyle.stroke;
    for (final baseRadius in [100.0, 200.0, 400.0]) {
      if (baseRadius * scale < 48) continue;
      final ring = Rect.fromCircle(center: center, radius: baseRadius);
      for (var segment = 0; segment < 4; segment++) {
        canvas.drawArc(ring, segment * math.pi / 2 + .12, 1.31, false, stroke);
        final axis = Offset.fromDirection(segment * math.pi / 2);
        canvas.drawLine(
          center + axis * (baseRadius - 4 / scale),
          center + axis * (baseRadius + 4 / scale),
          stroke,
        );
      }
    }
  }

  ui.Picture _recordMap() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, field.inflate(1700));
    _ground(canvas);
    if (mission == saltland) {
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
      for (final pair in mission.raidEntrances) {
        for (final entrance in pair.values) {
          canvas.drawPath(_path(entrance.path.points.take(3).toList()), feeder);
        }
      }
      _terrainLandmark(canvas);
      _rails(canvas, mission.track);
      if (mission.bypass case final bypass?) {
        _rails(canvas, bypass, markDepot: false);
      }
      if (mission == switchyard ||
          mission == viaduct ||
          mission.id == 'freight-belt') {
        _districtStructures(canvas);
      }
    }
    return recorder.endRecording();
  }

  @override
  void onRemove() {
    _mapPlate?.dispose();
    _mapPlate = null;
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
    final contours = _contours ??= _makeContours(field);
    for (var i = 0; i < contours.length; i++) {
      canvas.drawPath(
        contours[i],
        Paint()
          ..color = i.isEven ? const Color(0xff11191b) : const Color(0xff0b1113)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i.isEven ? .84 : .61,
      );
    }
    if (mission != saltland) return;
    for (final (name, at) in mission.sectors) {
      _label(
        canvas,
        name,
        at,
        color: const Color(0xff8c9096),
        size: mission == saltland ? 18 : 27,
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
    final active = run.raidIndex;
    final countdown = run.raidOpensIn;
    for (final (stage, pair) in mission.raidEntrances.indexed) {
      for (final source in pair.values) {
        if (!viewport.contains(source.at)) continue;
        final supplyRaid = identical(source, run.loadingEntrance);
        final current = stage == active || supplyRaid;
        final opensIn = supplyRaid ? run.loadingOpensIn : countdown;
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
          _screenTag(
            canvas,
            supplyRaid
                ? 'REAR RAID IN ${opensIn!.ceil()}S'
                : opensIn == null
                ? 'RAID ENTRY'
                : opensIn > 0
                ? 'RAID FORMING'
                : 'RAID ENTERING',
            source.at + Offset(13 / mag, 11 * side / mag),
            color: tint,
            size: 11,
          );
        }
      }
    }
    if (run.rearEntrance case final source?) {
      _rearFeeder(canvas, source, run.rearRemaining, run.rearOpensIn, viewport);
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
      final pin = at - Offset(0, 13 * scale / mag);
      final radius = 11 * scale / mag;
      final tint = friendly.withValues(alpha: .92);
      canvas.drawCircle(pin, radius, Paint()..color = voidColor);
      canvas.drawCircle(
        pin,
        radius,
        Paint()
          ..color = tint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / mag,
      );
      _screenTag(
        canvas,
        '${index + 5}',
        pin,
        color: tint,
        size: 11,
        center: true,
      );
      _screenTag(
        canvas,
        name,
        at + Offset(0, 10 * scale / mag),
        color: tint,
        size: 13,
        center: true,
      );
    }
  }

  void _terrainLandmark(Canvas canvas) {
    if (mission == switchyard || mission == viaduct) return;
    final runTrack = mission.track;
    final center = runTrack.sample(runTrack.total * .52).$1;
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..color = const Color(0xff36434c);
    switch (mission.id) {
      case 'salt-causeway':
      case 'long-grade':
      case 'cinder-pass':
        final width = mission.id == 'salt-causeway' ? 250.0 : 133.0;
        for (final side in [-1.0, 1.0]) {
          for (final band in [0, 1, 2]) {
            final bank = Path();
            for (var d = .12; d < .91; d += .027) {
              final (at, heading) = runTrack.sample(runTrack.total * d);
              final normal = Offset.fromDirection(heading + math.pi / 2);
              final point =
                  at +
                  normal *
                      side *
                      (width +
                          band * 25 +
                          math.sin(d * 27 + side) * (12 + band * 5));
              if (d == .12) {
                bank.moveTo(point.dx, point.dy);
              } else {
                bank.lineTo(point.dx, point.dy);
              }
            }
            canvas.drawPath(bank, outline);
          }
        }
      case 'black-tunnel':
        final bore = runTrack.alignment(from: runTrack.total * .24);
        for (final metric in bore.computeMetrics()) {
          final underground = metric.extractPath(0, runTrack.total * .52);
          canvas.drawPath(
            underground,
            Paint()
              ..color = const Color(0xff1d242a)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 80,
          );
          canvas.drawPath(
            underground,
            Paint()
              ..color = const Color(0xff080a0c)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 75,
          );
        }
        for (final fraction in [.24, .76]) {
          final (at, heading) = runTrack.sample(runTrack.total * fraction);
          canvas.save();
          canvas.translate(at.dx, at.dy);
          canvas.rotate(heading);
          canvas.drawRect(const Rect.fromLTWH(-12, -43, 24, 86), outline);
          canvas.restore();
        }
      case 'dry-docks':
      case 'floodworks':
        final water = Path()
          ..addPolygon([
            center + const Offset(-580, 84),
            center + const Offset(-390, 210),
            center + const Offset(-130, 210),
            center + const Offset(-90, 320),
            center + const Offset(543, 330),
            center + const Offset(566, 131),
            center + const Offset(200, 128),
            center + const Offset(130, 82),
          ], true);
        canvas.drawPath(water, Paint()..color = const Color(0xff0b1821));
        canvas.drawPath(water, outline);
        for (final x in [-295.0, -200.0, 65.0, 160.0, 386.0]) {
          canvas.drawRect(
            Rect.fromLTWH(center.dx + x, center.dy + 146, 34, 96),
            Paint()..color = const Color(0xff172129),
          );
          canvas.drawRect(
            Rect.fromLTWH(center.dx + x, center.dy + 146, 34, 96),
            outline,
          );
        }
      case 'relay-ridge':
      case 'blackout-terminal':
        final site = mission.facilityPoint!;
        for (final radius in [48.0, 80.0, 136.0]) {
          canvas.drawArc(
            Rect.fromCircle(center: site, radius: radius),
            math.pi * 1.13,
            math.pi * 1.7,
            false,
            outline,
          );
        }
        canvas.drawPath(_octagon(site, 34), outline);
      case 'aster-station':
        final exit = mission.exit;
        for (final y in [-128.0, -92.0, 90.0, 126.0]) {
          final rect = Rect.fromLTWH(exit.dx - 184, exit.dy + y, 260, 19);
          canvas.drawRect(rect, outline);
        }
        canvas.drawCircle(exit, 181, outline);
      default:
        break;
    }
  }

  void _districtStructures(Canvas canvas) {
    final ink = Paint()
      ..color = const Color(0xff53585e)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    for (final (i, at)
        in mission.track.points.indexed
            .skip(1)
            .take(mission.track.points.length - 3)) {
      final sign = i.isOdd ? 1.0 : -1.0;
      final edge = at + Offset(0, sign * 96);
      final outline = Rect.fromCenter(center: edge, width: 125, height: 55);
      canvas.drawRect(outline, ink);
      for (var bay = 0; bay < 4; bay++) {
        final x = outline.left + 10 + bay * 29;
        canvas.drawRect(Rect.fromLTWH(x, outline.top + 8, 19, 39), ink);
      }
      canvas.drawLine(
        edge + Offset(-76, sign * 37),
        edge + Offset(76, sign * 37),
        ink,
      );
    }
    if (mission == viaduct) {
      for (final path in [mission.track, mission.bypass!]) {
        final start = path.points[3];
        final end = path.points[5];
        final cable = Path()
          ..moveTo(start.dx, start.dy + 57)
          ..quadraticBezierTo(
            (start.dx + end.dx) / 2,
            start.dy + 202,
            end.dx,
            end.dy + 57,
          );
        canvas.drawPath(cable, ink);
        for (var i = 0; i <= 6; i++) {
          final point = Offset.lerp(start, end, i / 6)!;
          canvas.drawLine(
            point + const Offset(0, 14),
            point + const Offset(0, 91),
            ink,
          );
        }
      }
    }
  }

  void _routeControl(Canvas canvas) {
    final point = mission.switchPoint!;
    final route = run.track;
    final color = run.switchCommitted ? friendly : amber;
    canvas.drawPath(
      route.alignment(from: mission.switchDistance),
      Paint()
        ..color = color.withValues(alpha: .48)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final radius = math.max(20.0, 9.0 / magnification);
    _brace(canvas, point, radius, color);
    _label(
      canvas,
      run.switchCommitted
          ? 'ROUTE COMMITTED'
          : run.bypass
          ? 'BYPASS   [R]'
          : 'DIRECT   [R]',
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
    final line = _path(route.points);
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

  void _rails(Canvas canvas, RailPath transit, {bool markDepot = true}) {
    final line = transit.alignment(from: markDepot ? -65 : 0);
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xff141416)
        ..strokeWidth = 28
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xffa0a0a3)
        ..strokeWidth = 10
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = const Color(0xff101012)
        ..strokeWidth = 6.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    final ties = Paint()
      ..strokeWidth = 1
      ..color = const Color(0xff5b5b60);
    for (var d = markDepot ? -60.0 : 0.0; d < transit.total; d += 10) {
      final (at, yaw) = transit.sample(d);
      final edge = Offset(-math.sin(yaw), math.cos(yaw)) * 9;
      canvas.drawLine(at + edge, at - edge, ties);
    }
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
    if (mission != saltland) return;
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
    final box = Rect.fromCenter(center: sluice, width: 27, height: 25);
    canvas.drawRect(box, Paint()..color = voidColor);
    _brace(canvas, sluice, 15, water);
    final icon = Paint()
      ..color = water
      ..strokeWidth = 1.8;
    canvas.drawLine(
      sluice + const Offset(-9, -5),
      sluice + const Offset(9, -5),
      icon,
    );
    canvas.drawLine(
      sluice + const Offset(-9, 4),
      sluice + const Offset(9, 4),
      icon,
    );
    canvas.drawLine(
      sluice + const Offset(-5, -7),
      sluice + const Offset(-5, 7),
      icon,
    );
    canvas.drawLine(
      sluice + const Offset(5, -7),
      sluice + const Offset(5, 7),
      icon,
    );
    _label(
      canvas,
      flooded
          ? 'FLOODING'
          : run.canFlood
          ? 'OPEN FLOODGATE  G'
          : 'FLOODGATE',
      sluice + const Offset(0, -27),
      color: water,
      size: 11,
      center: true,
    );
  }

  void _gate(Canvas canvas) {
    final tint = run.integrity < 42 ? red : friendly;
    canvas.save();
    canvas.translate(mission.exit.dx, mission.exit.dy);
    canvas.drawPath(
      Path()
        ..moveTo(-23, -39)
        ..lineTo(15, -39)
        ..lineTo(33, -21)
        ..lineTo(33, 21)
        ..lineTo(15, 39)
        ..lineTo(-23, 39)
        ..close(),
      Paint()..color = const Color(0xff151517),
    );
    final frame = Paint()
      ..color = tint
      ..strokeWidth = 2.5;
    canvas.drawLine(const Offset(-20, -41), const Offset(13, -41), frame);
    canvas.drawLine(const Offset(-20, 41), const Offset(13, 41), frame);
    canvas.drawLine(const Offset(29, -26), const Offset(29, 26), frame);
    for (var i = 0; i < 5; i++) {
      final y = -23.0 + i * 9;
      canvas.drawLine(
        Offset(20, y),
        Offset(20, y + 5),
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

  void _range(Canvas canvas, int index, {required bool suggested}) {
    final gun = run.towers[index]?.kind ?? buildGun;
    final color = gun == Gun.arc
        ? arcInk
        : gun.needsWeapons || suggested
        ? amber
        : white;
    final rect = Rect.fromCircle(
      center: hardpoints[index],
      radius: run.towers[index]?.range ?? gun.range,
    );
    canvas.drawOval(rect, Paint()..color = color.withValues(alpha: .046));
    final line = Paint()
      ..color = color.withValues(alpha: .38)
      ..strokeWidth = 1.15
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 40; i++) {
      canvas.drawArc(rect, i * math.pi / 20, .068, false, line);
    }
  }

  void _placementCue(Canvas canvas, int index) {
    final at = hardpoints[index];
    final color = amber.withValues(alpha: .82 + .16 * math.sin(clock * 3));
    _brace(canvas, at, 23, color);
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
    _label(
      canvas,
      'PLACE ${buildGun.label.toUpperCase()}',
      at + const Offset(67, -15),
      size: 13,
      spacing: 1.3,
      color: color,
    );
  }

  void _pad(Canvas canvas, int index) {
    final at = hardpoints[index];
    final tower = run.towers[index];
    final active = selectedPad == index || hoverPad == index;
    final tint = tower == null
        ? (suggestedPad == index
              ? amber
              : active
              ? white
              : const Color(0xff8a8a8e))
        : tower.kind == Gun.arc
        ? (run.weaponsOnline ? arcInk : const Color(0xff8d8daf))
        : tower.kind.needsWeapons
        ? (run.weaponsOnline ? amber : const Color(0xffa08464))
        : friendly;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final outline = _octagon(const Offset(0, 0), tower == null ? 15 : 18);
    canvas.drawPath(outline, Paint()..color = const Color(0xff111113));
    canvas.drawPath(
      outline,
      Paint()
        ..color = tint.withValues(alpha: active ? .95 : .61)
        ..strokeWidth = active ? 1.85 : 1.25
        ..style = PaintingStyle.stroke,
    );
    if (tower == null) {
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
    canvas.save();
    canvas.rotate(tower.aim);
    drawGunMark(
      canvas,
      tower.kind,
      tower.assembling || tower.recovering ? tint.withValues(alpha: .38) : tint,
      recoil: tower.kick * 26,
    );
    canvas.restore();
    if (tower.assembling || tower.recovering || tower.hull < Tower.maxHull) {
      final remaining = tower.assembling
          ? tower.setupRemaining
          : tower.recoveryRemaining;
      _label(
        canvas,
        tower.assembling
            ? 'SETUP ${remaining.ceil()}S'
            : tower.recovering
            ? 'RECOVER ${remaining.ceil()}S'
            : '${tower.hull} HULL',
        const Offset(0, 24),
        color: tower.assembling || tower.recovering ? amber : red,
        size: 11,
        center: true,
      );
    }
    if (tower.lock case final target? when target.alive) {
      canvas.drawLine(
        Offset.zero,
        target.at - tower.at,
        Paint()
          ..color = amber.withValues(alpha: .48)
          ..strokeWidth = 1.3,
      );
    }
    if (!tower.assembling &&
        !tower.recovering &&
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
    final (at, yaw) = run.train;
    final tint = run.weaponsOnline ? amber : friendly;
    final impact = run.trainHitFor > .32;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(yaw);
    final engine = Path()
      ..moveTo(-12, -7)
      ..lineTo(13, -7)
      ..lineTo(20, -3.5)
      ..lineTo(20, 3.5)
      ..lineTo(13, 7)
      ..lineTo(-12, 7)
      ..close();
    canvas.drawPath(engine, Paint()..color = impact ? red : tint);
    canvas.drawRect(
      const Rect.fromLTWH(11, -4.5, 3, 9),
      Paint()..color = const Color(0xff323235),
    );
    canvas.restore();
    Offset end(Offset center, double angle, double along) =>
        center + Offset(math.cos(angle), math.sin(angle)) * along;

    var coupling = end(at, yaw, -12);
    for (var i = 0; i < Operation.coachOffsets.length; i++) {
      final (coach, heading) = run.coachPose(i);
      final ink = Paint()..color = tint;
      canvas.drawLine(coupling, end(coach, heading, 9.5), ink..strokeWidth = 2);
      coupling = end(coach, heading, -9.5);
      canvas.save();
      canvas.translate(coach.dx, coach.dy);
      canvas.rotate(heading);
      final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-9.5, -6, 19, 12),
        const Radius.circular(2),
      );
      canvas.drawRRect(body, Paint()..color = const Color(0xff131315));
      canvas.drawRRect(
        body,
        ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7,
      );
      ink.style = PaintingStyle.fill;
      for (var j = 0; j < 3; j++) {
        canvas.drawRect(Rect.fromLTWH(-5.5 + j * 4, -2, 2, 4), ink);
      }
      canvas.restore();
    }
    _screenTag(
      canvas,
      run.docked
          ? 'DOCKED'
          : mission == saltland
          ? 'EVAC 07'
          : 'MERIDIAN',
      at +
          Offset(
            run.trainProgress < .06 && !run.docked ? 34 : 0,
            12 + 12 / magnification,
          ),
      color: tint,
      size: 11,
      center: true,
    );
  }

  void _pursuit(Canvas canvas, Bogey unit) {
    final target = run.pursuitTarget(unit);
    final delta = target - unit.at;
    final length = delta.distance;
    if (length <= 25) return;
    final heading = delta / length;
    final charge = unit.windup / prefire;
    final ink = Paint()
      ..color = red.withValues(alpha: unit.windup > 0 ? .95 : .48)
      ..strokeWidth = unit.windup > 0 ? 1.55 : 1;
    for (var d = 16.0; d < length - 12; d += 10) {
      canvas.drawLine(
        unit.at + heading * d,
        unit.at + heading * math.min(d + 4, length - 9),
        ink,
      );
    }
    if (unit.windup > 0) {
      _brace(canvas, target, 24 - charge * 10, red);
    }
  }

  void _contact(Canvas canvas, Bogey unit) {
    final (at, yaw) = unit.pose;
    final color = unit.disabled
        ? const Color(0xffdaae7c)
        : unit.type == Contact.jammer
        ? const Color(0xfffaaba4)
        : red;
    final chosen = identical(run.priority, unit);
    if (unit.demolitionTarget case final target?
        when identical(run.towers[target.pad], target)) {
      _brace(canvas, target.at, 23, red);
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
    final form = switch (unit.type) {
      Contact.scout =>
        Path()
          ..moveTo(size, 0)
          ..lineTo(-size * .74, -size * .65)
          ..lineTo(-size * .44, 0)
          ..lineTo(-size * .74, size * .65)
          ..close(),
      Contact.interceptor =>
        Path()
          ..moveTo(size + 2, 0)
          ..lineTo(-size * .6, -size * .67)
          ..lineTo(-size * .22, 0)
          ..lineTo(-size * .6, size * .67)
          ..close()
          ..moveTo(-size * .78, -size * .56)
          ..lineTo(-size * .48, 0)
          ..lineTo(-size * .78, size * .56),
      Contact.jammer =>
        Path()
          ..moveTo(size, 0)
          ..lineTo(1, -size * .68)
          ..lineTo(-size * .78, 0)
          ..lineTo(1, size * .68)
          ..close(),
      Contact.demolition =>
        Path()..addPolygon([
          Offset(size, -3),
          Offset(size, 3),
          Offset(-2, 3),
          Offset(-2, size * .7),
          Offset(-size, size * .7),
          Offset(-size, -size * .7),
          Offset(-2, -size * .7),
          Offset(-2, -3),
        ], true),
      Contact.armor =>
        Path()
          ..moveTo(size * 1.14, 0)
          ..lineTo(size * .45, -size * .62)
          ..lineTo(-size * .78, -size * .62)
          ..lineTo(-size, -2)
          ..lineTo(-size, 2)
          ..lineTo(-size * .78, size * .62)
          ..lineTo(size * .45, size * .62)
          ..close(),
    };
    canvas.drawPath(
      form,
      Paint()..color = unit.flash > 0 ? white : color.withValues(alpha: .26),
    );
    canvas.drawPath(
      form,
      Paint()
        ..color = color
        ..strokeWidth = unit.disabled ? 1.25 : 1.65
        ..style = PaintingStyle.stroke,
    );
    if (unit.type == Contact.armor) {
      for (final side in [-1, 1]) {
        final y = side * size * .73;
        canvas.drawLine(
          Offset(-8, y),
          Offset(7, y),
          Paint()
            ..color = unit.disabled ? const Color(0xff534641) : color
            ..strokeWidth = 2.7,
        );
      }
    }
    canvas.restore();
    final width = unit.type == Contact.armor ? 24.0 : 16.0;
    if (unit.hp < unit.type.hp || chosen || unit.type == Contact.armor) {
      final top = at - Offset(width / 2, size + 7);
      canvas.drawRect(
        Rect.fromLTWH(top.dx, top.dy, width, 2.4),
        Paint()..color = const Color(0xff4b4040),
      );
      canvas.drawRect(
        Rect.fromLTWH(top.dx, top.dy, width * unit.hp / unit.type.hp, 2.4),
        Paint()..color = color,
      );
    }
    if (chosen) {
      _brace(canvas, at, size + 8, amber);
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
        (unit.windup > 0 || chosen || mission.usesSectorRaids && zoom > 1.35)) {
      final charging = unit.windup > 0;
      _screenTag(
        canvas,
        charging
            ? 'FIRING IN ${((unit.type == Contact.demolition ? Operation.demolitionWindup : prefire) - unit.windup).toStringAsFixed(1)}'
            : run.huntsTrain(unit)
            ? 'HUNTING TRAIN'
            : mission.usesSectorRaids
            ? '→ TERMINAL'
            : unit.type.label.toUpperCase(),
        at +
            Offset(
              17 + 7 / magnification,
              charging ? -size - 8 / magnification : size + 8 / magnification,
            ),
        color: charging ? red : amber,
        size: 12,
      );
    }
  }

  void _shot(Canvas canvas, Round shot) {
    final point = Offset.lerp(shot.origin, shot.endpoint, shot.fraction)!;
    final delta = shot.endpoint - shot.origin;
    final heading = delta.distance == 0 ? Offset.zero : delta / delta.distance;
    if (shot.gun == Gun.mortar) {
      final t = shot.fraction;
      final mark = Paint()
        ..color = amber.withValues(alpha: .5 + .35 * t)
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;
      final area = Rect.fromCircle(center: shot.endpoint, radius: mortarRadius);
      for (int i = 0; i < 4; i++) {
        canvas.drawArc(area, i * math.pi / 2, .46 + t * .7, false, mark);
      }
      final raised = point - Offset(0, 42 * math.sin(math.pi * t));
      canvas.drawLine(
        point,
        raised,
        Paint()..color = amber.withValues(alpha: .18),
      );
      canvas.drawCircle(raised, 2.5, Paint()..color = white);
      return;
    }
    if (shot.gun == Gun.arc) return;
    if (shot.gun == Gun.lance) {
      final tail =
          point - heading * math.min((point - shot.origin).distance, 94);
      canvas.drawLine(
        tail,
        point,
        Paint()
          ..color = const Color(0xc1ffb66e)
          ..strokeWidth = 10
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawLine(
        tail,
        point,
        Paint()
          ..color = const Color(0xffffefbf)
          ..strokeWidth = 2.7,
      );
      return;
    }
    final tail = point - heading * math.min((point - shot.origin).distance, 17);
    canvas.drawLine(
      tail,
      point,
      Paint()
        ..color = const Color(0xffffda9a)
        ..strokeWidth = 1.8,
    );
  }

  void _signal(Canvas canvas, Signal event) {
    if (event.cue == Cue.arcLink) {
      final origin = event.from!;
      final delta = event.at - origin;
      final side = Offset(-delta.dy, delta.dx) / math.max(delta.distance, 1);
      final jagged = _path([
        origin,
        for (int i = 1; i < 8; i++)
          origin +
              delta * (i / 8) +
              side * math.sin(i * 4 + event.age * 65) * (i.isOdd ? 8 : 4),
        event.at,
      ]);
      final fade = 1 - event.age / event.life;
      canvas.drawPath(
        jagged,
        Paint()
          ..color = arcInk.withValues(alpha: fade)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1,
      );
      return;
    }
    if (![
      Cue.build,
      Cue.hit,
      Cue.kill,
      Cue.disable,
      Cue.breach,
      Cue.trainHit,
      Cue.gunHit,
      Cue.mortarImpact,
    ].contains(event.cue)) {
      return;
    }
    final t = event.age / event.life;
    final opacity = (1 - t).clamp(0.0, 1.0);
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
    final tint = event.cue == Cue.build
        ? friendly
        : hostile
        ? red
        : amber;
    final heavy = event.heavy || event.cue == Cue.breach;
    final radius = event.cue == Cue.mortarImpact
        ? mortarRadius
        : heavy
        ? 43.0
        : 22.0;
    final paint = Paint()
      ..color = tint.withValues(alpha: opacity * .75)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(event.at, 5 + radius * t, paint);
    for (var i = 0; i < (heavy ? 10 : 5); i++) {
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

  void _brace(Canvas canvas, Offset point, double size, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.65;
    for (final x in [-1, 1]) {
      for (final y in [-1, 1]) {
        final corner = point + Offset(x * size, y * size);
        canvas.drawLine(corner, corner - Offset(x * 6, 0), paint);
        canvas.drawLine(corner, corner - Offset(0, y * 6), paint);
      }
    }
  }
}

void drawGunMark(Canvas canvas, Gun gun, Color color, {double recoil = 0}) {
  final ink = Paint()..color = color;
  final rule = Paint()
    ..color = color
    ..strokeWidth = 2;
  switch (gun) {
    case Gun.repeater:
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(-10, -5),
          Offset(0, -9),
          Offset(7, -4),
          Offset(7, 4),
          Offset(0, 9),
          Offset(-10, 5),
        ], true),
        ink,
      );
      rule.strokeWidth = 3.5;
      canvas.drawLine(Offset(4 - recoil, 0), Offset(19 - recoil, 0), rule);
    case Gun.lance:
      canvas.drawRect(const Rect.fromLTWH(-9, -7, 17, 14), ink);
      for (final y in [-3.0, 3.0]) {
        canvas.drawLine(Offset(4 - recoil, y), Offset(23 - recoil, y), rule);
      }
      canvas.drawLine(Offset(18 - recoil, -5), Offset(18 - recoil, 5), rule);
    case Gun.mortar:
      final muzzle = Offset(4 - recoil * .47, 0);
      canvas.drawCircle(
        const Offset(-3, 0),
        9,
        rule..style = PaintingStyle.stroke,
      );
      canvas.drawCircle(muzzle, 6, rule);
      canvas.drawCircle(muzzle, 2, ink);
      canvas.drawLine(const Offset(-9, -7), const Offset(-9, 7), rule);
    case Gun.arc:
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(-11, -6),
          Offset(4, -6),
          Offset(8, 0),
          Offset(4, 6),
          Offset(-11, 6),
        ], true),
        ink,
      );
      for (final side in [-1, 1]) {
        canvas.drawPath(
          _path([
            Offset(3, side * 4),
            Offset(9, side * 7),
            Offset(17, side * 7),
            Offset(20, side * 3.5),
          ]),
          rule..style = PaintingStyle.stroke,
        );
      }
  }
}

Path _path(List<Offset> points) => Path()..addPolygon(points, false);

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

void _label(
  Canvas canvas,
  String value,
  Offset at, {
  required Color color,
  double size = 11,
  double spacing = 1.2,
  bool center = false,
}) {
  final builder =
      ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: center ? TextAlign.center : TextAlign.left,
            fontFamily: 'Oxanium',
            fontSize: size,
            fontWeight: FontWeight.w500,
          ),
        )
        ..pushStyle(ui.TextStyle(color: color, letterSpacing: spacing))
        ..addText(value);
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: 310));
  canvas.drawParagraph(paragraph, at - Offset(center ? 155 : 0, size * .52));
}

List<Path> _makeContours(Rect area) {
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

    if (area != field) {
      final back = math.sin(wx * .005 + math.sin(wy * .012) * 1.9);
      final front = math.sin(wy * .009 + math.sin(wx * .004) * 2.8);
      return 4.8 +
          back * 2.5 +
          front * 2.1 +
          math.sin((wx - wy) * .012) * .95 +
          math.sin(wx * .041 + wy * .017) * .27;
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
