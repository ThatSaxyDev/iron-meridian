import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'campaign_globe.dart';
import 'campaign_progress.dart';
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
                final desktop = wide && bounds.maxHeight >= 520;
                final scale = desktop ? desktopMenuScale(bounds.biggest) : 1.0;
                final frameWidth = math.min(
                  bounds.maxWidth,
                  bounds.maxHeight * 2.1,
                );
                final edge = desktop
                    ? (bounds.maxWidth - frameWidth) / 2 + 57 * scale
                    : wide
                    ? 42.0
                    : 22.0;
                final commandHeight = desktop ? 44 * scale : 49.0;
                final commandSize = desktop ? 16 * scale : 14.0;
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
                        height: desktop ? 41 * scale : 44,
                        labelSize: commandSize,
                        quiet: true,
                      ),
                    ),
                    Positioned(
                      left: edge,
                      right: desktop
                          ? math.max(
                              edge,
                              bounds.maxWidth - edge - frameWidth * .46,
                            )
                          : wide
                          ? bounds.maxWidth * .40
                          : edge,
                      top: desktop ? 72 * scale : 62,
                      bottom: desktop ? 60 * scale : footerGap + 34,
                      child: Align(
                        alignment: desktop
                            ? const Alignment(-1, .30)
                            : Alignment.bottomLeft,
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Semantics(
                                header: true,
                                label: 'Iron Freight',
                                excludeSemantics: true,
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'IRON\nFREIGHT',
                                    style: consoleTitle.copyWith(
                                      fontSize:
                                          (desktop
                                              ? 94
                                              : wide
                                              ? 84
                                              : 65) *
                                          scale,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -2.8,
                                      height: .86,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: 25 * scale),
                              if (desktop)
                                SizedBox(
                                  width: 224 * scale,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      CommandButton(
                                        'Campaign',
                                        icon: Icons.east_rounded,
                                        primary: true,
                                        autofocus: true,
                                        onPressed: onPlan,
                                        height: commandHeight,
                                        labelSize: commandSize,
                                      ),
                                      SizedBox(height: 8 * scale),
                                      CommandButton(
                                        'Training',
                                        icon: Icons.my_location_rounded,
                                        onPressed: onTraining,
                                        height: commandHeight,
                                        labelSize: commandSize,
                                      ),
                                    ],
                                  ),
                                )
                              else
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
                                      height: commandHeight,
                                    ),
                                    CommandButton(
                                      'Training',
                                      icon: Icons.my_location_rounded,
                                      onPressed: onTraining,
                                      height: commandHeight,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 22,
                      right: desktop
                          ? 24 * desktopInterfaceScale(bounds.biggest)
                          : edge,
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
              ConsoleLabel(
                '${checkpoint.leg} OF $campaignLegCount LEGS CLEARED',
              ),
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
      body: Stack(
        key: const ValueKey('full-screen-campaign-chart'),
        fit: StackFit.expand,
        children: [
          SafeArea(
            minimum: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final size = bounds.biggest;
                final textScale =
                    MediaQuery.textScalerOf(context).scale(14) / 14;
                final landscape =
                    size.width >= 550 && size.width > size.height * 1.15;
                final compact = size.height < 540;
                final scale = desktopInterfaceScale(size);
                final gap = compact ? 10.0 : 16 * scale;
                final inset = compact ? 0.0 : 12 * scale;
                final sidebar = (size.width * .29).clamp(222.0, 300 * scale);
                final chart = CampaignGlobe(
                  progress: checkpoint,
                  selected: selected,
                  scale: scale,
                  onInspect: (mission, pan) => _inspectRoute(mission, pan: pan),
                );
                final briefing = _restartOpen
                    ? const SizedBox.shrink()
                    : _briefing(
                        checkpoint,
                        selected,
                        compact: compact || !landscape,
                        scale: landscape && !compact ? scale : 1,
                      );
                return Padding(
                  padding: EdgeInsets.all(inset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _atlasHeader(
                        checkpoint,
                        compact: compact,
                        narrow: size.width < 410 * math.max(1, textScale),
                        scale: scale,
                      ),
                      SizedBox(height: gap),
                      Expanded(
                        child: landscape
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: chart),
                                  SizedBox(width: gap),
                                  SizedBox(width: sidebar, child: briefing),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: chart),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    height: (size.height * .35).clamp(
                                      138.0,
                                      264.0,
                                    ),
                                    child: briefing,
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _atlasHeader(
    CampaignProgress checkpoint, {
    required bool compact,
    required bool narrow,
    required double scale,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          'Campaign',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: consoleTitle.copyWith(fontSize: compact ? 24 : 30 * scale),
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
              height: 44 * scale,
              labelSize: 14 * scale,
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
            height: 44 * scale,
            labelSize: 14 * scale,
          ),
      ],
    ],
  );

  Widget _briefing(
    CampaignProgress checkpoint,
    Mission? selected, {
    required bool compact,
    required double scale,
  }) {
    final available = checkpoint.available;
    final past = selected != null && checkpoint.canReplay(selected);
    final canDepart = selected != null && available.contains(selected);
    final padding = (compact ? 12.0 : 18.0) * scale;
    return DecoratedBox(
      key: const ValueKey('campaign-briefing'),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xff25221e)),
        color: const Color(0xff0a0908),
      ),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ConsoleLabel(
                      '${checkpoint.station} · ${checkpoint.region}'
                          .toUpperCase(),
                      color: campaignRouteInk,
                      size: 11 * scale,
                    ),
                    SizedBox(height: compact ? 5 : 15 * scale),
                    if (checkpoint.previousDelivery &&
                        checkpoint.station == 'Aster Approach' &&
                        canDepart)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Previous delivery recorded. The eastbound route is open.',
                          style: TextStyle(color: consoleMuted, fontSize: 13),
                        ),
                      ),
                    if (available.length > 1) ...[
                      Row(
                        children: [
                          for (final (index, route) in available.indexed) ...[
                            if (index != 0) const SizedBox(width: 6),
                            Expanded(
                              child: CommandButton(
                                route.name,
                                selected: route == selected,
                                labelLines: 2,
                                labelSize: (compact ? 13 : 14) * scale,
                                onPressed: () => _inspectRoute(route),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (selected != null) ...[
                      Text(
                        selected.name,
                        style: consoleTitle.copyWith(
                          fontSize: compact ? 21 : 30 * scale,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        selected.brief,
                        style: TextStyle(
                          fontSize: compact ? 14 : 15 * scale,
                          color: consoleMuted,
                          height: 1.35,
                        ),
                      ),
                    ] else if (checkpoint.complete) ...[
                      Semantics(
                        header: true,
                        child: Text(
                          'Campaign complete',
                          style: consoleTitle.copyWith(
                            color: campaignRouteInk,
                            fontSize: (compact ? 21 : 30) * scale,
                          ),
                        ),
                      ),
                      SizedBox(height: 7 * scale),
                      Text(
                        'The relay is online. Select a cleared operation to replay it.',
                        style: TextStyle(
                          color: consoleMuted,
                          fontSize: 14 * scale,
                          height: 1.3,
                        ),
                      ),
                    ],
                    if (selected != null && !compact) ...[
                      SizedBox(height: 22 * scale),
                      ConsoleLabel('RAIL & APPROACHES', size: 10 * scale),
                      SizedBox(height: 9 * scale),
                      Text(
                        '${selected.from} to ${selected.to}',
                        style: TextStyle(
                          color: consoleMuted,
                          fontSize: 13 * scale,
                        ),
                      ),
                      SizedBox(height: 8 * scale),
                      ClipRect(
                        child: SizedBox(
                          height: 135 * scale,
                          child: CustomPaint(
                            painter: _OperationPreview(selected),
                          ),
                        ),
                      ),
                    ],
                    if (checkpoint.atService)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: checkpoint.canRepair
                              ? CommandButton(
                                  'Repair +25 hull · 35 salvage',
                                  icon: Icons.build_outlined,
                                  labelLines: 2,
                                  onPressed: widget.onRepair,
                                )
                              : CommandButton(
                                  'Repair · ${checkpoint.repairHint}',
                                  icon: Icons.build_outlined,
                                  labelLines: 2,
                                  onPressed: null,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: compact ? 5 : 16 * scale),
            const Divider(color: Color(0xff302a23), height: 1),
            SizedBox(height: compact ? 6 : 12 * scale),
            Row(
              children: [
                Expanded(
                  child: ConsoleReading(
                    'HULL',
                    '${checkpoint.hull}%',
                    compact: compact,
                    scale: scale,
                  ),
                ),
                Expanded(
                  child: ConsoleReading(
                    'SALVAGE',
                    '${checkpoint.supplies}',
                    compact: compact,
                    scale: scale,
                  ),
                ),
                Expanded(
                  child: ConsoleReading(
                    'LEGS',
                    '${checkpoint.leg}/$campaignLegCount',
                    compact: compact,
                    scale: scale,
                  ),
                ),
              ],
            ),
            if (canDepart || past) ...[
              SizedBox(height: compact ? 6 : 12 * scale),
              CommandButton(
                canDepart ? 'Enter operation' : 'Replay operation',
                icon: canDepart ? Icons.east_rounded : Icons.replay_rounded,
                onPressed: canDepart
                    ? () => widget.onDeploy(selected)
                    : () => widget.onReplay(selected),
                primary: true,
                height: 44 * scale,
                labelSize: 15 * scale,
                autofocus: true,
              ),
            ],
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
