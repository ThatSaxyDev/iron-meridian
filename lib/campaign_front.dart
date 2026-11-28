import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'campaign_progress.dart';
import 'console_map.dart';
import 'display_scale.dart';
import 'dispatch_audio.dart';
import 'menu_train.dart';
import 'operation.dart';
import 'rail_ui.dart';

class CampaignFront extends StatelessWidget {
  const CampaignFront({
    super.key,
    required this.release,
    required this.onPlan,
    required this.onTraining,
    required this.muted,
    required this.onToggleMute,
  });

  final Future<PackageInfo?> release;
  final VoidCallback onPlan, onTraining, onToggleMute;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const MenuTrain(),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final wide = bounds.maxWidth >= 820;
                final scale = desktopInterfaceScale(bounds.biggest);
                final edge = wide ? 62 * scale : 22.0;
                final footerGap = bounds.maxHeight < 450 ? 12.0 : 18.0;
                return Stack(
                  children: [
                    Positioned(
                      right: edge,
                      top: 12,
                      child: CommandButton(
                        muted ? 'Unmute' : 'Mute',
                        icon: muted
                            ? Icons.volume_off_outlined
                            : Icons.volume_up_outlined,
                        onPressed: onToggleMute,
                        quiet: true,
                      ),
                    ),
                    Positioned(
                      left: edge,
                      right: wide ? bounds.maxWidth * .40 : edge,
                      top: 62,
                      bottom: wide
                          ? math.max(footerGap + 36, bounds.maxHeight * .14)
                          : footerGap + 34,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Semantics(
                                header: true,
                                label: 'Iron Meridian',
                                excludeSemantics: true,
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'IRON\nMERIDIAN',
                                    style: consoleTitle.copyWith(
                                      fontSize: (wide ? 96 : 65) * scale,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -2.8,
                                      height: .86,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 25 * scale),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  CommandButton(
                                    'Campaign',
                                    icon: Icons.east_rounded,
                                    primary: true,
                                    autofocus: true,
                                    onPressed: onPlan,
                                    height: 49,
                                  ),
                                  CommandButton(
                                    'Training',
                                    icon: Icons.my_location_rounded,
                                    onPressed: onTraining,
                                    height: 49,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: edge,
                      right: edge,
                      bottom: footerGap,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _BuildFooter(release: release, scale: scale),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BuildFooter extends StatelessWidget {
  const _BuildFooter({required this.release, required this.scale});

  final Future<PackageInfo?> release;
  final double scale;

  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo?>(
    future: release,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null || data.version.isEmpty || data.buildNumber.isEmpty) {
        return const SizedBox.shrink();
      }
      return Semantics(
        label: 'Version ${data.version}, build ${data.buildNumber}',
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            'V${data.version}  ·  BUILD ${data.buildNumber}',
            key: const ValueKey('main-menu-build'),
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Oxanium',
              fontWeight: FontWeight.w500,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
              fontSize: 11 * scale.clamp(1.0, 1.45),
              letterSpacing: 1,
              color: consoleText,
              shadows: const [Shadow(color: consoleBackground, blurRadius: 5)],
            ),
          ),
        ),
      );
    },
  );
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
    this.audio,
  });

  final CampaignProgress progress;
  final ValueChanged<Mission> onDeploy, onReplay;
  final VoidCallback onRepair, onRestart, onBack;
  final DispatchAudio? audio;

  @override
  State<CampaignAtlas> createState() => _CampaignAtlasState();
}

class _CampaignAtlasState extends State<CampaignAtlas> {
  Mission? inspected;
  bool _restartOpen = false;

  void _inspectRoute(Mission mission, {double pan = .26}) {
    if (inspected == mission) return;
    widget.audio?.console(ConsoleSound.select, pan: pan);
    setState(() => inspected = mission);
  }

  Future<void> _confirmRestart() async {
    if (_restartOpen) return;
    setState(() => _restartOpen = true);
    widget.audio?.console(ConsoleSound.hold, pan: .30);
    final checkpoint = widget.progress;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: 'Dismiss campaign restart',
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 165),
      pageBuilder: (context, _, _) => Material(
        type: MaterialType.transparency,
        child: ConsoleOverlay(
          label: 'CAMPAIGN CHECKPOINT',
          title: 'Restart campaign?',
          onDismiss: () => Navigator.of(context).pop(false),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Starting over replaces this save and returns the train to $departureStation.',
                style: TextStyle(
                  color: consoleMuted,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 17),
              ConsoleLabel('SAVED AT  ${checkpoint.station.toUpperCase()}'),
              const SizedBox(height: 5),
              ConsoleLabel('${checkpoint.leg} OF 9 LEGS CLEARED'),
            ],
          ),
          actions: [
            CommandButton(
              'Keep journey',
              autofocus: true,
              primary: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            CommandButton(
              'Start over',
              quiet: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    widget.audio?.console(
      confirmed == true ? ConsoleSound.plot : ConsoleSound.close,
      pan: .26,
    );
    setState(() {
      _restartOpen = false;
      if (confirmed == true) inspected = null;
    });
    if (confirmed == true) widget.onRestart();
  }

  @override
  Widget build(BuildContext context) {
    final checkpoint = widget.progress;
    final selected =
        inspected ?? (checkpoint.complete ? null : checkpoint.mission);
    return Scaffold(
      backgroundColor: consoleBackground,
      body: LayoutBuilder(
        builder: (context, bounds) {
          final size = bounds.biggest;
          final safe = MediaQuery.paddingOf(context);
          final compact = size.height < 520;
          final side = size.width >= 560 && size.width > size.height;
          final left = safe.left + 12;
          final right = safe.right + 12;
          final top = safe.top + 8;
          final bottom = safe.bottom + 10;
          final usableWidth = math.max(120.0, size.width - left - right);
          final panelWidth = side
              ? (usableWidth * .34).clamp(224.0, 348.0)
              : usableWidth;
          final panelHeight = side
              ? math.max(130.0, size.height - top - bottom - 56)
              : math.max(130.0, (size.height - top - bottom - 52) * .43);
          // Keep route pins in the exposed area. The same chart continues
          // through the safe-area insets and under the translucent controls.
          final projection = _AtlasProjection(
            Rect.fromLTRB(
              left + 9,
              top + 54,
              math.max(
                left + 65,
                size.width - right - (side ? panelWidth + 14 : 0),
              ),
              math.max(
                top + 93,
                size.height - bottom - (side ? 5 : panelHeight + 8),
              ),
            ),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                key: const ValueKey('full-screen-campaign-chart'),
                painter: _ContinentalPlot(checkpoint, selected, projection),
              ),
              for (final route in campaignMissions)
                if (checkpoint.available.contains(route) ||
                    checkpoint.completed.contains(route.id))
                  Positioned(
                    left: projection.screen(_routePoint(route)).dx - 22,
                    top: projection.screen(_routePoint(route)).dy - 22,
                    width: 44,
                    height: 44,
                    child: IconButton(
                      tooltip: route.name,
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      onPressed: () => _inspectRoute(
                        route,
                        pan:
                            (projection.screen(_routePoint(route)).dx /
                                    math.max(1, size.width) -
                                .5) *
                            .72,
                      ),
                      icon: Icon(
                        selected == route
                            ? Icons.radio_button_checked
                            : Icons.adjust,
                        color: selected == route ? consoleAccent : consoleMuted,
                        semanticLabel: route.name,
                      ),
                    ),
                  ),
              Positioned(
                left: left,
                right: right,
                top: top,
                child: _atlasHeader(
                  checkpoint,
                  compact: compact,
                  narrow: usableWidth < 530,
                ),
              ),
              if (!_restartOpen)
                Positioned(
                  right: right,
                  bottom: bottom,
                  width: panelWidth,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: panelHeight),
                    child: _briefing(
                      checkpoint,
                      selected,
                      compact: compact || !side,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _atlasHeader(
    CampaignProgress checkpoint, {
    required bool compact,
    required bool narrow,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          'Campaign',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: consoleTitle.copyWith(fontSize: compact ? 23 : 31),
        ),
      ),
      if (!_restartOpen) ...[
        if (checkpoint.leg > 0 || checkpoint.selected != null)
          if (narrow)
            IconButton(
              tooltip: 'Restart campaign',
              onPressed: _confirmRestart,
              icon: const Icon(
                Icons.restart_alt_rounded,
                semanticLabel: 'Restart campaign',
              ),
            )
          else
            CommandButton(
              'Restart campaign',
              onPressed: _confirmRestart,
              quiet: true,
              height: 44,
            ),
        if (narrow)
          IconButton(
            tooltip: 'Main menu',
            onPressed: widget.onBack,
            icon: const Icon(Icons.west_rounded, semanticLabel: 'Main menu'),
          )
        else
          CommandButton(
            'Main menu',
            icon: Icons.west_rounded,
            onPressed: widget.onBack,
            height: 44,
          ),
      ],
    ],
  );

  Widget _briefing(
    CampaignProgress checkpoint,
    Mission? selected, {
    required bool compact,
  }) {
    final available = checkpoint.available;
    final past = selected != null && checkpoint.completed.contains(selected.id);
    final canDepart = selected != null && available.contains(selected);
    return ChartSurface(
      density: .65,
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConsoleLabel(
                      checkpoint.station.toUpperCase(),
                      color: consoleAccent,
                      maxLines: 2,
                    ),
                    SizedBox(height: compact ? 7 : 12),
                    Row(
                      children: [
                        Expanded(
                          child: ConsoleReading(
                            'TRAIN HULL',
                            '${checkpoint.hull}%',
                            compact: compact,
                          ),
                        ),
                        Expanded(
                          child: ConsoleReading(
                            'SALVAGE',
                            '${checkpoint.supplies}',
                            compact: compact,
                          ),
                        ),
                        Expanded(
                          child: ConsoleReading(
                            compact ? 'LEGS' : 'LEGS CLEARED',
                            '${checkpoint.leg}/9',
                            compact: compact,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 10 : 23),
                    if (available.length > 1) ...[
                      const ConsoleLabel('AVAILABLE ROUTES'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final route in available)
                            CommandButton(
                              route.name,
                              selected: route == selected,
                              onPressed: () => _inspectRoute(route),
                              height: 44,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (selected != null) ...[
                      Text(
                        selected.name,
                        style: consoleTitle.copyWith(
                          fontSize: compact ? 21 : 29,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        selected.brief,
                        style: TextStyle(
                          fontSize: compact ? 14 : 16,
                          color: consoleMuted,
                          height: 1.32,
                        ),
                      ),
                    ] else if (checkpoint.complete)
                      Text(
                        'Relay core delivered to Aster Station.',
                        style: consoleTitle.copyWith(
                          fontSize: 24,
                          color: consoleAccent,
                        ),
                      ),
                    if (selected != null && !compact) ...[
                      const SizedBox(height: 24),
                      const ConsoleLabel('RAIL & APPROACHES', size: 10),
                      const SizedBox(height: 8),
                      ClipRect(
                        child: SizedBox(
                          width: double.infinity,
                          height: 146,
                          child: CustomPaint(
                            painter: _OperationPreview(selected),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(height: compact ? 8 : 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (canDepart)
                  CommandButton(
                    'Enter operation',
                    icon: Icons.east_rounded,
                    onPressed: () => widget.onDeploy(selected),
                    primary: true,
                    autofocus: true,
                  ),
                if (past)
                  CommandButton(
                    'Replay operation',
                    icon: Icons.replay_rounded,
                    onPressed: () => widget.onReplay(selected),
                    primary: true,
                  ),
                if (checkpoint.canRepair)
                  CommandButton(
                    'Repair +25 hull · 35 salvage',
                    icon: Icons.build_outlined,
                    onPressed: widget.onRepair,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OperationPreview extends CustomPainter {
  const _OperationPreview(this.mission);

  final Mission mission;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0x4d000000), BlendMode.srcOver);
    final bounds = mission.chart;
    final scale = math.min(
      (size.width - 24) / bounds.width,
      (size.height - 20) / bounds.height,
    );
    if (scale <= 0) return;
    final origin = size.center(Offset.zero) - bounds.center * scale;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    final grid = Paint()
      ..color = consoleSurface
      ..strokeWidth = .75 / scale;
    for (var x = bounds.left; x < bounds.right; x += 240) {
      canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), grid);
    }
    for (var y = bounds.top; y < bounds.bottom; y += 240) {
      canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), grid);
    }
    final line = Paint()
      ..strokeWidth = 1.15 / scale
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    line.color = consoleMuted.withValues(alpha: .65);
    for (final road in mission.approaches) {
      for (final span in road.alignment().computeMetrics()) {
        for (var d = 0.0; d < span.length; d += 35) {
          canvas.drawPath(
            span.extractPath(d, math.min(d + 14, span.length)),
            line,
          );
        }
      }
    }
    if (mission.bypass case final bypass?) {
      canvas.drawPath(bypass.alignment(), line..color = consoleMuted);
    }
    canvas.drawPath(mission.track.alignment(), line..color = consoleAccent);
    for (final at in mission.pads) {
      canvas.drawCircle(at, 1.7 / scale, Paint()..color = consoleMuted);
    }
    canvas.drawCircle(
      mission.track.points.first,
      3.6 / scale,
      Paint()..color = consoleAccent,
    );
    canvas.drawCircle(mission.exit, 3.6 / scale, Paint()..color = consoleText);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OperationPreview old) => old.mission != mission;
}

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
  _AtlasProjection(this.routeArea);

  final Rect routeArea;
  double get xScale => routeArea.width / 925;
  double get yScale => math.min(xScale, routeArea.height / 418);
  Offset get origin => routeArea.center - Offset(549 * xScale, 317 * yScale);
  Offset screen(Offset point) =>
      origin + Offset(point.dx * xScale, point.dy * yScale);
}

class _ContinentalPlot extends CustomPainter {
  _ContinentalPlot(this.progress, this.selected, this.projection);
  final CampaignProgress progress;
  final Mission? selected;
  final _AtlasProjection projection;

  static final _land = _recordAtlasRelief();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(consoleBackground, BlendMode.srcOver);
    final grid = Paint()
      ..color = const Color(0xff202020)
      ..strokeWidth = .65;
    final spacing = (80 * projection.xScale).clamp(34.0, 86.0);
    for (var x = projection.origin.dx % spacing; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (
      var y = projection.origin.dy % spacing;
      y < size.height;
      y += spacing
    ) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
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
          ? consoleAccent
          : traveled
          ? consoleText
          : reachable
          ? consoleMuted
          : const Color(0xff484848);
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
    if (available.length > 1 && projection.routeArea.width > 650) {
      for (final (i, route) in available.indexed) {
        final at = projection.screen(_routePoint(route));
        final label = TextPainter(
          text: TextSpan(
            text: route.name.toUpperCase(),
            style: TextStyle(
              color: selected == route ? consoleAccent : consoleMuted,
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
          Paint()..color = const Color(0xec080808),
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
          ? consoleAccent
          : passed || destination
          ? consoleText
          : consoleMuted;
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
          Paint()..color = consoleText,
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
            fontSize: (projection.xScale * 10.8).clamp(9.0, 15.0),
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
        Paint()..color = const Color(0xeb090909),
      );
      label.paint(canvas, position);
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_ContinentalPlot oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.selected != selected ||
      oldDelegate.projection.routeArea != projection.routeArea;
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

  canvas.drawPath(coastPath, Paint()..color = const Color(0xff101010));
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
            ? const Color(0xff353535)
            : const Color(0xff262626)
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
      ..color = const Color(0xff101010)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke,
  );
  canvas.drawPath(
    river,
    Paint()
      ..color = const Color(0xff3b3b3b)
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke,
  );
  canvas.restore();
  canvas.drawPath(
    coastPath,
    Paint()
      ..color = const Color(0xff515151)
      ..strokeWidth = .95
      ..style = PaintingStyle.stroke,
  );
  return recorder.endRecording();
}
