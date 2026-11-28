import 'dart:math' as math;
import 'dart:ui';

typedef SoundPosition = ({double gain, double pan, double distance});

/// The listener uses the animated chart transform, in logical pixels.
class ChartListener {
  const ChartListener({
    required this.center,
    required this.viewport,
    required this.magnification,
    required this.zoom,
  });

  final Offset center;
  final Size viewport;
  final double magnification, zoom;

  SoundPosition hear(Offset source) {
    final delta = (source - center) * magnification;
    final x = delta.dx / math.max(1, viewport.width * .5);
    final y = delta.dy / math.max(1, viewport.height * .5);
    final separation = x * x + y * y;
    final scale = ((zoom - 1) / 3.6).clamp(0.0, 1.0);
    final detail = scale * scale * (3 - 2 * scale);
    // Even a centered source is distant in the full-chart view.
    final perspective = .14 + .86 * detail;
    final focus = 1 / (1 + 2.8 * separation + 1.7 * separation * separation);
    return (
      gain: perspective * focus,
      pan: (x / math.sqrt(.38 + x * x)) * (.37 + .57 * detail),
      distance: 1 - detail * focus,
    );
  }
}

/// Keep several simultaneous engines audible as one bounded layer per
/// vehicle family. The loudest sources determine the balance and speed.
class MotionMix {
  double _power = 0;
  double _pan = 0;
  double _speed = 0;
  double _strongest = 0;

  void add(SoundPosition position, double speed) {
    final strength = position.gain * speed.clamp(0.0, 1.0);
    final power = strength * strength;
    _power += power;
    _pan += power * position.pan;
    _speed += power * speed;
    _strongest = math.max(_strongest, strength);
  }

  ({double gain, double pan, double speed}) get level => (
    // A crowded distant sector stays distant even if many engines overlap.
    gain: math.min(math.sqrt(_power), _strongest * 1.45).clamp(0.0, 1.0),
    pan: _power == 0 ? 0 : _pan / _power,
    speed: _power == 0 ? 0 : (_speed / _power).clamp(0.0, 1.15),
  );
}
