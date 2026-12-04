import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/semantics.dart';

import 'package:flutter/services.dart';

import 'campaign_progress.dart';
import '../gameplay/simulation/operation.dart';
import '../ui/rail_ui.dart';

const campaignRouteInk = Color(0xffedbc7c);
const _cleared = Color(0xffc1b5a4);
const _ahead = Color(0xff7f7566);
const _radian = math.pi / 180;

// Longitudes increase continuously eastbound. The projection wraps at 180°.
const _stations = <(String, double, double)>[
  (departureStation, -128, 18),
  ('Harrow Junction', -111, 24),
  ('Ravine Exchange', -90, 32),
  ('Brine Locks', -62, 42),
  ('Signal Divide', -41, 41),
  ('Kettle Bay', -13, 35),
  ('Divide Junction', 16, 34),
  ('Mason Depot', 45, 35),
  ('Aster Approach', 68, 40),
  ('Winter Port', 89, 56),
  ('Aurora Relay', 106, 62),
  ('Whalebone Crossing', 124, 56),
  ('Meridian Quay', 146, 47),
  ('Saffron Terminal', 165, 35),
  ('Delta Exchange', 184, 28),
  ('Red Mesa Gate', 198, 24),
  ('Storm Signal', 211, 31),
  ('Aster Outer Junction', 222, 38),
  (destinationStation, 232, 46),
];

final _stationIndex = {
  for (final (index, station) in _stations.indexed) station.$1: index,
};
final _routesByDeparture = {
  for (final (name, _, _) in _stations)
    name: campaignMissions.where((mission) => mission.from == name).toList(),
};

// One spline in geographic coordinates. A station has a single tangent for
// both adjacent legs, so highlighting a section cannot change the rail shape.
final _stationSlopes = [
  for (var index = 0; index < _stations.length; index++) _latitudeSlope(index),
];

double _latitudeSlope(int index) {
  final (_, beforeLon, beforeLat) = _stations[math.max(0, index - 1)];
  final (_, afterLon, afterLat) =
      _stations[math.min(_stations.length - 1, index + 1)];
  return (afterLat - beforeLat) / (afterLon - beforeLon);
}

class CampaignGlobe extends StatefulWidget {
  const CampaignGlobe({
    super.key,
    required this.progress,
    required this.selected,
    required this.scale,
    required this.onInspect,
  });

  final CampaignProgress progress;
  final Mission? selected;
  final double scale;
  final void Function(Mission mission, double pan) onInspect;

  @override
  State<CampaignGlobe> createState() => _CampaignGlobeState();
}

class _CampaignGlobeState extends State<CampaignGlobe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController.unbounded(
    vsync: this,
    value: _trainView,
  );

  double get _trainView {
    final longitude = _stations[_stationIndex[widget.progress.station]!].$2;
    return (longitude + (widget.progress.complete ? -30 : 38)) * _radian;
  }

  void _aim(double angle) {
    _spin.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.value = angle;
    } else {
      _spin.animateTo(
        angle,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _center() {
    final delta = math.atan2(
      math.sin(_trainView - _spin.value),
      math.cos(_trainView - _spin.value),
    );
    _aim(_spin.value + delta);
  }

  @override
  void didUpdateWidget(CampaignGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress.station != widget.progress.station) _center();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xff050504),
      border: Border.all(color: const Color(0xff28221b)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final u = widget.scale;
        final radius = math.max(
          1.0,
          math.min(
            size.width * (size.width < size.height ? .59 : .475),
            (size.height - 78 * u) / 1.22,
          ),
        );
        final center = Offset(size.width / 2, (size.height + radius * .78) / 2);
        final current = widget.progress;
        final selectable = {
          ...campaignMissions.where(current.canReplay),
          if (!current.complete) ...current.available,
        };
        return Semantics(
          label: 'Campaign globe',
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Rotate left'): () =>
                _aim(_spin.value - .42),
            const CustomSemanticsAction(label: 'Rotate right'): () =>
                _aim(_spin.value + .42),
          },
          child: Focus(
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _aim(_spin.value - .42);
              } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _aim(_spin.value + .42);
              } else {
                return KeyEventResult.ignored;
              }
              return KeyEventResult.handled;
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _spin.stop(),
                onHorizontalDragUpdate: (event) =>
                    _spin.value -= event.delta.dx / radius,
                onHorizontalDragEnd: (event) {
                  if (MediaQuery.disableAnimationsOf(context)) return;
                  final velocity = (-(event.primaryVelocity ?? 0) / radius)
                      .clamp(-3.3, 3.3);
                  if (velocity.abs() < .16) return;
                  _spin.animateWith(
                    FrictionSimulation(.06, _spin.value, velocity),
                  );
                },
                child: ClipRect(
                  child: Stack(
                    key: const ValueKey('campaign-network'),
                    fit: StackFit.expand,
                    children: [
                      AnimatedBuilder(
                        animation: _spin,
                        builder: (context, _) {
                          final globe = _Projection(
                            center,
                            radius,
                            _spin.value,
                          );
                          return Stack(
                            fit: StackFit.expand,
                            children: [
                              CustomPaint(
                                painter: _GlobePainter(
                                  globe,
                                  current,
                                  widget.selected,
                                  u,
                                ),
                              ),
                              for (final route in selectable)
                                if (globe.railPin(route) case final point?)
                                  if ((Offset.zero & size)
                                      .deflate(23)
                                      .contains(point))
                                    Positioned(
                                      left: point.dx - 22,
                                      top: point.dy - 22,
                                      width: 44,
                                      height: 44,
                                      child: IconButton(
                                        tooltip: route.name,
                                        padding: EdgeInsets.zero,
                                        onPressed: () => widget.onInspect(
                                          route,
                                          (point.dx / size.width - .5) * .72,
                                        ),
                                        icon: _RouteMarker(
                                          selected: route == widget.selected,
                                          scale: u,
                                        ),
                                      ),
                                    ),
                              if (math.cos(_spin.value - _trainView) < .996)
                                Positioned(
                                  bottom: 5,
                                  right: 7 * u,
                                  child: IconButton(
                                    tooltip: 'Center globe on train',
                                    iconSize: 17 * u,
                                    icon: const Icon(
                                      Icons.my_location,
                                      color: consoleMuted,
                                    ),
                                    onPressed: _center,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _RouteMarker extends StatelessWidget {
  const _RouteMarker({required this.selected, required this.scale});
  final bool selected;
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
    width: 10 * scale,
    height: 10 * scale,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? campaignRouteInk : const Color(0xff090807),
      border: Border.all(color: selected ? campaignRouteInk : _cleared),
    ),
  );
}

class _Projection {
  _Projection(this.center, this.radius, this.angle)
    : cosAngle = math.cos(angle),
      sinAngle = math.sin(angle);
  final Offset center;
  final double radius, angle, cosAngle, sinAngle;
  static const _tiltSin = .22;
  static const _tiltCos = .9755;

  (double, double, double) orient(double x, double y, double z) {
    final forward = z * cosAngle + x * sinAngle;
    return (
      x * cosAngle - z * sinAngle,
      y * _tiltCos - forward * _tiltSin,
      y * _tiltSin + forward * _tiltCos,
    );
  }

  (Offset, double) point(double longitude, double latitude) {
    final phi = latitude * _radian;
    final theta = longitude * _radian;
    final horizontal = math.cos(phi);
    final (x, y, depth) = orient(
      horizontal * math.sin(theta),
      math.sin(phi),
      horizontal * math.cos(theta),
    );
    return (center + Offset(x, -y) * radius, depth);
  }

  (double, double) railAt(Mission mission, double t) {
    final start = _stationIndex[mission.from]!;
    final end = _stationIndex[mission.to]!;
    final (_, x0, y0) = _stations[start];
    final (_, x1, y1) = _stations[end];
    final span = x1 - x0;
    final slope0 = _stationSlopes[start] * span;
    final slope1 = _stationSlopes[end] * span;
    final t2 = t * t;
    final t3 = t2 * t;
    final latitude =
        (2 * t3 - 3 * t2 + 1) * y0 +
        (t3 - 2 * t2 + t) * slope0 +
        (-2 * t3 + 3 * t2) * y1 +
        (t3 - t2) * slope1;
    final routes = _routesByDeparture[mission.from]!;
    final branch = routes.length == 1
        ? 0.0
        : (routes.first == mission ? 8 : -8) * 16 * t2 * (1 - t) * (1 - t);
    return (x0 + span * t, latitude + branch);
  }

  Offset? railPin(Mission mission) {
    final (lon, lat) = railAt(mission, .50);
    final (at, depth) = point(lon, lat);
    return depth > .19 ? at : null;
  }

  Path get silhouette {
    final flat = Rect.fromCircle(center: center, radius: radius);
    final equator = Rect.fromCenter(
      center: center,
      width: radius * 2,
      height: radius * _tiltSin * 2,
    );
    return Path()
      ..arcTo(flat, math.pi, math.pi, true)
      ..arcTo(equator, 0, math.pi, false)
      ..close();
  }
}

class _GlobePainter extends CustomPainter {
  _GlobePainter(this.globe, this.progress, this.selected, this.unit);

  final _Projection globe;
  final CampaignProgress progress;
  final Mission? selected;
  final double unit;
  static final _terrain = _GlobeTerrain();

  @override
  void paint(Canvas canvas, Size size) {
    final r = globe.radius;
    final center = globe.center;
    final silhouette = globe.silhouette;
    final horizon = Path()
      ..addArc(Rect.fromCircle(center: center, radius: r), math.pi, math.pi);
    final rimBounds = Rect.fromLTRB(
      center.dx - r,
      center.dy - r,
      center.dx + r,
      center.dy,
    );
    canvas.drawPath(
      horizon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x49433626), Color(0x49433626), Color(0x00433626)],
          stops: [0, .73, 1],
        ).createShader(rimBounds)
        ..strokeWidth = 8 * unit
        ..style = PaintingStyle.stroke
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * unit),
    );
    canvas.save();
    canvas.clipPath(silhouette);
    canvas.drawPath(silhouette, Paint()..color = const Color(0xff10100e));
    _terrain.paint(canvas, globe);
    _terrain.paintCoasts(canvas, globe, unit);
    final grid = Paint()
      ..color = const Color(0x466e6452)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .72 * unit;
    for (var latitude = 15.0; latitude < 90; latitude += 15) {
      canvas.drawPath(
        _surfacePath(121, (t) => (t * 360 - 180, latitude)),
        grid,
      );
    }
    for (var longitude = -180.0; longitude < 180; longitude += 15) {
      canvas.drawPath(_surfacePath(31, (t) => (longitude, t * 90)), grid);
    }
    final hazeBounds = Rect.fromCircle(center: center, radius: r);
    canvas.drawPath(
      silhouette,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x00000000), Color(0x00000000), Color(0x70000000)],
          stops: [0, .78, 1],
        ).createShader(hazeBounds),
    );
    final equatorialFade = Rect.fromLTRB(
      center.dx - r,
      center.dy - r * .07,
      center.dx + r,
      center.dy + r * .221,
    );
    canvas.drawRect(
      equatorialFade,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00050504), Color(0xff050504)],
          stops: [.03, .89],
        ).createShader(equatorialFade),
    );
    for (final mission in campaignMissions) {
      final active = selected == mission;
      final cleared = progress.completed.contains(mission.id);
      final color = active
          ? campaignRouteInk
          : cleared
          ? _cleared
          : _ahead;
      final path = _surfacePath(25, (t) => globe.railAt(mission, t));
      final width =
          (active
              ? 2.7
              : cleared
              ? 1.9
              : 1.35) *
          unit;
      final pen = Paint()
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawPath(
        path,
        pen
          ..color = const Color(0xff100d08)
          ..strokeWidth = width + 2.5 * unit,
      );
      if (active) {
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x74e8ad65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * 2
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * unit),
        );
      }
      canvas.drawPath(
        path,
        pen
          ..color = color
          ..strokeWidth = width,
      );
    }
    canvas.restore();

    canvas.drawPath(
      horizon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff71604b), Color(0xff71604b), Color(0x0071604b)],
          stops: [0, .73, 1],
        ).createShader(rimBounds)
        ..strokeWidth = 1.1 * unit
        ..style = PaintingStyle.stroke,
    );
    _drawStations(canvas, size);
  }

  Path _surfacePath(int samples, (double, double) Function(double) at) {
    final path = Path();
    var showing = false;
    for (var i = 0; i < samples; i++) {
      final (longitude, latitude) = at(i / (samples - 1));
      final (point, depth) = globe.point(longitude, latitude);
      if (depth <= .006) {
        showing = false;
        continue;
      }
      if (showing) {
        path.lineTo(point.dx, point.dy);
      } else {
        path.moveTo(point.dx, point.dy);
        showing = true;
      }
    }
    return path;
  }

  void _drawStations(Canvas canvas, Size size) {
    final labels = <(int, String, Offset, Color, bool)>[];
    final visited = {
      departureStation,
      for (final id in progress.completed) CampaignProgress.operations[id]!.to,
    };
    for (final (index, (name, longitude, latitude)) in _stations.indexed) {
      final (point, depth) = globe.point(longitude, latitude);
      if (depth < .10) continue;
      final home = name == progress.station;
      final finalStop = name == destinationStation;
      final highlighted = home || selected?.to == name;
      final bright = highlighted || finalStop;
      final color = highlighted
          ? campaignRouteInk
          : visited.contains(name) || finalStop
          ? _cleared
          : _ahead;
      final radius = (home || finalStop ? 5.5 : 3.3) * unit;
      if (home) {
        canvas.drawCircle(
          point,
          radius + 4 * unit,
          Paint()..color = const Color(0x70cc994f),
        );
      }
      canvas.drawCircle(point, radius + 1.2 * unit, Paint()..color = color);
      canvas.drawCircle(
        point,
        radius - .25 * unit,
        Paint()..color = const Color(0xff100e0b),
      );
      if (home || finalStop) {
        canvas.drawCircle(point, 2 * unit, Paint()..color = color);
      }
      if (depth >= .23 || bright) {
        labels.add((index, name, point, color, bright));
      }
    }
    labels.sort((a, b) {
      final order = (b.$5 ? 1 : 0).compareTo(a.$5 ? 1 : 0);
      return order == 0 ? a.$1.compareTo(b.$1) : order;
    });
    final used = <Rect>[];
    final inset = Rect.fromLTRB(7, 32, size.width - 7, size.height - 43);
    for (final (index, name, point, color, bright) in labels) {
      final fontSize = (bright ? 13.0 : 11.5) * unit;
      final text = TextPainter(
        text: TextSpan(
          text: name,
          style: TextStyle(
            color: bright ? color : const Color(0xffa99b89),
            fontFamily: consoleUiFont,
            fontSize: fontSize,
            fontWeight: bright ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final below = index.isEven;
      final positions = [
        for (final down in [below, !below])
          Offset(
            point.dx - text.width / 2,
            point.dy + (down ? 8 * unit : -text.height - 8 * unit),
          ),
        point + Offset(9 * unit, -text.height / 2),
        point - Offset(text.width + 9 * unit, text.height / 2),
      ];
      for (final at in positions) {
        final bounds = (at & text.size).inflate(2.8 * unit);
        if (!inset.contains(bounds.topLeft) ||
            !inset.contains(bounds.bottomRight) ||
            used.any(bounds.overlaps)) {
          continue;
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(bounds, const Radius.circular(2)),
          Paint()..color = const Color(0xe3090807),
        );
        text.paint(canvas, at);
        used.add(bounds);
        break;
      }
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_GlobePainter old) =>
      old.globe.angle != globe.angle ||
      old.globe.radius != globe.radius ||
      old.globe.center != globe.center ||
      old.progress != progress ||
      old.selected != selected ||
      old.unit != unit;
}

// A latitude/longitude mesh adds coastlines and relief to the dark surface.
// Store the world positions and relief once. Only projection and lighting
// change while the globe is turning.
class _GlobeTerrain {
  _GlobeTerrain() {
    for (var row = 0; row < _rows; row++) {
      final phi = row * _pitch * _radian;
      final lat = row * _pitch;
      final y = math.sin(phi);
      final horizontal = math.cos(phi);
      for (var col = 0; col < _columns; col++) {
        final lon = col * _pitch - 180;
        final theta = lon * _radian;
        _surface.add((
          horizontal * math.sin(theta),
          y,
          horizontal * math.cos(theta),
          _pigment(lon, lat),
        ));
      }
    }
  }

  static const _pitch = 2.0;
  static const _columns = 181;
  static const _rows = 46;
  final _surface = <(double, double, double, int)>[];

  static const _landmasses = <List<(double, double)>>[
    [
      (-161, 39),
      (-156, 49),
      (-149, 52),
      (-152, 59),
      (-137, 63),
      (-126, 60),
      (-121, 69),
      (-107, 72),
      (-99, 65),
      (-90, 68),
      (-78, 62),
      (-82, 57),
      (-66, 58),
      (-61, 53),
      (-68, 49),
      (-62, 46),
      (-50, 48),
      (-52, 39),
      (-62, 34),
      (-58, 29),
      (-73, 25),
      (-83, 29),
      (-96, 24),
      (-100, 17),
      (-109, 18),
      (-113, 13),
      (-124, 10),
      (-132, 13),
      (-129, 19),
      (-137, 22),
      (-139, 33),
      (-148, 32),
      (-150, 38),
    ],
    [
      (-41, 42),
      (-33, 49),
      (-39, 55),
      (-28, 61),
      (-20, 59),
      (-13, 67),
      (1, 66),
      (12, 72),
      (26, 69),
      (36, 74),
      (53, 70),
      (65, 72),
      (72, 66),
      (89, 65),
      (95, 59),
      (107, 58),
      (112, 50),
      (101, 48),
      (97, 42),
      (104, 37),
      (96, 30),
      (86, 34),
      (79, 29),
      (72, 19),
      (59, 16),
      (53, 24),
      (43, 23),
      (35, 17),
      (20, 16),
      (17, 25),
      (8, 27),
      (3, 21),
      (-7, 22),
      (-14, 27),
      (-23, 24),
      (-34, 30),
      (-32, 38),
    ],
    [
      (118, 26),
      (122, 33),
      (132, 32),
      (136, 40),
      (147, 42),
      (156, 36),
      (169, 40),
      (173, 33),
      (161, 29),
      (158, 20),
      (146, 17),
      (140, 21),
      (129, 18),
      (122, 21),
    ],
    [
      (115, 61),
      (131, 70),
      (155, 74),
      (174, 67),
      (189, 59),
      (203, 45),
      (218, 47),
      (235, 55),
      (240, 34),
      (226, 25),
      (207, 15),
      (188, 13),
      (169, 19),
      (153, 26),
      (140, 42),
      (120, 47),
    ],
    [(-177, 65), (-167, 63), (-164, 71), (-155, 76), (-170, 81), (-177, 77)],
    [(-55, 68), (-47, 69), (-45, 75), (-51, 80), (-59, 75)],
    [(119, 59), (126, 58), (131, 65), (145, 67), (140, 74), (125, 71)],
  ];

  final _coasts = [for (final land in _landmasses) _roundCoast(land)];

  static List<Offset> _roundCoast(List<(double, double)> points) {
    var coast = [for (final (lon, lat) in points) Offset(lon, lat)];
    for (var pass = 0; pass < 2; pass++) {
      coast = [
        for (var i = 0; i < coast.length; i++) ...[
          Offset.lerp(coast[i], coast[(i + 1) % coast.length], .2)!,
          Offset.lerp(coast[i], coast[(i + 1) % coast.length], .8)!,
        ],
      ];
    }
    return coast;
  }

  late final _coastAreas = [
    for (final coast in _coasts) Path()..addPolygon(coast, true),
  ];

  int _pigment(double lon, double lat) {
    final theta = lon * _radian;
    final phi = lat * _radian;
    final location = Offset(lon, lat);
    if (!_coastAreas.any(
      (region) =>
          region.contains(location) ||
          region.contains(location + const Offset(360, 0)),
    )) {
      return (10 + 2 * math.sin(theta * 5 + phi * 4)).round();
    }
    final ridge =
        math.sin(theta * 8 - phi * 13) + .48 * math.cos(theta * 15 + phi * 16);
    final grain =
        math.sin(theta * 48 + phi * 38) * math.cos(theta * 29 - phi * 44);
    return (38 + 13 * ridge * ridge / 2 + 4 * grain).round();
  }

  void paintCoasts(Canvas canvas, _Projection globe, double unit) {
    final coastPath = Path();
    for (final coast in _coasts) {
      var visible = false;
      for (var i = 0; i <= coast.length; i++) {
        final sample = coast[i % coast.length];
        final (position, depth) = globe.point(sample.dx, sample.dy);
        if (depth < .012) {
          visible = false;
        } else if (!visible) {
          visible = true;
          coastPath.moveTo(position.dx, position.dy);
        } else {
          coastPath.lineTo(position.dx, position.dy);
        }
      }
    }
    canvas.drawPath(
      coastPath,
      Paint()
        ..color = const Color(0xff6c5b46)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9 * unit
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void paint(Canvas canvas, _Projection globe) {
    final positions = Float32List(_surface.length * 2);
    final colors = Int32List(_surface.length);
    final depth = Float32List(_surface.length);
    for (final (index, (x, y, z, pigment)) in _surface.indexed) {
      final (right, up, toward) = globe.orient(x, y, z);
      positions[index * 2] = globe.center.dx + right * globe.radius;
      positions[index * 2 + 1] = globe.center.dy - up * globe.radius;
      depth[index] = toward;
      final daylight = (.68 + up * .37 - right * .10 + toward * .15).clamp(
        .40,
        1.18,
      );
      final gray = (pigment * daylight).round();
      colors[index] = Color.fromARGB(
        255,
        gray + 3,
        gray + 1,
        math.max(0, gray - 3),
      ).toARGB32();
    }

    final faces = <int>[];
    void triangle(int a, int b, int c) {
      if (depth[a] > -.025 && depth[b] > -.025 && depth[c] > -.025) {
        faces.add(a);
        faces.add(b);
        faces.add(c);
      }
    }

    for (var row = 0; row < _rows - 1; row++) {
      for (var col = 0; col < _columns - 1; col++) {
        final first = row * _columns + col;
        final below = first + _columns;
        triangle(first, first + 1, below);
        triangle(first + 1, below + 1, below);
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      colors: colors,
      indices: Uint16List.fromList(faces),
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }
}
