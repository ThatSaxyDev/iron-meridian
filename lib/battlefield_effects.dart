part of 'console_map.dart';

const _driveInk = Color(0xffe2a66f);

const _rangeSweepAngle = math.pi / 2.6;
const _rangeSweepPeriod = 8.4;
const _rangePulsePeriod = 4.6;
const _rangeInkOpacity = .82;
final _rangeShade = Paint()..color = white.withValues(alpha: .046);
final _rangeRoad = Paint()
  ..color = white.withValues(alpha: .48)
  ..strokeWidth = 3.1
  ..style = PaintingStyle.stroke;
final _rangeRim = Paint()
  ..color = white.withValues(alpha: .38 * _rangeInkOpacity)
  ..strokeWidth = 1.15
  ..style = PaintingStyle.stroke;
final _rangeGrid = Paint()
  ..color = scopeInk.withValues(alpha: .19 * _rangeInkOpacity)
  ..strokeWidth = .9
  ..style = PaintingStyle.stroke;
final _rangeSweep = Paint()
  ..shader = ui.Gradient.sweep(
    Offset.zero,
    [
      scopeInk.withValues(alpha: 0),
      scopeInk.withValues(alpha: .038 * _rangeInkOpacity),
      scopeInk.withValues(alpha: .098 * _rangeInkOpacity),
      scopeInk.withValues(alpha: .22 * _rangeInkOpacity),
    ],
    [0, .46, .82, 1],
    TileMode.clamp,
    0,
    _rangeSweepAngle,
  );

final _rangeBeam = Paint()
  ..color = scopeInk.withValues(alpha: .68 * _rangeInkOpacity)
  ..strokeWidth = 1.65
  ..strokeCap = StrokeCap.round
  ..style = PaintingStyle.stroke;
final _rangePulse = Paint()
  ..strokeWidth = 1.25
  ..style = PaintingStyle.stroke;

// These paths depend on weapon range, never on the train's changing position.
final _rangeShapes = <(double, bool), _RangeShape>{};

_RangeShape _rangeShape(double radius, bool mortar) => _rangeShapes.putIfAbsent(
  (radius, mortar),
  () => _RangeShape(radius, mortar ? mortarMinimumRange : 0),
);

class _RangeShape {
  _RangeShape(double radius, double innerRadius)
    : pulseStart = math.max(innerRadius, radius * .10) {
    final outer = Rect.fromCircle(center: Offset.zero, radius: radius);
    coverage.addOval(outer);
    for (var i = 0; i < 40; i++) {
      rim.addArc(outer, i * math.pi / 20, .068);
    }
    for (var i = 0; i < 8; i++) {
      final direction = Offset.fromDirection(i * math.pi / 4);
      final start = direction * (i.isEven ? pulseStart : radius - 6);
      final end = direction * radius;
      grid
        ..moveTo(start.dx, start.dy)
        ..lineTo(end.dx, end.dy);
    }
    for (final ring in [radius * .40, radius * .70]) {
      if (ring > innerRadius + 4) {
        grid.addOval(Rect.fromCircle(center: Offset.zero, radius: ring));
      }
    }
    final beamStart = Offset.fromDirection(_rangeSweepAngle, innerRadius);
    final beamEnd = Offset.fromDirection(_rangeSweepAngle, radius);
    beam
      ..moveTo(beamStart.dx, beamStart.dy)
      ..lineTo(beamEnd.dx, beamEnd.dy)
      ..addArc(outer, _rangeSweepAngle - .14, .14);
    sweep.addArc(outer, 0, _rangeSweepAngle);
    if (innerRadius > 0) {
      final inner = Rect.fromCircle(center: Offset.zero, radius: innerRadius);
      coverage
        ..fillType = PathFillType.evenOdd
        ..addOval(inner);
      sweep.arcTo(inner, _rangeSweepAngle, -_rangeSweepAngle, false);
    } else {
      sweep.lineTo(0, 0);
    }
    sweep.close();
  }

  final coverage = Path();
  final rim = Path();
  final grid = Path();
  final sweep = Path();
  final beam = Path();
  final double pulseStart;
}

Offset _bearing(double yaw) => Offset(math.cos(yaw), math.sin(yaw));

Offset _muzzleAt(Offset pivot, Gun gun, double heading, int mark) =>
    pivot + _bearing(heading) * _gunMuzzle(gun, mark);

double _shotScale(int mark) => switch (mark) {
  2 => 1.20,
  3 => 1.45,
  4 => 1.70,
  _ => 1.0,
};

Color _shotCore(Color ink, int mark) => Color.lerp(ink, white, switch (mark) {
  2 => .29,
  3 => .60,
  4 => .87,
  _ => .06,
})!;

void _muzzleFlash(Canvas canvas, Signal event, double fade, bool reduced) {
  if (reduced || event.age >= .13) return;
  final gun = event.gun!;
  final kick = (event.heavy ? .27 : .11) - event.age;
  final at =
      _muzzleAt(event.at, gun, event.heading, event.mark) -
      _bearing(event.heading) * _gunRecoil(gun, math.max(0, kick));
  final tint = _weaponInk(gun);
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(event.heading);
  final flashSize = math.sqrt(_shotScale(event.mark));
  canvas.scale(flashSize);
  if (gun == Gun.flechette) {
    for (final y in [-6.5, 0.0, 6.5]) {
      _plate(canvas, tint.withValues(alpha: fade * .75), [
        (-3, y),
        (1, y - 2),
        (10, y),
        (1, y + 2),
      ]);
    }
  } else if (gun == Gun.mortar) {
    final radius = 3 + 20 * event.age;
    canvas.drawCircle(
      const Offset(-3, 0),
      radius,
      Paint()
        ..color = tint.withValues(alpha: fade * .48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      Offset.zero,
      3 + 17 * event.age,
      Paint()..color = tint.withValues(alpha: fade * .5),
    );
  } else if (gun == Gun.arc) {
    final corona = Paint()
      ..color = tint.withValues(alpha: fade * .8)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    for (final side in [-1, 1]) {
      canvas.drawPath(
        Path()
          ..moveTo(-2, side * 4)
          ..lineTo(2, side * 2)
          ..lineTo(5, -side * 2)
          ..lineTo(13, 0),
        corona,
      );
    }
  } else if (gun == Gun.tether || gun == Gun.rocket) {
    final flare = gun == Gun.rocket ? 17.0 : 8.0;
    _plate(canvas, tint.withValues(alpha: fade * .72), [
      (-flare, 0),
      (-3, -3),
      (1, 0),
      (-3, 3),
    ]);
  } else {
    final length = gun == Gun.lance ? 19.0 : 9.0;
    final width = gun == Gun.arc ? 5.0 : 2.8;
    _plate(canvas, tint.withValues(alpha: fade * .65), [
      (-4, 0),
      (1, -width),
      (length, 0),
      (1, width),
    ]);
    _steelRect(
      canvas,
      _shotCore(tint, event.mark).withValues(alpha: fade),
      -1,
      -.7,
      length * .65,
      1.4,
    );
  }
  canvas.restore();
}

Color _weaponInk(Gun? gun) => switch (gun) {
  Gun.repeater => const Color(0xffffba77),
  Gun.lance => const Color(0xffff9e66),
  Gun.mortar => const Color(0xffffbf8d),
  Gun.arc => arcInk,
  Gun.flechette => _dartInk,
  Gun.tether => _tetherInk,
  Gun.rocket => _rocketInk,
  Gun.phalanx => _phalanxInk,
  _ => amber,
};

void _contactImpact(Canvas canvas, Signal event, double t, bool reduced) {
  final fade = 1 - t;
  final at = event.at;
  final paint = Paint()..strokeCap = StrokeCap.round;
  final source = event.from;
  final incoming = source == null ? Offset.zero : at - source;
  final heading = incoming.distanceSquared < .01
      ? event.heading
      : math.atan2(incoming.dy, incoming.dx);
  final axis = _bearing(heading);
  final tint = _weaponInk(event.gun);
  final size = math.sqrt(_shotScale(event.mark));
  final flash = reduced ? fade * .55 : fade;
  if (event.contact case final Contact kind when event.cue == Cue.kill) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(event.heading);
    if (kind == Contact.armor || kind == Contact.demolition || reduced) {
      // A fading plot remains at the last position of the contact.
      final trace = dim.withValues(alpha: fade * .7);
      drawRadarContact(canvas, kind, trace);
      canvas.drawLine(
        const Offset(-4, -4),
        const Offset(4, 4),
        Paint()
          ..color = trace
          ..strokeWidth = 1.2,
      );
    } else {
      for (final side in [-1, 1]) {
        canvas.save();
        canvas.translate(11 * t, side * (2 + 16 * t));
        canvas.rotate(side * t * .8);
        _plate(canvas, _roofSteel.withValues(alpha: fade), [
          (-5, -2),
          (-1, -3),
          (5, 0),
          (-2, 2),
        ]);
        canvas.restore();
      }
    }
    canvas.restore();
  }
  if (event.cue == Cue.disable) {
    final drive = at;
    final cross = _bearing(event.heading + math.pi / 2) * 4;
    paint
      ..color = tint.withValues(alpha: fade)
      ..strokeWidth = 1.5;
    canvas.drawLine(drive - cross, drive + cross, paint);
    return;
  }
  switch (event.gun) {
    case Gun.lance:
      final hot = event.cue == Cue.kill ? fade : math.pow(fade, 1.5).toDouble();
      paint
        ..color = tint.withValues(alpha: hot * .78)
        ..strokeWidth = 3.2 * size;
      canvas.drawLine(at - axis * 7, at + axis * 9, paint);
      paint
        ..color = white.withValues(alpha: flash * .85)
        ..strokeWidth = 1.1;
      canvas.drawLine(at - axis * 6, at + axis * 6, paint);
    case Gun.arc:
      final across = Offset(-axis.dy, axis.dx);
      paint
        ..color = tint.withValues(alpha: fade)
        ..strokeWidth = 1.3;
      canvas.drawLine(at - across * 4 - axis * 3, at + across * 3, paint);
      canvas.drawLine(at + across * 3, at + axis * 5, paint);
    case Gun.mortar:
    case Gun.rocket:
      paint.color = tint.withValues(alpha: flash * .65);
      canvas.drawCircle(at, 2.2 * size, paint);
    case Gun.flechette:
    case Gun.tether:
      paint
        ..color = tint.withValues(alpha: fade)
        ..strokeWidth = 1.6;
      canvas.drawLine(at - axis * 5, at + axis * 3, paint);
    case Gun.phalanx:
    case Gun.repeater:
    case null:
      paint.color = white.withValues(alpha: flash * .85);
      canvas.drawCircle(at, 1.8 * size, paint);
  }
  if (reduced) return;
  final count = event.cue == Cue.kill ? (event.heavy ? 8 : 5) : 3;
  final reach = event.cue == Cue.kill ? (event.heavy ? 35 : 23) : 13;
  paint
    ..color = tint.withValues(alpha: fade * .85)
    ..strokeWidth = 1.35;
  for (var i = 0; i < count; i++) {
    final spread = count > 3 ? i * 2.4 : (i - 1) * .54;
    final direction = _bearing(heading + spread);
    final distance = (reach - (i % 3) * 3) * (1 - fade * fade);
    final start = at + direction * (3 + distance);
    canvas.drawLine(start, start + direction * (2 + 3 * fade), paint);
  }
}

void _newProjectile(Canvas canvas, Round shot, Offset origin, bool reduced) {
  if (shot.gun == Gun.tether) {
    final tip = Offset.lerp(
      origin,
      shot.order == Order.drive
          ? shot.target.drivePoint
          : shot.target.hitPointFrom(origin),
      shot.fraction,
    )!;
    _drawCable(canvas, origin, tip, .88, taut: shot.fraction > .75);
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate((tip - origin).direction);
    canvas.scale(_shotScale(shot.mark));
    _plate(canvas, _tetherInk, [(-6, -2), (0, -2), (5, 0), (0, 2), (-6, 2)]);
    _steelRect(canvas, _shotCore(_tetherInk, shot.mark), -2, -.5, 5, 1);
    canvas.restore();
    return;
  }
  final pos = shot.point;
  if ((pos - shot.origin).distanceSquared <
      (origin - shot.origin).distanceSquared) {
    return;
  }
  canvas.save();
  canvas.translate(pos.dx, pos.dy);
  canvas.rotate(shot.course);
  final size = _shotScale(shot.mark);
  canvas.scale(math.sqrt(size), size);
  if (shot.gun == Gun.flechette) {
    _plate(canvas, shot.order == Order.drive ? _driveInk : _dartInk, [
      (-8, -1.4),
      (0, -1.4),
      (4, 0),
      (0, 1.4),
      (-8, 1.4),
    ]);
    _steelRect(
      canvas,
      _shotCore(shot.order == Order.drive ? _driveInk : _dartInk, shot.mark),
      -3,
      -.45,
      6,
      .9,
    );
  } else if (shot.gun == Gun.phalanx) {
    _steelRect(canvas, _phalanxInk.withValues(alpha: .35), -13, -1.3, 14, 2.6);
    _steelRect(canvas, _shotCore(_phalanxInk, shot.mark), -9, -.55, 10, 1.1);
  } else {
    _plate(canvas, _rocketInk, [
      (-8, -3),
      (-5, -4),
      (3, -3),
      (8, 0),
      (3, 3),
      (-5, 4),
      (-8, 3),
    ]);
    _steelRect(canvas, _edgeSteel, -5, -2, 5, 4);
    _steelRect(canvas, _shotCore(_rocketInk, shot.mark), 3, -.7, 4, 1.4);
    final tail = reduced ? -14.0 : -18.0 - 3 * math.sin(shot.time * 55);
    _plate(canvas, amber, [(-7, -2), (tail, 0), (-7, 2)]);
  }
  canvas.restore();
}

void _contactDriveDetails(Canvas canvas, Bogey unit, bool reduced) {
  if (unit.tetherPost case final post?) {
    final anchor = unit.tetherDrive ? unit.drivePoint : unit.hitPointFrom(post);
    final alpha = (.38 + unit.tetherRemaining * .53).clamp(0.0, .91);
    _drawCable(canvas, post, anchor, alpha, taut: unit.tetherRemaining > .22);
    canvas.drawCircle(anchor, 2.4, Paint()..color = _tetherInk);
  }
  if (unit.driveWear == 0 &&
      unit.driveStress < .6 &&
      unit.driveStagger == 0 &&
      !unit.disabled) {
    return;
  }
  final point = unit.drivePoint;
  final heading = _bearing(unit.pose.$2);
  final normal = Offset(-heading.dy, heading.dx);
  final stalled = unit.driveStagger > 0 || unit.disabled;
  final paint = Paint()
    ..color = _driveInk.withValues(alpha: stalled ? .9 : .46)
    ..strokeWidth = stalled ? 1.65 : 1.1;
  for (final side in [-1, 1]) {
    final wheel = point + normal * (side * 3.8);
    canvas.drawLine(wheel - heading * 3, wheel + heading * 2, paint);
    if (unit.driveStagger > 0 && !reduced) {
      final spark = (1 - unit.driveStagger / .62) * 8;
      canvas.drawLine(
        wheel - heading * spark,
        wheel - heading * (spark + 4) + normal * (side * 2.5),
        paint,
      );
    }
  }
}

void _drawCable(
  Canvas canvas,
  Offset source,
  Offset target,
  double alpha, {
  bool taut = true,
}) {
  final mid = (source + target) / 2 + (taut ? Offset.zero : const Offset(0, 6));
  final strand = Path()
    ..moveTo(source.dx, source.dy)
    ..quadraticBezierTo(mid.dx, mid.dy, target.dx, target.dy);
  final cable = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..color = _shadowSteel.withValues(alpha: alpha);
  canvas.drawPath(strand, cable);
  canvas.drawPath(
    strand,
    cable
      ..strokeWidth = taut ? 1.35 : 1
      ..color = _tetherInk.withValues(alpha: alpha),
  );
}

void _rocketBurst(Canvas canvas, Signal event, double t, bool reduced) {
  final radius = rocketBlastRadius(event.mark);
  final spread = reduced ? radius : radius * (1 - math.pow(1 - t, 3));
  final paint = Paint()
    ..color = _rocketInk.withValues(alpha: (1 - t) * .64)
    ..strokeWidth = 1.8
    ..style = PaintingStyle.stroke;
  final bounds = Rect.fromCircle(center: event.at, radius: spread);
  for (var i = 0; i < 8; i++) {
    canvas.drawArc(bounds, i * math.pi / 4, .50, false, paint);
  }
  paint
    ..color = amber.withValues(alpha: (1 - t) * .33)
    ..style = PaintingStyle.fill;
  canvas.drawCircle(event.at, 4 + 7 * t, paint);
  canvas.drawCircle(
    event.at,
    4 * (1 - t),
    paint
      ..color = _shotCore(
        _rocketInk,
        event.mark,
      ).withValues(alpha: (1 - t) * .9),
  );
}

void _mortarDust(
  Canvas canvas,
  Offset at,
  double t,
  bool reduced,
  double radius,
) {
  final fade = 1 - t;
  final wave = reduced ? radius : radius * (1 - fade * fade * fade);
  final area = Rect.fromCircle(center: at, radius: wave);
  final paint = Paint()
    ..color = const Color(0xffb5aa98).withValues(alpha: fade * .12);
  canvas.drawCircle(at, wave, paint);
  paint
    ..color = const Color(0xffe4d3b9).withValues(alpha: fade * .55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8 * fade + .5;
  for (var i = 0; i < 7; i++) {
    canvas.drawArc(area, i * math.pi * 2 / 7 + .2, .62, false, paint);
  }
  if (!reduced) {
    paint
      ..color = white.withValues(alpha: fade * fade * .55)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(at, 5.5 * fade, paint);
  }
}

void _incendiaryGround(Canvas canvas, IncendiaryPatch patch, bool reduced) {
  final fade = (patch.remaining * 2).clamp(0.0, 1.0);
  final bounds = Rect.fromCircle(center: patch.at, radius: patch.radius);
  final paint = Paint();
  canvas.drawCircle(
    patch.at,
    patch.radius,
    paint..color = const Color(0xff47261b).withValues(alpha: fade * .45),
  );
  paint
    ..color = _rocketInk.withValues(alpha: fade * .55)
    ..strokeWidth = 1.45
    ..style = PaintingStyle.stroke;
  for (var i = 0; i < 6; i++) {
    canvas.drawArc(bounds, i * math.pi / 3 + .1, .64, false, paint);
  }
  paint.style = PaintingStyle.fill;
  for (var i = 0; i < 10; i++) {
    final point =
        patch.at +
        Offset.fromDirection(i * 2.4, patch.radius * (.2 + i % 4 * .18));
    final heat = reduced
        ? .6
        : .62 + math.sin(patch.remaining * 9 + i * 2) * .29;
    canvas.drawRect(
      Rect.fromCenter(center: point, width: 2.6, height: 1.4 + heat),
      paint..color = amber.withValues(alpha: fade * heat),
    );
  }
}
