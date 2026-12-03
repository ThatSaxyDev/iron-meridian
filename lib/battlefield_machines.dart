part of 'console_map.dart';

// Deployed gun hardware uses steel tones. Train and contact symbols use
// a single overhead outline and spare interior markings.
const _dartInk = Color(0xffffd47f);
const _tetherInk = Color(0xff80dfbb);
const _phalanxInk = Color(0xffffe0a2);
const _rocketInk = Color(0xffff9368);
const _screenInk = Color(0xff8ecbd9);
const _repairInk = Color(0xffa8dc93);

const _shadowSteel = Color(0xff111418);
const _darkSteel = Color(0xff272c31);
const _sideSteel = Color(0xff464d56);
const _roofSteel = Color(0xff858e98);
const _edgeSteel = Color(0xffd2d8df);

void _plate(Canvas canvas, Color color, List<(double, double)> vertices) {
  final path = Path()
    ..addPolygon([for (final (x, y) in vertices) Offset(x, y)], true);
  canvas.drawPath(path, Paint()..color = color);
}

void _steelRect(
  Canvas canvas,
  Color color,
  double x,
  double y,
  double width,
  double height,
) {
  canvas.drawRect(Rect.fromLTWH(x, y, width, height), Paint()..color = color);
}

ui.Picture _machinePicture(void Function(Canvas) draw) {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  return recorder.endRecording();
}

Path _symbolPath(List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

void _trainOutline(Canvas canvas, Path path, double width) {
  final glow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..color = friendly.withValues(alpha: .21)
    ..strokeWidth = width + 5;
  canvas.drawPath(path, glow);
  _radarOutline(canvas, path, white, width);
}

void _radarOutline(Canvas canvas, Path path, Color ink, double width) {
  canvas.drawPath(path, Paint()..color = const Color(0xff090b0d));
  canvas.drawPath(
    path,
    Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.bevel
      ..strokeWidth = width,
  );
}

final _locomotivePlan = _machinePicture((canvas) {
  final perimeter = _symbolPath([
    (-13, -7.5),
    (11, -7.5),
    (20, -3.4),
    (20, 3.4),
    (11, 7.5),
    (-13, 7.5),
  ]);
  _trainOutline(canvas, perimeter, 2.65);
  // The white wedge identifies the direction of travel at small scales.
  _plate(canvas, white, [(10, -6.7), (19.5, -3), (19.5, 3), (10, 6.7)]);
  final etched = Paint()
    ..color = friendly
    ..strokeWidth = 1.15;
  canvas.drawLine(const Offset(-7, -7), const Offset(-7, 7), etched);
  canvas.drawLine(const Offset(-3, 0), const Offset(6, 0), etched);
});

const _coachBounds = Rect.fromLTRB(-10.5, -6.1, 10.5, 6.1);

final _coachPlans = [
  for (final rear in [false, true])
    _machinePicture((canvas) {
      final perimeter = _symbolPath([
        (-10.5, -6.1),
        (8.2, -6.1),
        (10.5, -4),
        (10.5, 4),
        (8.2, 6.1),
        (-10.5, 6.1),
      ]);
      _trainOutline(canvas, perimeter, 2.2);
      final interior = Paint()
        ..color = friendly
        ..strokeWidth = 1.35;
      if (rear) {
        canvas.drawLine(const Offset(-5, -2), const Offset(5, -2), interior);
        canvas.drawLine(const Offset(-5, 2), const Offset(5, 2), interior);
      } else {
        for (final x in [-4.0, 0.0, 4.0]) {
          canvas.drawLine(Offset(x, -2), Offset(x, 2), interior);
        }
      }
    }),
];

final _contactSymbols = {
  for (final type in Contact.values.where((kind) => kind.railStock == null))
    type: _contactOutline(type),
};

Path _contactOutline(Contact type) {
  final hull = switch (type) {
    Contact.railRam ||
    Contact.railPursuit ||
    Contact.railBattery ||
    Contact.railBreaker => throw ArgumentError.value(type, 'type'),
    Contact.scout => <(double, double)>[
      (-8, -4),
      (-2, -5.4),
      (10, 0),
      (-2, 5.4),
      (-8, 4),
      (-5, 0),
    ],
    Contact.interceptor => <(double, double)>[
      (-10, -8),
      (-5, -8),
      (1, -4),
      (8, -2.6),
      (13, 0),
      (8, 2.6),
      (1, 4),
      (-5, 8),
      (-10, 8),
      (-7, 3),
      (-9, 0),
      (-7, -3),
    ],
    Contact.jammer => <(double, double)>[
      (-9, -9),
      (3, -9),
      (2, -4),
      (10, -2.8),
      (10, 2.8),
      (2, 4),
      (3, 9),
      (-9, 9),
      (-7, 3),
      (-7, -3),
    ],
    Contact.armor => <(double, double)>[
      (-14, -7),
      (-10, -10.5),
      (9, -10.5),
      (15, -5),
      (15, 5),
      (9, 10.5),
      (-10, 10.5),
      (-14, 7),
    ],
    Contact.demolition => <(double, double)>[
      (-12, -8.5),
      (0, -8.5),
      (4, -4),
      (10, -4),
      (12, -6),
      (15, -6),
      (15, 6),
      (12, 6),
      (10, 4),
      (4, 4),
      (0, 8.5),
      (-12, 8.5),
    ],
    Contact.ward => <(double, double)>[
      (-12, -7),
      (-6, -10),
      (7, -10),
      (12, -5),
      (14, 0),
      (12, 5),
      (7, 10),
      (-6, 10),
      (-12, 7),
    ],
    Contact.tender => <(double, double)>[
      (-13, -9),
      (-4, -9),
      (0, -6),
      (9, -6),
      (13, -3),
      (13, 3),
      (9, 6),
      (0, 6),
      (-4, 9),
      (-13, 9),
    ],
    Contact.ram => <(double, double)>[
      (-12, -6),
      (-8, -9),
      (0, -8),
      (5, -11),
      (15, -11),
      (11, 0),
      (15, 11),
      (5, 11),
      (0, 8),
      (-8, 9),
      (-12, 6),
    ],
  };
  return _symbolPath(hull);
}

// The same contact symbol is used on the chart, in inspection and on wrecks.
void drawRadarContact(Canvas canvas, Contact type, Color ink) {
  if (type.railStock != null) {
    _railEngine(canvas, type, ink);
    return;
  }
  _radarOutline(canvas, _contactSymbols[type]!, ink, 1.55);
  final line = Paint()
    ..color = ink.withValues(alpha: ink.a * .72)
    ..strokeWidth = 1.05
    ..strokeCap = StrokeCap.square;
  switch (type) {
    case Contact.railRam:
    case Contact.railPursuit:
    case Contact.railBattery:
    case Contact.railBreaker:
      return;
    case Contact.scout:
      canvas.drawLine(const Offset(-3, 0), const Offset(4, 0), line);
    case Contact.interceptor:
      for (final side in [-1, 1]) {
        canvas.drawLine(Offset(-6, side * 4), Offset(1, side * 1.5), line);
      }
    case Contact.jammer:
      for (final side in [-1, 1]) {
        final y = side * 5.2;
        canvas.drawLine(Offset(-6, y), Offset(-1, y), line);
        canvas.drawLine(Offset(-3.5, y - 2), Offset(-3.5, y + 2), line);
      }
    case Contact.armor:
      for (final y in [-6.0, 6.0]) {
        canvas.drawLine(Offset(-10, y), Offset(9, y), line);
      }
      canvas.drawLine(const Offset(-1, 0), const Offset(10, 0), line);
    case Contact.demolition:
      canvas.drawLine(const Offset(12, -5), const Offset(12, 5), line);
      canvas.drawLine(const Offset(-5, 0), const Offset(9, 0), line);
    case Contact.ward:
      canvas.drawArc(
        const Rect.fromLTRB(-9, -7, 9, 7),
        -1.22,
        2.44,
        false,
        line..color = _screenInk.withValues(alpha: ink.a),
      );
      canvas.drawCircle(const Offset(-3, 0), 2, line);
    case Contact.tender:
      line.color = _repairInk.withValues(alpha: ink.a);
      canvas.drawLine(const Offset(-9, 0), const Offset(1, 0), line);
      canvas.drawLine(const Offset(-4, -5), const Offset(-4, 5), line);
    case Contact.ram:
      for (final side in [-1, 1]) {
        canvas.drawLine(Offset(0, side * 4), Offset(10, side * 7), line);
      }
      canvas.drawLine(const Offset(-9, 0), const Offset(6, 0), line);
  }
}

void _contactLamp(Canvas canvas, Bogey unit, Color tint, bool reducedMotion) {
  if (unit.disabled) {
    final line = Paint()
      ..color = tint
      ..strokeWidth = 1.3;
    canvas.drawLine(const Offset(-4, -3), const Offset(2, 3), line);
    canvas.drawLine(const Offset(-4, 3), const Offset(2, -3), line);
    return;
  }
  if (unit.surged && unit.tetherRemaining == 0) {
    _steelRect(canvas, _rocketInk, -11, -3, 3, 6);
  }
  if (unit.windup > 0) {
    final load = (unit.windup / unit.attackWindup).clamp(0.0, 1.0);
    _steelRect(canvas, red, 3, -1.2, 2 + load * 6, 2.4);
  }
  if (!reducedMotion && unit.flash > 0) {
    _steelRect(canvas, white.withValues(alpha: unit.flash * 3), -3, -3, 6, 6);
  }
}

double _gunRecoil(Gun gun, double kick) => kick * (gun == Gun.mortar ? 21 : 27);

double _gunMuzzle(Gun gun, int level) => switch (gun) {
  Gun.repeater => 19 + (level - 1) * 1.0,
  Gun.lance => 23 + (level - 1) * 1.5,
  Gun.mortar => 2,
  Gun.arc => 19 + (level - 1) * 1.5,
  Gun.flechette => 15 + (level - 1) * .8,
  Gun.tether => 18 + (level - 1),
  Gun.rocket => 18 + (level - 1) * 1.3,
  Gun.phalanx => 20 + (level - 1),
};

void drawGunMark(
  Canvas canvas,
  Gun gun,
  Color color, {
  double recoil = 0,
  double charge = 0,
  double burst = 0,
  int level = 1,
}) {
  final alpha = color.a;
  Color steel(Color ink) => ink.withValues(alpha: alpha);
  final base = steel(_darkSteel);
  final body = steel(_sideSteel);
  final face = steel(_roofSteel);
  final edge = steel(_edgeSteel);
  final recess = steel(_shadowSteel);
  final step = (level - 1).toDouble();
  final muzzle = _gunMuzzle(gun, level);
  final load = color.withValues(alpha: alpha * (.55 + charge * .45));

  // Anchored saddle. Only the working parts move under recoil.
  _plate(canvas, base, [
    (-11 - step, -5 - step),
    (1, -9 - step),
    (8, -5),
    (8, 5),
    (1, 9 + step),
    (-11 - step, 5 + step),
  ]);
  if (level == 4) {
    final brace = Paint()
      ..color = load
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset.zero, 12.5, brace);
  }
  if (gun == Gun.phalanx) {
    final saddle = Paint()
      ..color = edge
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset.zero, 12, saddle);
    canvas.drawArc(
      const Rect.fromLTWH(-15, -15, 30, 30),
      2.15,
      2.0,
      false,
      saddle..color = color.withValues(alpha: alpha * (.35 + .65 * charge)),
    );
  }
  if (level >= 2) {
    for (final y in [-8.0, 5.0]) {
      _steelRect(canvas, edge, -12 - step, y, 4 + step * 2, 3);
    }
  }
  canvas.save();
  canvas.translate(-recoil, 0);
  if (gun == Gun.mortar) canvas.scale(1 + recoil * .019, 1 + recoil * .025);
  switch (gun) {
    case Gun.repeater:
      _plate(canvas, face, [
        (-9 - step, -5),
        (-2, -7 - step),
        (7, -4),
        (7, 4),
        (-2, 7 + step),
        (-9 - step, 5),
      ]);
      _steelRect(canvas, edge, 4, -1.7, muzzle - 4, 3.4);
      _steelRect(canvas, body, muzzle - 4, -2.3, 4, 4.6);
      _steelRect(canvas, recess, -7 - step, -2.3, 9 + step, 4.6);
      _steelRect(canvas, color, -5 - step, -1.15, 4, 2.3);
      _steelRect(canvas, load, muzzle - 6, -.6, 6, 1.2);
      for (var i = 0; i < 4; i++) {
        _steelRect(canvas, face, 4 + i * 2.0, -2.9, .9, 5.8);
      }
      if (level >= 3) _steelRect(canvas, face, -10, 4, 9, 4.5);
    case Gun.lance:
      _plate(canvas, face, [
        (-12 - step, -6 - step),
        (2, -6 - step),
        (8, -4),
        (8, 4),
        (2, 6 + step),
        (-12 - step, 6 + step),
      ]);
      _steelRect(canvas, recess, -9 - step, -3, 17, 6);
      for (final side in [-1, 1]) {
        final y = side * (4 + step * .55);
        _steelRect(canvas, edge, 4, y - 1, muzzle - 4, 2 + step * .35);
        _steelRect(canvas, face, muzzle - 4, y - 1.8, 4, 3.6);
      }
      _steelRect(canvas, load, -7 - step, -1.1, 6 + charge * 10, 2.2);
      _steelRect(canvas, load, 6 + 13 * charge, -.7, 3, 1.4);
      for (final x in [6.0, 12.0, muzzle - 4]) {
        _steelRect(canvas, body, x, -4.4, 1.8, 8.8);
      }
      if (level >= 3) _steelRect(canvas, load, -11, -5.7, 8, 1.6);
    case Gun.mortar:
      for (final y in [-7.5 - step, 4.8 + step]) {
        _steelRect(canvas, face, -9 - step, y, 13 + step, 2.7);
      }
      _steelRect(canvas, body, -11, -4.5, 14, 9);
      _steelRect(canvas, edge, -8, -3.5, 10, 1.3);
      final center = Offset(2, 0);
      final tube = Paint()..color = edge;
      canvas.drawCircle(center, 6 + step * .85, tube);
      canvas.drawCircle(center, 4.1 + step * .65, tube..color = recess);
      canvas.drawCircle(center, 1.5, tube..color = load);
      for (var i = 0; i < 6; i++) {
        final brace = Offset.fromDirection(i * math.pi / 3, 7 + step * .8);
        canvas.drawCircle(center + brace, .9, tube..color = face);
      }
      if (level >= 3) _steelRect(canvas, face, -10, -5, 4, 10);
    case Gun.arc:
      _plate(canvas, face, [
        (-11 - step, -6),
        (2, -6),
        (8, 0),
        (2, 6),
        (-11 - step, 6),
      ]);
      _steelRect(canvas, recess, -8 - step, -3.1, 10, 6.2);
      _steelRect(canvas, load, -7 - step, -1.2, 7 + charge * 5, 2.4);
      _steelRect(
        canvas,
        load.withValues(alpha: alpha * charge),
        muzzle - 3,
        -3,
        1,
        6,
      );
      for (final side in [-1, 1]) {
        final arm = _path([
          Offset(1, side * 4),
          Offset(8, side * (7 + step)),
          Offset(muzzle - 4, side * (7 + step)),
          Offset(muzzle, side * 3),
        ]);
        canvas.drawPath(
          arm,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.1 + step * .5,
        );
        _steelRect(canvas, load, muzzle - 4, side * (6 + step) - 1, 3.5, 2);
        for (var i = 0; i < 3; i++) {
          _steelRect(
            canvas,
            face,
            8 + i * 2.1,
            side * (7 + step) - 1.7,
            1.1,
            3.4,
          );
        }
        if (level >= 3) {
          _steelRect(canvas, face, -9, side * 6 - 1.8, 8, 3.6);
        }
      }
    case Gun.flechette:
      _plate(canvas, face, [
        (-11, -8),
        (3, -9),
        (8, -6),
        (8, 6),
        (3, 9),
        (-11, 8),
      ]);
      for (final y in [-6.5, 0.0, 6.5]) {
        _steelRect(canvas, edge, -2, y - 1.5, muzzle + 2, 3);
        _steelRect(canvas, recess, muzzle - 3, y - 1.1, 3, 2.2);
        _steelRect(canvas, load, muzzle - 2, y - .55, 2, 1.1);
        _steelRect(canvas, face, muzzle - 7, y - 2, 1.5, 4);
        _steelRect(canvas, steel(_dartInk), -8, y - 1.1, 4 + step, 2.2);
      }
    case Gun.tether:
      _steelRect(canvas, body, -10 - step, -6, 13 + step, 12);
      final winding = Paint()
        ..style = PaintingStyle.stroke
        ..color = load
        ..strokeWidth = .85;
      for (var i = 0; i < math.min(level, 3); i++) {
        final y = (i - (math.min(level, 3) - 1) / 2) * 5;
        final drum = Offset(-5 - step, y);
        canvas.drawCircle(drum, 2.9, Paint()..color = edge);
        canvas.drawCircle(drum, 1.45, Paint()..color = recess);
        canvas.drawArc(
          Rect.fromCircle(center: drum, radius: 2.0),
          charge * 4.5,
          3.7,
          false,
          winding,
        );
      }
      _steelRect(canvas, edge, 0, -2, muzzle, 4);
      _plate(canvas, steel(_tetherInk), [
        (muzzle - 5, -4),
        (muzzle, 0),
        (muzzle - 5, 4),
      ]);
    case Gun.rocket:
      for (final y in [-6.0, 6.0]) {
        _plate(canvas, body, [
          (-11, y - 4),
          (muzzle, y - 4),
          (muzzle, y + 4),
          (-11, y + 4),
        ]);
        _steelRect(canvas, face, -9, y - 2.8, muzzle + 7, 5.6);
        _steelRect(canvas, recess, muzzle - 4, y - 2.6, 4, 5.2);
        _steelRect(canvas, load, muzzle - 3, y - .65, 2.5, 1.3);
        for (final x in [-3.0, 7.0]) {
          _steelRect(canvas, edge, x, y - 3, 1.8, 6);
        }
        _steelRect(canvas, steel(_rocketInk), -3, y - 2.8, 2 + step, 5.6);
      }
      _steelRect(canvas, base, -12, -2, 17, 4);
      _steelRect(canvas, load, -8, -1, 8 + 3 * charge, 2);
    case Gun.phalanx:
      _plate(canvas, body, [
        (-13, -6),
        (-9, -9),
        (2, -9),
        (7, 0),
        (2, 9),
        (-9, 9),
        (-13, 6),
      ]);
      _steelRect(canvas, edge, -10, 3, 13, 4);
      _steelRect(canvas, face, -6, -6, muzzle + 3, 12);
      _steelRect(canvas, recess, 4, -4.6, muzzle - 4, 9.2);
      _steelRect(canvas, edge, 3, -7, 3.3, 14);
      _steelRect(canvas, edge, muzzle - 4, -6.7, 4, 13.4);
      for (var chamber = 0; chamber < 6; chamber++) {
        final phase = chamber * math.pi / 3 + burst * 31;
        final offset = math.sin(phase) * 4.8;
        if (math.cos(phase) < -.18) continue;
        _steelRect(canvas, face, 6, offset - .55, muzzle - 10, 1.1);
        _steelRect(
          canvas,
          burst > 0 ? _phalanxInk : recess,
          muzzle - 2,
          offset - .7,
          2,
          1.4,
        );
      }
      _steelRect(
        canvas,
        load,
        -10,
        -6,
        2,
        11 * (burst > 0 ? burst / Gun.phalanxBurstDuration : charge),
      );
  }
  if (level == 4) {
    final (x, y, width, height) = switch (gun) {
      Gun.repeater => (-11.0, 4.0, 11.0, 3.0),
      Gun.lance => (11.0, -7.5, 2.8, 15.0),
      Gun.mortar => (-12.0, -5.0, 3.5, 10.0),
      Gun.arc => (9.0, -9.0, 3.3, 2.4),
      Gun.flechette => (8.0, -8.5, 2.6, 17.0),
      Gun.tether => (-13.0, -6.5, 3.0, 13.0),
      Gun.rocket => (-1.0, -11.5, 2.8, 23.0),
      Gun.phalanx => (muzzle - 9, -7.7, 2.6, 15.4),
    };
    _steelRect(canvas, edge, x, y, width, height);
    if (gun == Gun.arc) _steelRect(canvas, edge, x, -y - height, width, height);
  }
  canvas.restore();
}

void _drawWeaponsBus(Canvas canvas) {
  const hot = Color(0xffffb449);
  final paint = Paint();
  for (final y in [-4.25, 4.25]) {
    final strip = Rect.fromCenter(center: Offset(-4, y), width: 14, height: 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(strip.inflate(2.4), const Radius.circular(2)),
      paint..color = hot.withValues(alpha: .32),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(strip, const Radius.circular(.6)),
      paint..color = hot,
    );
    canvas.drawRect(strip.deflate(.59), paint..color = const Color(0xffffe4ae));
  }
}

void _drawRoofSaddle(Canvas canvas) {
  _plate(canvas, _darkSteel, [
    (-8.0, -3.25),
    (6.5, -3.25),
    (8.0, -2),
    (8.0, 2),
    (6.5, 3.25),
    (-8.0, 3.25),
  ]);
  for (final side in [-1, 1]) {
    _steelRect(canvas, _roofSteel, -7, side * 3.3 - .34, 13.4, .68);
  }
}

void _drawRoofRepeater(
  Canvas canvas, {
  required bool weapons,
  required double recoil,
}) {
  final ink = weapons ? const Color(0xffffb449) : _edgeSteel;
  final bearing = Paint()..color = _shadowSteel;
  canvas.drawCircle(Offset.zero, 4.6, bearing);
  canvas.drawArc(
    const Rect.fromLTWH(-4.4, -4.4, 8.8, 8.8),
    1.14,
    2.05,
    false,
    bearing
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = weapons ? 1.85 : 1.1,
  );
  canvas.save();
  canvas.translate(-recoil * TrainDefense.recoilTravel, 0);
  _plate(canvas, _shadowSteel, [
    (-5.7, -3.05),
    (2.6, -3.05),
    (5.5, -1.75),
    (5.5, 1.75),
    (2.6, 3.05),
    (-5.7, 3.05),
  ]);
  _plate(canvas, _sideSteel, [
    (-4.8, -2.4),
    (2.4, -2.4),
    (4.7, -1.25),
    (4.7, 1.25),
    (2.4, 2.4),
    (-4.8, 2.4),
  ]);
  _steelRect(canvas, _roofSteel, -4.8, -2.4, 6.8, .75);
  const muzzle = TrainDefense.muzzleReach;
  _steelRect(canvas, _shadowSteel, 3, -1.55, muzzle - 3, 3.1);
  _steelRect(canvas, _edgeSteel, 4, -.82, muzzle - 4, 1.64);
  _steelRect(canvas, ink, muzzle - 2.6, -1.47, 2.6, 2.94);
  canvas.restore();
}
