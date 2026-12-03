part of 'console_map.dart';

const _railInk = Color(0xfff5a36f);
const _railPlate = Color(0xff5f4037);
const _railEdge = Color(0xffb77b60);

void _railEngine(Canvas canvas, Contact kind, Color ink) {
  final stock = kind.railStock!;
  final rear = stock == RailStock.breaker ? -25.0 : -12.0;
  final width = stock == RailStock.breaker ? 10.0 : 7.0;
  _steelRect(
    canvas,
    _shadowSteel,
    rear,
    -width - 1.5,
    stock.nose - rear,
    width * 2 + 3,
  );
  _radarOutline(
    canvas,
    _symbolPath([
      (rear, -width),
      (stock.nose - 8, -width),
      (stock.nose, -3.4),
      (stock.nose, 3.4),
      (stock.nose - 8, width),
      (rear, width),
    ]),
    ink,
    1.5,
  );
  switch (stock) {
    case RailStock.ram:
      _plate(canvas, _railEdge, [(4, -6), (12, -3), (15, 0), (12, 3), (4, 6)]);
      for (final y in [-4.0, 1.0]) {
        _steelRect(canvas, ink, -8, y, 6, 2);
      }
    case RailStock.pursuit:
      _steelRect(canvas, _railPlate, -8, -4.4, 11, 8.8);
      _steelRect(canvas, ink, -5, -3, 2, 6);
      _steelRect(canvas, _roofSteel, 5, -2, 6, 4);
    case RailStock.battery:
      for (final y in [-4.4, 1.7]) {
        _steelRect(canvas, _railPlate, -8, y, 17, 2.7);
      }
      _steelRect(canvas, ink, -7, -4, 2, 8);
    case RailStock.breaker:
      _plate(canvas, _railPlate, [
        (-18, -8),
        (6, -8),
        (16, -4),
        (16, 4),
        (6, 8),
        (-18, 8),
      ]);
      for (final x in [-15.0, -7.0, 1.0]) {
        _steelRect(canvas, _railEdge, x, -7.5, 2.5, 15);
      }
      _steelRect(canvas, ink, 12, -3, 8, 6);
  }
}

void _railCarBody(Canvas canvas, RailStock stock, int index, Color ink) {
  final cargo = stock == RailStock.battery && index == 1;
  final half = stock == RailStock.pursuit ? 11.0 : 6.6;
  _radarOutline(
    canvas,
    _symbolPath([(-half, -7), (half, -7), (half, 7), (-half, 7)]),
    ink,
    1.4,
  );
  if (cargo) {
    for (final y in [-3.8, 1.2]) {
      _steelRect(canvas, _railEdge, -4.2, y, 8.4, 2.4);
    }
  }
}

void _railTurret(Canvas canvas, RailStock stock, Color ink) {
  canvas.drawCircle(Offset.zero, 4.7, Paint()..color = _railPlate);
  _steelRect(
    canvas,
    _railEdge,
    1,
    -1.5,
    stock == RailStock.pursuit ? 12 : 9,
    3,
  );
  _steelRect(canvas, ink, -1, -2.6, 3, 5.2);
}

// Stock artwork has only two live states. Wreck colors fade continuously.
final _railEnginePictures = <(Contact, Color), ui.Picture>{};
final _railCarPictures = <(RailStock, int, Color), ui.Picture>{};
final _railTurretPictures = <(RailStock, Color), ui.Picture>{};

extension RailChart on ConsoleMap {
  void _drawRailConsist(
    Canvas canvas,
    Contact kind,
    RailPath route,
    double progress,
    Color ink, {
    Offset? aim,
  }) {
    final stock = kind.railStock!;
    final (at, heading) = route.sample(progress);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(heading);
    final live = ink == _railInk || ink == amber;
    if (live) {
      canvas.drawPicture(
        _railEnginePictures.putIfAbsent((
          kind,
          ink,
        ), () => _machinePicture((canvas) => _railEngine(canvas, kind, ink))),
      );
    } else {
      _railEngine(canvas, kind, ink);
    }
    canvas.restore();
    var coupling = at - _bearing(heading) * 11;
    final couplingInk = Paint()
      ..color = _railEdge.withValues(alpha: ink.a)
      ..strokeWidth = 1.45;
    for (final (index, offset) in stock.carOffsets.indexed) {
      final (car, yaw) = route.sample(progress - offset);
      final half = stock == RailStock.pursuit ? 10.0 : 7.0;
      canvas.drawLine(coupling, car + _bearing(yaw) * half, couplingInk);
      coupling = car - _bearing(yaw) * half;
      canvas.save();
      canvas.translate(car.dx, car.dy);
      canvas.rotate(yaw);
      if (live) {
        canvas.drawPicture(
          _railCarPictures.putIfAbsent(
            (stock, index, ink),
            () => _machinePicture(
              (canvas) => _railCarBody(canvas, stock, index, ink),
            ),
          ),
        );
      } else {
        _railCarBody(canvas, stock, index, ink);
      }
      if (stock != RailStock.battery || index != 1) {
        if (aim != null) canvas.rotate((aim - car).direction - yaw);
        if (live) {
          canvas.drawPicture(
            _railTurretPictures.putIfAbsent(
              (stock, ink),
              () =>
                  _machinePicture((canvas) => _railTurret(canvas, stock, ink)),
            ),
          );
        } else {
          _railTurret(canvas, stock, ink);
        }
      }
      canvas.restore();
    }
  }

  void _railContact(Canvas canvas, Bogey unit) {
    final at = unit.at;
    final stock = unit.railStock!;
    final chosen = identical(run.priority, unit);
    final aim =
        unit.demolitionTarget?.at ??
        (unit.railAttackingTrain ? run.coachPose(1).$1 : null);
    final ink = unit.disabled ? amber : _railInk;
    _drawRailConsist(
      canvas,
      unit.type,
      unit.route,
      unit.progress,
      ink,
      aim: aim,
    );
    _contactDriveDetails(canvas, unit, reducedMotion);
    if (aim != null && unit.windup > 0) {
      final source = run.railGunOrigin(unit);
      final charge = (unit.windup / stock.aimTime).clamp(0.0, 1.0);
      final delta = aim - source;
      final tracer = Paint()
        ..color = red.withValues(alpha: .24 + .55 * charge)
        ..strokeWidth = 1.3;
      canvas.drawLine(source, aim, tracer);
      canvas.drawLine(source, source + delta * charge, tracer..strokeWidth = 2);
      _signalRing(canvas, aim, 18 - 7 * charge, red);
    }
    if (unit.reload > 0 && stock.reloadTime > 0 && !unit.disabled) {
      final (gun, heading) = unit.route.sample(unit.progress - stock.gunOffset);
      final edge = _bearing(heading) * 8;
      final offset = Offset(-edge.dy, edge.dx) * 1.65;
      final ready = (1 - unit.reload / run.railReloadTime(stock)).clamp(
        0.0,
        1.0,
      );
      final from = gun + offset - edge;
      final paint = Paint()..strokeWidth = 2.2;
      canvas.drawLine(from, from + edge * 2, paint..color = rule);
      canvas.drawLine(from, from + edge * (ready * 2), paint..color = amber);
    }
    final width = stock.nose + 5;
    final start = at + Offset(-width * .5, -unit.type.radius - 7);
    final paint = Paint();
    canvas.drawRect(
      Rect.fromLTWH(start.dx, start.dy, width, 2.4),
      paint..color = rule,
    );
    canvas.drawRect(
      Rect.fromLTWH(start.dx, start.dy, width * unit.hullFraction, 2.4),
      paint..color = ink,
    );
    if (!reducedMotion && unit.flash > 0) {
      canvas.drawCircle(
        at,
        3,
        paint..color = white.withValues(alpha: unit.flash * 3),
      );
    }
    if (chosen) _signalRing(canvas, at, unit.type.radius + 10, amber);
  }

  void _railWarnings(Canvas canvas, Rect visible) {
    for (final arrival in run.railArrivals.take(1)) {
      final at = arrival.at;
      final turn = arrival.route.sample(arrival.previewEnd).$1;
      if (!visible.overlaps(Rect.fromPoints(at, turn).inflate(110))) continue;
      canvas.drawPath(
        arrival.preview,
        Paint()
          ..color = _railInk.withValues(alpha: .45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.7 / magnification,
      );
      final t = arrival.opensIn(run.elapsed).ceil();
      _signalRing(canvas, at, 12 / magnification, _railInk);
      _screenTag(
        canvas,
        '${arrival.splits ? 'DEPOT WAVE / BYPASS' : 'DEPOT RAIL WAVE'} · ${arrival.remaining}'
        '${t == 0 ? ' ENTERING' : ' / ${t}s'}',
        at - Offset(0, 20 / magnification),
        color: _railInk,
        size: 11,
        center: true,
      );
    }
  }
}

void _railCombatEffect(Canvas canvas, Signal event, double t, bool reduced) {
  final at = event.at;
  final paint = Paint();
  if (event.cue == Cue.railFire) {
    if (event.from case final target?) {
      canvas.drawLine(
        at,
        target,
        paint
          ..color = _railInk.withValues(alpha: (1 - t) * .83)
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        at,
        4.6 - t * 2,
        paint..color = white.withValues(alpha: 1 - t),
      );
    }
    return;
  }
  final radius = reduced ? 25.0 : 7 + 24.0 * t;
  canvas.drawCircle(
    at,
    radius,
    paint..color = _railPlate.withValues(alpha: (1 - t) * .64),
  );
  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0
    ..color = _railInk.withValues(alpha: 1 - t);
  if (reduced) {
    canvas.drawCircle(at, radius, paint);
    return;
  }
  for (var i = 0; i < 7; i++) {
    final dir = _bearing(i * 2.4);
    final fragment = at + dir * (4 + (i % 3 + 1) * 9 * t);
    canvas.drawLine(fragment, fragment + dir * (6 - 4 * t), paint);
  }
}
