import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ui/rail_ui.dart';

class TutorialBriefing extends StatefulWidget {
  const TutorialBriefing({
    super.key,
    required this.onProceed,
    required this.onSkip,
  });

  final VoidCallback onProceed, onSkip;

  @override
  State<TutorialBriefing> createState() => _TutorialBriefingState();
}

class _TutorialBriefingState extends State<TutorialBriefing>
    with SingleTickerProviderStateMixin {
  late final _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 860),
  )..forward();
  bool _leaving = false;

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  Future<void> _choose(VoidCallback action) async {
    if (_leaving) return;
    _leaving = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      await _reveal.animateBack(
        0,
        duration: const Duration(milliseconds: 210),
        curve: Curves.easeIn,
      );
    }
    if (mounted) action();
  }

  Widget _stage(Widget child, double start, double end) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final progress = _reveal.drive(
      CurveTween(curve: Interval(start, end, curve: Curves.easeOutQuart)),
    );
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: progress.drive(
          Tween(begin: const Offset(0, .14), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: consoleBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final showChart = bounds.maxWidth >= 660;
            final scale = (bounds.maxHeight / 580).clamp(.82, 1.24);
            final briefing = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _stage(
                  const ConsoleLabel(
                    'IRON FREIGHT  /  SALTLAND',
                    size: 11,
                    color: consoleMuted,
                  ),
                  0,
                  .55,
                ),
                SizedBox(height: 14 * scale),
                _stage(
                  Semantics(
                    header: true,
                    child: Text(
                      'Field tutorial',
                      style: consoleTitle.copyWith(
                        fontSize: 62 * scale,
                        letterSpacing: -1.4,
                      ),
                    ),
                  ),
                  .08,
                  .76,
                ),
                SizedBox(height: 12 * scale),
                _stage(
                  Text(
                    'Learn to deploy guns and escort the train.',
                    style: TextStyle(
                      color: consoleMuted,
                      fontSize: 17 * scale,
                      height: 1.35,
                    ),
                  ),
                  .24,
                  .91,
                ),
                SizedBox(height: 25 * scale),
                _stage(
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      CommandButton(
                        'Proceed',
                        primary: true,
                        autofocus: true,
                        icon: Icons.east_rounded,
                        onPressed: () => _choose(widget.onProceed),
                      ),
                      CommandButton(
                        'Skip',
                        quiet: true,
                        onPressed: () => _choose(widget.onSkip),
                      ),
                    ],
                  ),
                  .38,
                  1,
                ),
              ],
            );
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: (bounds.maxWidth * .09).clamp(25, 86),
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1050),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _stage(
                        const Divider(height: 1, color: consoleTrack),
                        0,
                        .55,
                      ),
                      SizedBox(height: 30 * scale),
                      if (showChart)
                        Row(
                          children: [
                            Expanded(flex: 5, child: briefing),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 4,
                              child: ExcludeSemantics(
                                child: RepaintBoundary(
                                  child: AspectRatio(
                                    aspectRatio: 1.58,
                                    child: CustomPaint(
                                      painter: _BriefingRail(
                                        reduced
                                            ? const AlwaysStoppedAnimation(1.0)
                                            : _reveal,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        briefing,
                      SizedBox(height: 30 * scale),
                      _stage(
                        const Divider(height: 1, color: consoleTrack),
                        .08,
                        .7,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BriefingRail extends CustomPainter {
  _BriefingRail(this.reveal) : super(repaint: reveal);
  final Animation<double> reveal;

  static const _route = <Offset>[
    Offset(4, 148),
    Offset(85, 148),
    Offset(158, 106),
    Offset(252, 106),
    Offset(302, 131),
    Offset(392, 131),
  ];
  static const _upper = <Offset>[
    Offset(0, 70),
    Offset(55, 70),
    Offset(105, 31),
    Offset(199, 31),
    Offset(254, 66),
    Offset(330, 66),
    Offset(392, 131),
  ];
  static const _lower = <Offset>[
    Offset(0, 210),
    Offset(78, 210),
    Offset(145, 178),
    Offset(254, 178),
    Offset(324, 198),
    Offset(392, 131),
  ];
  static const _signal = Color(0xffedbd78);

  Path _path(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ratio = math.min(size.width / 412, size.height / 252);
    canvas
      ..save()
      ..translate(
        (size.width - 412 * ratio) / 2,
        (size.height - 252 * ratio) / 2,
      )
      ..scale(ratio)
      ..translate(10, 14);
    final progress = Curves.easeOutCubic.transform(reveal.value);
    final guide = Paint()
      ..color = consoleText.withValues(alpha: .10 * progress);
    for (var x = 0; x <= 390; x += 13) {
      for (var y = 5; y < 216; y += 13) {
        canvas.drawCircle(Offset(x.toDouble(), y.toDouble()), .7, guide);
      }
    }

    final mapInk = Paint()
      ..color = consoleText.withValues(alpha: .33 * progress)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    canvas.drawPath(_path(_upper), mapInk);
    canvas.drawPath(_path(_lower), mapInk);

    final route = _path(_route).computeMetrics().single;
    final line = (reveal.value / .78).clamp(0.0, 1.0);
    final distance = route.length * Curves.easeOutQuart.transform(line);
    final railInk = Paint()
      ..color = consoleText.withValues(alpha: .78 * progress)
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke;
    canvas.drawPath(route.extractPath(0, distance), railInk);
    for (var at = 9.0; at < distance; at += 9) {
      final mark = route.getTangentForOffset(at)!;
      final normal = Offset.fromDirection(mark.angle + math.pi / 2, 3.5);
      canvas.drawLine(mark.position - normal, mark.position + normal, railInk);
    }

    final signalProgress = ((reveal.value - .25) / .75).clamp(0.0, 1.0);
    if (signalProgress > 0) {
      final trainAt =
          18 +
          route.length * .52 * Curves.easeOutCubic.transform(signalProgress);
      final opacity = (signalProgress * 4).clamp(0.0, 1.0);
      final body = Paint()..color = consoleText.withValues(alpha: opacity);
      final signal = Paint()..color = _signal.withValues(alpha: opacity);
      for (var car = 2; car >= 0; car--) {
        final mark = route.getTangentForOffset(
          math.max(5, trainAt - car * 23),
        )!;
        canvas
          ..save()
          ..translate(mark.position.dx, mark.position.dy)
          ..rotate(mark.angle);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: car == 0 ? 20 : 17,
            height: 7,
          ),
          body,
        );
        if (car == 0) {
          canvas.drawRect(const Rect.fromLTWH(10, -1, 4, 2), signal);
        }
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BriefingRail oldDelegate) => oldDelegate.reveal != reveal;
}
