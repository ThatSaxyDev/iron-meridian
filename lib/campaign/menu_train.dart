import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../gameplay/chart/contact_projection.dart';

const _travelPerLoop = 112.0;
const _wheelRadiansPerLoop = 5 * 2 * math.pi;
const _wheelRadius = _travelPerLoop / _wheelRadiansPerLoop;

class MenuTrain extends StatefulWidget {
  const MenuTrain({super.key});

  @override
  State<MenuTrain> createState() => _MenuTrainState();
}

class _MenuTrainState extends State<MenuTrain>
    with SingleTickerProviderStateMixin {
  late final AnimationController _travel = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _travel.stop();
      _travel.value = 0;
    } else if (!_travel.isAnimating) {
      _travel.repeat();
    }
  }

  @override
  void dispose() {
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const CustomPaint(painter: _Night()),
      RepaintBoundary(child: CustomPaint(painter: _Track(_travel))),
      const RepaintBoundary(child: CustomPaint(painter: _Train())),
      RepaintBoundary(child: CustomPaint(painter: _Wheelsets(_travel))),
      CustomPaint(painter: _TextShade()),
    ],
  );
}

class _RailShot {
  _RailShot(Size viewport)
    : center = Offset(
        viewport.width >= 820
            ? viewport.width / 2 +
                  math.min(viewport.width * .23, viewport.height * .47)
            : viewport.width * .56,
        viewport.height * (viewport.width >= 820 ? .54 : .27),
      ),
      assembly = Size(
        math.min(
          viewport.width * (viewport.width >= 820 ? .64 : 1.04),
          viewport.height * 1.12,
        ),
        viewport.height * (viewport.width >= 820 ? .64 : .40),
      );

  final Offset center;
  final Size assembly;
  double get scale => math.min(assembly.width / 140, assembly.height / 57);
  static const yaw = -.57;
  static final _cos = math.cos(yaw);
  static final _sin = math.sin(yaw);

  Offset project(double along, double cross, [double up = 0]) =>
      center +
      Offset(
            along * _cos - cross * _sin,
            (along * _sin + cross * _cos) * .53 - up * .89,
          ) *
          scale;
}

class _Night extends CustomPainter {
  const _Night();

  @override
  void paint(Canvas canvas, Size size) {
    final shot = _RailShot(size);
    final radius = math.max(shot.assembly.width * .5, 1.0);
    final rect = Rect.fromCircle(
      center: shot.center - Offset(0, radius * .32),
      radius: radius * 1.5,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xff272727), Color(0xff101010), Color(0xff000000)],
          stops: [0, .55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Night oldDelegate) => false;
}

class _Track extends CustomPainter {
  _Track(this.animation) : super(repaint: animation);
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final shot = _RailShot(size);
    if (shot.scale <= 0) return;
    // This camera travels at the locomotive's speed. Rail fixtures pass under
    // the wheelsets in the same projection as the locomotive mesh.
    final distance = animation.value * _travelPerLoop;
    final reach = size.longestSide / shot.scale * 1.5;
    final bed = Path()
      ..addPolygon([
        shot.project(-reach, -16),
        shot.project(reach, -16),
        shot.project(reach, 16),
        shot.project(-reach, 16),
      ], true);
    canvas.drawPath(bed, Paint()..color = const Color(0x92181818));
    final ties = Paint()
      ..color = const Color(0xff3f3f3f)
      ..strokeWidth = math.max(1, shot.scale * .44);
    final first = ((-reach + distance) / 7).floor();
    final last = ((reach + distance) / 7).ceil();
    for (var i = first; i <= last; i++) {
      final along = i * 7.0 - distance;
      canvas.drawLine(shot.project(along, -13), shot.project(along, 13), ties);
    }
    final rail = Paint()
      ..color = const Color(0xff898989)
      ..strokeWidth = math.max(1.1, shot.scale * .3);
    for (final lateral in [-8.0, 8.0]) {
      canvas.drawLine(
        shot.project(-reach, lateral),
        shot.project(reach, lateral),
        rail,
      );
    }
    // Nearby cut walls drift past on either side. Distant silhouettes move
    // more slowly, keeping the scene grounded outside the track bed.
    for (final side in [-1, 1]) {
      _embankment(
        canvas,
        shot,
        reach,
        distance * .36,
        side * 40.0,
        const Color(0xff202020),
        .11,
        _travelPerLoop * .36,
      );
      _embankment(
        canvas,
        shot,
        reach,
        distance * .75,
        side * 26.0,
        const Color(0xff323232),
        .16,
        _travelPerLoop * .75,
      );
    }
  }

  void _embankment(
    Canvas canvas,
    _RailShot shot,
    double reach,
    double distance,
    double lateral,
    Color tint,
    double height,
    double cycle,
  ) {
    final line = Path();
    final start = ((-reach + distance) / cycle).floor() - 1;
    final end = ((reach + distance) / cycle).ceil() + 1;
    for (var repeat = start; repeat <= end; repeat++) {
      for (final (along, offset) in const [
        (0.0, 1.0),
        (.20, 2.0),
        (.39, 7.0),
        (.72, 5.0),
        (.88, .5),
      ]) {
        final at = shot.project(
          (repeat + along) * cycle - distance,
          lateral + offset * lateral.sign,
          offset * height,
        );
        if (repeat == start && along == 0) {
          line.moveTo(at.dx, at.dy);
        } else {
          line.lineTo(at.dx, at.dy);
        }
      }
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = tint
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_Track oldDelegate) => oldDelegate.animation != animation;
}

class _Train extends CustomPainter {
  const _Train();
  static final _engine = MachineProjection.locomotive();

  @override
  void paint(Canvas canvas, Size size) {
    final shot = _RailShot(size);
    if (shot.scale <= 0) return;
    final contact = Paint()
      ..color = const Color(0xb3000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13);
    canvas.drawLine(
      shot.project(-54, 0),
      shot.project(50, 0),
      contact..strokeWidth = shot.scale * 19,
    );
    final nose = shot.project(56, 0, 15);
    final beam = Path()
      ..addPolygon([nose, shot.project(112, -15), shot.project(112, 15)], true);
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          colors: const [Color(0x3fe8e8e8), Color(0x00e8e8e8)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(beam.getBounds()),
    );
    canvas.save();
    canvas.translate(
      shot.center.dx - shot.assembly.width / 2,
      shot.center.dy - shot.assembly.height * .58,
    );
    _engine.render(
      canvas,
      shot.assembly,
      yaw: _RailShot.yaw,
      driveOut: false,
      hit: false,
      jamOut: false,
      tint: const Color(0xffd5d5d5),
    );
    canvas.restore();
    for (final offset in [-6.0, 6.0]) {
      final lamp = shot.project(54, offset, 14);
      canvas.drawCircle(
        lamp,
        math.max(1.2, shot.scale * .46),
        Paint()..color = const Color(0xfffafafa),
      );
    }
  }

  @override
  bool shouldRepaint(_Train oldDelegate) => false;
}

class _Wheelsets extends CustomPainter {
  _Wheelsets(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final shot = _RailShot(size);
    if (shot.scale < 1) return;
    final rim = Paint()
      ..color = const Color(0xb5adadad)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    final hub = Paint()..color = const Color(0xff797979);
    // At the bottom of the wheel, the rim travels with the receding rail.
    final rotation = -animation.value * _wheelRadiansPerLoop;
    for (final axle in [-36.0, -25.0, 22.0, 33.0]) {
      const outside = 10.7;
      final center = shot.project(axle, outside, 3.1);
      final circle = Path()
        ..addPolygon([
          for (var edge = 0; edge < 16; edge++)
            shot.project(
              axle + math.cos(edge * math.pi / 8) * _wheelRadius,
              outside,
              3.1 + math.sin(edge * math.pi / 8) * _wheelRadius,
            ),
        ], true);
      canvas.drawPath(circle, rim);
      for (var spoke = 0; spoke < 3; spoke++) {
        final angle = rotation + spoke * math.pi * 2 / 3;
        canvas.drawLine(
          center,
          shot.project(
            axle + math.cos(angle) * _wheelRadius,
            outside,
            3.1 + math.sin(angle) * _wheelRadius,
          ),
          rim,
        );
      }
      canvas.drawCircle(center, math.max(1, shot.scale * .28), hub);
    }
  }

  @override
  bool shouldRepaint(_Wheelsets oldDelegate) =>
      oldDelegate.animation != animation;
}

class _TextShade extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width >= 820;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: wide ? Alignment.centerLeft : Alignment.bottomCenter,
          end: wide ? Alignment.centerRight : Alignment.topCenter,
          colors: const [
            Color(0xff000000),
            Color(0xe6000000),
            Color(0x00000000),
          ],
          stops: wide ? const [0, .27, .58] : const [0, .35, .71],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_TextShade oldDelegate) => false;
}
