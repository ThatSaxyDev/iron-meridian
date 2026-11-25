import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'campaign_progress.dart';
import 'console_map.dart';
import 'display_scale.dart';
import 'menu_train.dart';
import 'operation.dart';

class CampaignFront extends StatelessWidget {
  const CampaignFront({
    super.key,
    required this.progress,
    required this.onPlan,
    required this.onTraining,
    required this.muted,
    required this.onToggleMute,
  });

  final CampaignProgress? progress;
  final VoidCallback onPlan, onTraining, onToggleMute;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, bounds) {
          final wide = bounds.maxWidth >= 820;
          final scale = desktopInterfaceScale(bounds.biggest);
          final edge = wide ? 53 * scale : 24.0;
          final primary = progress == null ? 'Start campaign' : 'Campaign map';
          return Stack(
            fit: StackFit.expand,
            children: [
              const MenuTrain(),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: EdgeInsets.only(top: 12, right: edge - 12),
                    child: IconButton(
                      onPressed: onToggleMute,
                      tooltip: muted ? 'Unmute audio' : 'Mute audio',
                      color: dim,
                      icon: Icon(
                        muted
                            ? Icons.volume_off_outlined
                            : Icons.volume_up_outlined,
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment(-1, wide ? .30 : .84),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: edge,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (wide ? 516 : 400) * scale,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            label: 'Iron Meridian',
                            excludeSemantics: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'IRON',
                                    style: TextStyle(
                                      fontFamily: 'Oxanium',
                                      fontSize: 60 * scale,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 11 * scale,
                                      height: .98,
                                      color: white,
                                    ),
                                  ),
                                  Text(
                                    'MERIDIAN',
                                    style: TextStyle(
                                      fontFamily: 'Oxanium',
                                      fontSize: 78 * scale,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 2.4 * scale,
                                      height: .94,
                                      color: white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: 21 * scale),
                          _SignalAction(
                            primary,
                            primary: true,
                            scale: scale,
                            onPressed: onPlan,
                          ),
                          const SizedBox(height: 2),
                          _SignalAction(
                            'Training',
                            scale: scale,
                            onPressed: onTraining,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

const _menuType = TextStyle(fontFamily: 'Barlow');

class _SignalAction extends StatelessWidget {
  const _SignalAction(
    this.label, {
    required this.onPressed,
    this.primary = false,
    this.autofocus,
    required this.scale,
  });

  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final bool? autofocus;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final ink = primary ? amber : dim;
    return TextButton(
      autofocus: autofocus ?? primary,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: ink,
        overlayColor: ink,
        minimumSize: Size(48, 46 * scale),
        padding: EdgeInsets.fromLTRB(0, 9 * scale, 14, 9 * scale),
        shape: const RoundedRectangleBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (primary) ...[
            Icon(Icons.east, size: 17 * scale),
            const SizedBox(width: 11),
          ],
          Flexible(
            child: Text(
              label,
              style: _menuType.copyWith(
                fontSize: 21 * scale,
                fontWeight: primary ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CampaignAtlas extends StatefulWidget {
  const CampaignAtlas({
    super.key,
    required this.progress,
    required this.onDeploy,
    required this.onReplay,
    required this.onRepair,
    required this.onRestart,
    required this.onBack,
  });

  final CampaignProgress progress;
  final ValueChanged<Mission> onDeploy, onReplay;
  final VoidCallback onRepair, onRestart, onBack;

  @override
  State<CampaignAtlas> createState() => _CampaignAtlasState();
}

class _CampaignAtlasState extends State<CampaignAtlas> {
  Mission? inspected;

  Future<void> _confirmRestart() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0xb3000000),
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: const RoundedRectangleBorder(),
        backgroundColor: const Color(0xff0b1013),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Restart campaign?',
                  style: _atlasTitle.copyWith(fontSize: 25),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Replace this campaign save and return to Port Kestrel.',
                  style: TextStyle(color: dim, fontSize: 16, height: 1.4),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 24,
                  children: [
                    _SignalAction(
                      'Keep journey',
                      scale: .86,
                      autofocus: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    _SignalAction(
                      'Start over',
                      scale: .86,
                      primary: true,
                      autofocus: false,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => inspected = null);
    widget.onRestart();
  }

  @override
  Widget build(BuildContext context) {
    final checkpoint = widget.progress;
    final available = checkpoint.available;
    final selected =
        inspected ?? (checkpoint.complete ? null : checkpoint.mission);
    final past = selected != null && checkpoint.completed.contains(selected.id);
    final canDepart = selected != null && available.contains(selected);
    final interfaceScale = desktopInterfaceScale(MediaQuery.sizeOf(context));
    return Scaffold(
      body: SafeArea(
        minimum: EdgeInsets.symmetric(
          horizontal: 25 * interfaceScale,
          vertical: 12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              spacing: 22,
              children: [
                Text(
                  'Campaign map',
                  style: _atlasTitle.copyWith(fontSize: 29 * interfaceScale),
                ),
                Text(
                  '${checkpoint.station}  ·  ${checkpoint.leg}/9 legs  ·  '
                  '${checkpoint.hull}% hull  ·  ${checkpoint.supplies} salvage',
                  style: TextStyle(fontSize: 16 * interfaceScale, color: amber),
                ),
                Wrap(
                  children: [
                    if (checkpoint.leg > 0 || checkpoint.selected != null)
                      TextButton(
                        onPressed: _confirmRestart,
                        child: const Text('Restart campaign'),
                      ),
                    TextButton(
                      onPressed: widget.onBack,
                      child: const Text('Main menu'),
                    ),
                  ],
                ),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final projection = _AtlasProjection(constraints.biggest);
                  return Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      ClipRect(
                        child: CustomPaint(
                          painter: _ContinentalPlot(checkpoint, selected),
                        ),
                      ),
                      for (final route in campaignMissions)
                        if (available.contains(route) ||
                            checkpoint.completed.contains(route.id))
                          Positioned(
                            left: projection.screen(_routePoint(route)).dx - 16,
                            top: projection.screen(_routePoint(route)).dy - 16,
                            width: 32,
                            height: 32,
                            child: Tooltip(
                              message: route.name,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                iconSize: 17,
                                onPressed: () =>
                                    setState(() => inspected = route),
                                icon: Icon(
                                  selected == route
                                      ? Icons.radio_button_checked
                                      : Icons.adjust,
                                  color: available.contains(route)
                                      ? amber
                                      : friendly,
                                ),
                              ),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),
            const Divider(height: 1, color: rule),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 205),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (available.length > 1)
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final route in available)
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: route == selected
                                      ? amber
                                      : dim,
                                ),
                                onPressed: () =>
                                    setState(() => inspected = route),
                                child: Text(route.name),
                              ),
                          ],
                        ),
                      if (selected != null) ...[
                        Text(
                          selected.name,
                          style: _atlasTitle.copyWith(
                            fontSize: 24 * interfaceScale,
                          ),
                        ),
                        Text(
                          selected.brief,
                          style: TextStyle(
                            fontSize: 16 * interfaceScale,
                            color: dim,
                          ),
                        ),
                      ] else if (checkpoint.complete)
                        const Text(
                          'Relay core delivered to Aster Station.',
                          style: TextStyle(fontSize: 22, color: amber),
                        ),
                      Wrap(
                        spacing: 24 * interfaceScale,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (canDepart)
                            _SignalAction(
                              'Enter operation',
                              onPressed: () => widget.onDeploy(selected),
                              primary: true,
                              scale: interfaceScale,
                            ),
                          if (past)
                            _SignalAction(
                              'Replay operation',
                              onPressed: () => widget.onReplay(selected),
                              primary: true,
                              scale: interfaceScale,
                            ),
                          if (checkpoint.canRepair)
                            _SignalAction(
                              'Repair +25 hull · 35 salvage',
                              onPressed: widget.onRepair,
                              scale: interfaceScale,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _atlasTitle = TextStyle(
  fontFamily: 'Oxanium',
  fontWeight: FontWeight.w600,
  color: white,
);

const _stationPoints = {
  'Port Kestrel': Offset(128, 420),
  'Harrow Junction': Offset(209, 342),
  'Ravine Exchange': Offset(317, 317),
  'Brine Locks': Offset(441, 387),
  'Signal Divide': Offset(537, 316),
  'Kettle Bay': Offset(601, 431),
  'Divide Junction': Offset(698, 375),
  'Mason Depot': Offset(790, 306),
  'Aster Approach': Offset(878, 271),
  'Aster Station': Offset(970, 200),
};

Offset _routePoint(Mission mission) {
  final mid = Offset.lerp(
    _stationPoints[mission.from]!,
    _stationPoints[mission.to]!,
    .5,
  )!;
  return mid +
      Offset(0, switch (mission.id) {
        'salt-causeway' || 'relay-ridge' || 'long-grade' => -54,
        'freight-belt' || 'black-tunnel' || 'cinder-pass' => 54,
        _ => 0,
      });
}

class _AtlasProjection {
  _AtlasProjection(this.size);
  final Size size;
  bool get shallow => size.width > size.height * 1.8;
  double get _uniform => math.min(size.width / 1040, size.height / 680);
  double get xScale => shallow ? size.width / 1040 : _uniform;
  double get yScale => shallow ? math.min(xScale, size.height / 485) : _uniform;
  Offset get origin =>
      size.center(Offset.zero) -
      Offset(520 * xScale, (shallow ? 310 : 345) * yScale);
  Offset screen(Offset point) =>
      origin + Offset(point.dx * xScale, point.dy * yScale);
}

class _ContinentalPlot extends CustomPainter {
  _ContinentalPlot(this.progress, this.selected);
  final CampaignProgress progress;
  final Mission? selected;

  static final _land = _recordAtlasRelief();

  @override
  void paint(Canvas canvas, Size size) {
    final projection = _AtlasProjection(size);
    canvas.save();
    canvas.translate(projection.origin.dx, projection.origin.dy);
    canvas.scale(projection.xScale, projection.yScale);
    canvas.drawPicture(_land);
    final available = progress.available;
    for (final route in campaignMissions) {
      final start = _stationPoints[route.from]!;
      final end = _stationPoints[route.to]!;
      final mid = _routePoint(route);
      final traveled = progress.completed.contains(route.id);
      final reachable = available.contains(route);
      final ink = selected == route
          ? amber
          : traveled
          ? friendly
          : reachable
          ? scopeInk
          : const Color(0xff39454a);
      final control = mid * 2 - (start + end) / 2;
      final trackWidth = selected == route
          ? 2.15
          : traveled
          ? 1.8
          : 1.15;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = trackWidth
          ..strokeCap = StrokeCap.round
          ..color = ink,
      );
    }
    canvas.restore();
    if (available.length > 1 && size.width > 750 && size.height > 315) {
      for (final (i, route) in available.indexed) {
        final at = projection.screen(_routePoint(route));
        final label = TextPainter(
          text: TextSpan(
            text: route.name.toUpperCase(),
            style: TextStyle(
              color: selected == route ? amber : scopeInk,
              fontSize: 12,
              fontFamily: 'Oxanium',
              letterSpacing: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final position = at + Offset(-label.width / 2, i == 0 ? -31 : 16);
        canvas.drawRect(
          (position & label.size).inflate(3),
          Paint()..color = const Color(0xec080b0e),
        );
        label.paint(canvas, position);
        label.dispose();
      }
    }
    for (final entry in _stationPoints.entries) {
      final at = projection.screen(entry.value);
      final here = entry.key == progress.station;
      final passed = progress.completed.any(
        (id) => CampaignProgress.operations[id]!.from == entry.key,
      );
      final destination = entry.key == destinationStation;
      final ink = here
          ? amber
          : passed || destination
          ? friendly
          : scopeInk;
      canvas.drawCircle(at, 8, Paint()..color = voidColor);
      canvas.drawCircle(
        at,
        here ? 11 : 7,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = here ? 2 : 1.4,
      );
      if (here || passed) {
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 6, height: 6),
          Paint()..color = ink,
        );
      }
      if (here) {
        canvas.drawPath(
          Path()..addPolygon([
            at - const Offset(8, 19),
            at + const Offset(8, -19),
            at + const Offset(0, -32),
          ], true),
          Paint()..color = amber,
        );
      }
      final label = TextPainter(
        text: TextSpan(
          text: entry.key.toUpperCase(),
          style: TextStyle(
            color: ink,
            fontFamily: 'Oxanium',
            fontWeight: FontWeight.w500,
            letterSpacing: .65,
            fontSize: projection.shallow
                ? 11.5
                : (projection.xScale * 10).clamp(12.0, 18.0),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (at.dx - label.width / 2).clamp(
        0.0,
        math.max(0.0, size.width - label.width),
      );
      final position = Offset(x.toDouble(), at.dy + (here ? 14 : 11));
      canvas.drawRect(
        (position & label.size).inflate(2),
        Paint()..color = const Color(0xeb090c0e),
      );
      label.paint(canvas, position);
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_ContinentalPlot oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.selected != selected;
}

ui.Picture _recordAtlasRelief() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const bounds = Rect.fromLTWH(0, 0, 1040, 700);
  const coast = [
    Offset(48, 42),
    Offset(153, 15),
    Offset(271, 64),
    Offset(343, 32),
    Offset(490, 19),
    Offset(618, 64),
    Offset(751, 33),
    Offset(934, 103),
    Offset(991, 190),
    Offset(965, 270),
    Offset(884, 294),
    Offset(891, 330),
    Offset(819, 375),
    Offset(851, 401),
    Offset(784, 455),
    Offset(802, 511),
    Offset(679, 555),
    Offset(698, 616),
    Offset(576, 636),
    Offset(507, 701),
    Offset(396, 689),
    Offset(360, 627),
    Offset(271, 619),
    Offset(231, 546),
    Offset(155, 518),
    Offset(132, 442),
    Offset(68, 399),
    Offset(94, 332),
    Offset(30, 275),
    Offset(75, 201),
    Offset(31, 148),
  ];

  final coastPath = Path();
  for (var i = 0; i < coast.length; i++) {
    final corner = coast[i];
    final before = Offset.lerp(
      coast[(i - 1 + coast.length) % coast.length],
      corner,
      .73,
    )!;
    final after = Offset.lerp(corner, coast[(i + 1) % coast.length], .27)!;
    if (i == 0) {
      coastPath.moveTo(before.dx, before.dy);
    } else {
      coastPath.lineTo(before.dx, before.dy);
    }
    coastPath.quadraticBezierTo(corner.dx, corner.dy, after.dx, after.dy);
  }
  coastPath.close();

  final grid = Paint()
    ..strokeWidth = .55
    ..color = const Color(0xff161e22);
  for (var x = 40.0; x < bounds.width; x += 80) {
    canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), grid);
  }
  for (var y = 34.0; y < bounds.height; y += 68) {
    canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), grid);
  }
  canvas.drawPath(coastPath, Paint()..color = const Color(0xff0b1216));
  canvas.save();
  canvas.clipPath(coastPath);
  const summits = [
    (173.0, 215.0, 103.0, 162.0, -.3, 10.0),
    (293.0, 150.0, 145.0, 48.0, .37, 7.8),
    (422.0, 253.0, 115.0, 75.0, -.5, 8.9),
    (567.0, 485.0, 155.0, 100.0, -.32, 11.9),
    (727.0, 180.0, 149.0, 58.0, .28, 12.8),
    (811.0, 283.0, 120.0, 52.0, -.38, 6.8),
  ];
  double elevation(double x, double y) {
    final xx = x + 14 * math.sin(y * .045) + 9 * math.sin((x + y) * .070);
    final yy = y + 12 * math.sin(x * .028) + 8 * math.sin((x - y) * .041);
    var h = 1.3 * math.sin(xx * .022 + yy * .014);
    for (final (cx, cy, width, height, angle, peak) in summits) {
      final dx = xx - cx;
      final dy = yy - cy;
      final u = (dx * math.cos(angle) + dy * math.sin(angle)) / width;
      final v = (dy * math.cos(angle) - dx * math.sin(angle)) / height;
      h += peak * math.exp(-u * u - v * v);
    }
    return h;
  }

  const step = 7;
  final heights = [
    for (var y = 0; y <= bounds.height; y += step)
      [
        for (var x = 0; x <= bounds.width; x += step)
          elevation(x.toDouble(), y.toDouble()),
      ],
  ];
  for (var level = 0; level < 13; level++) {
    canvas.drawPath(
      terrainContour(heights, level + .6, step),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = level % 4 == 0
            ? const Color(0xff293b40)
            : const Color(0xff1c2c31)
        ..strokeWidth = level % 4 == 0 ? .82 : .53,
    );
  }
  final river = Path()
    ..moveTo(278, 396)
    ..cubicTo(328, 383, 351, 483, 426, 458)
    ..cubicTo(467, 446, 492, 453, 513, 508)
    ..cubicTo(560, 617, 613, 544, 647, 643);
  canvas.drawPath(
    river,
    Paint()
      ..color = const Color(0xff0b1216)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke,
  );
  canvas.drawPath(
    river,
    Paint()
      ..color = const Color(0xff29444d)
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke,
  );
  canvas.restore();
  canvas.drawPath(
    coastPath,
    Paint()
      ..color = const Color(0xff3c535a)
      ..strokeWidth = .95
      ..style = PaintingStyle.stroke,
  );
  return recorder.endRecording();
}
