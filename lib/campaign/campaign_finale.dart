import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'campaign_globe.dart' show campaignRouteInk;
import 'campaign_progress.dart';
import '../ui/display_scale.dart';
import '../ui/rail_ui.dart';

class CampaignFinale extends StatelessWidget {
  const CampaignFinale({
    super.key,
    required this.legs,
    required this.hull,
    required this.terminal,
    required this.elapsed,
    required this.intercepted,
    required this.disabled,
    required this.onViewRoute,
    required this.onMainMenu,
    this.saveWarning,
  }) : assert(legs > 0);

  final int legs, hull, terminal, intercepted, disabled;
  final String elapsed;
  final VoidCallback onViewRoute, onMainMenu;
  final String? saveWarning;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ModalBarrier(dismissible: false),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xf20c0b09), Color(0xd9110e0b), Color(0xf3060809)],
            stops: [0, .58, 1],
          ),
        ),
      ),
      SafeArea(
        minimum: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final scale = desktopInterfaceScale(bounds.biggest);
            final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final wide = bounds.maxWidth >= 624 * math.max(1, textScale);
            final short = bounds.maxHeight < 400;
            final gap = (short ? 16.0 : 28.0) * scale;
            final width = math.min(bounds.maxWidth, 980 * scale);
            final message = _message(
              scale,
              compact: short || bounds.maxWidth < 440,
            );
            final record = _record(scale, short);
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.maxHeight),
                child: Center(
                  child: SizedBox(
                    width: width,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: gap),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(flex: 6, child: message),
                                SizedBox(width: gap * 1.5),
                                Expanded(flex: 5, child: record),
                              ],
                            )
                          else ...[
                            message,
                            SizedBox(height: gap),
                            record,
                          ],
                          SizedBox(height: gap),
                          Wrap(
                            spacing: 10 * scale,
                            runSpacing: 6,
                            children: [
                              CommandButton(
                                'View completed route',
                                icon: Icons.east_rounded,
                                primary: true,
                                onPressed: onViewRoute,
                                height: 44 * scale,
                                labelSize: 15 * scale,
                                labelLines: 2,
                              ),
                              CommandButton(
                                'Main menu',
                                quiet: true,
                                onPressed: onMainMenu,
                                height: 44 * scale,
                                labelSize: 15 * scale,
                                labelLines: 2,
                              ),
                            ],
                          ),
                          if (saveWarning case final warning?) ...[
                            const SizedBox(height: 8),
                            Text(
                              warning,
                              style: const TextStyle(color: consoleWarning),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  Widget _message(double scale, {required bool compact}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          'CAMPAIGN COMPLETE',
          style: TextStyle(
            fontSize: 13 * scale,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
            color: campaignRouteInk,
          ),
        ),
      ),
      SizedBox(height: (compact ? 8 : 14) * scale),
      Semantics(
        header: true,
        child: Text(
          'Aster is back online.',
          style: consoleTitle.copyWith(
            fontSize: (compact ? 40 : 52) * scale,
            fontWeight: FontWeight.w700,
            color: const Color(0xffffeed8),
          ),
        ),
      ),
      SizedBox(height: (compact ? 10 : 16) * scale),
      Text(
        '“Port Kestrel, this is Aster.\nWe have the core. The line is open.”',
        style: TextStyle(
          fontSize: (compact ? 16 : 19) * scale,
          height: 1.35,
          color: const Color(0xffd8cbb9),
        ),
      ),
    ],
  );

  Widget _record(double scale, bool short) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '$legs legs cleared',
        style: consoleTitle.copyWith(
          fontSize: (short ? 20 : 24) * scale,
          color: campaignRouteInk,
        ),
      ),
      SizedBox(height: 8 * scale),
      _CompletedRail(legs: legs, height: 32 * scale),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              departureStation,
              style: TextStyle(fontSize: 13 * scale, color: consoleMuted),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              destinationStation,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 13 * scale, color: consoleMuted),
            ),
          ),
        ],
      ),
      SizedBox(height: (short ? 14 : 24) * scale),
      Wrap(
        spacing: 20 * scale,
        runSpacing: 10,
        children: [
          ConsoleReading('TRAIN HULL', '$hull%', scale: scale),
          ConsoleReading('TERMINAL', '$terminal%', scale: scale),
          ConsoleReading('FINAL LEG TIME', elapsed, scale: scale),
        ],
      ),
      SizedBox(height: 8 * scale),
      Text(
        '$intercepted contacts intercepted · $disabled drives disabled',
        style: TextStyle(fontSize: 13 * scale, color: consoleMuted),
      ),
    ],
  );
}

class _CompletedRail extends StatelessWidget {
  const _CompletedRail({required this.legs, required this.height});

  final int legs;
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 780),
    curve: Curves.easeOutCubic,
    builder: (context, progress, _) => CustomPaint(
      size: Size(double.infinity, height),
      painter: _CompletedRailPainter(legs, progress),
    ),
  );
}

class _CompletedRailPainter extends CustomPainter {
  const _CompletedRailPainter(this.legs, this.progress);

  final int legs;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 32;
    final inset = 10 * scale;
    final y = size.height / 2;
    final end = math.max(inset, size.width - inset);
    final active = inset + (end - inset) * progress;
    final dim = Paint()..color = const Color(0xff645344);
    final lit = Paint()..color = campaignRouteInk;
    canvas.drawLine(Offset(inset, y), Offset(end, y), dim..strokeWidth = scale);
    canvas.drawLine(
      Offset(inset, y),
      Offset(active, y),
      lit..strokeWidth = 2 * scale,
    );
    for (var index = 0; index <= legs; index++) {
      final x = inset + (end - inset) * index / legs;
      final radius = (index == 0 || index == legs ? 4.0 : 2.5) * scale;
      canvas.drawCircle(Offset(x, y), radius, x <= active ? lit : dim);
    }
    if (progress >= .9) {
      canvas.drawCircle(
        Offset(end, y),
        8 * scale,
        Paint()
          ..color = campaignRouteInk.withValues(alpha: .68)
          ..strokeWidth = scale
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_CompletedRailPainter oldDelegate) =>
      legs != oldDelegate.legs || progress != oldDelegate.progress;
}
