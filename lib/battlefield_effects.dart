part of 'console_map.dart';

Offset _bearing(double yaw) => Offset(math.cos(yaw), math.sin(yaw));

Offset _muzzleAt(Offset pivot, Gun gun, double heading, int mark) =>
    pivot + _bearing(heading) * _gunMuzzle(gun, mark);

void _muzzleFlash(Canvas canvas, Signal event, double fade, bool reduced) {
  if (reduced || event.age >= .13) return;
  final gun = event.gun!;
  final kick = (gun == Gun.lance || gun == Gun.mortar ? .27 : .11) - event.age;
  final at =
      _muzzleAt(event.at, gun, event.heading, event.mark) -
      _bearing(event.heading) * _gunRecoil(gun, math.max(0, kick));
  final tint = gun == Gun.arc ? arcInk : amber;
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(event.heading);
  if (gun == Gun.mortar) {
    canvas.drawCircle(
      Offset.zero,
      3 + 17 * event.age,
      Paint()..color = tint.withValues(alpha: fade * .5),
    );
  } else {
    final length = gun == Gun.lance ? 15.0 : 8.0;
    final width = gun == Gun.arc ? 5.0 : 2.8;
    _plate(canvas, tint.withValues(alpha: fade * .65), [
      (-4, 0),
      (1, -width),
      (length, 0),
      (1, width),
    ]);
    _steelRect(
      canvas,
      white.withValues(alpha: fade),
      -1,
      -.7,
      length * .65,
      1.4,
    );
  }
  canvas.restore();
}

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
  final tint = event.gun == Gun.arc ? arcInk : amber;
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
    final drive = at - _bearing(event.heading) * 6;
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
        ..strokeWidth = 3.2;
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
      paint.color = tint.withValues(alpha: flash * .65);
      canvas.drawCircle(at, 2.2, paint);
    case Gun.repeater:
    case null:
      paint.color = white.withValues(alpha: flash * .85);
      canvas.drawCircle(at, 1.8, paint);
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

void _mortarDust(Canvas canvas, Offset at, double t, bool reduced) {
  final fade = 1 - t;
  final wave = reduced ? mortarRadius : mortarRadius * (1 - fade * fade * fade);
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
