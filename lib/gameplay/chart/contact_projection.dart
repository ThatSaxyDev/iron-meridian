import 'dart:math' as math;
import 'dart:ui';

import 'console_map.dart' show amber, arcInk, red, white;
import '../simulation/operation.dart';

class MachineProjection {
  MachineProjection._(this._parts, [this._width = 77]);

  factory MachineProjection.locomotive() {
    final model = _Shape();
    model.shell(0, 0, 7, 107, 24, 8, 4, drive: true);
    model.shell(3, 0, 19, 81, 23, 17, 6);
    model.shell(-32, 0, 19, 28, 25, 22, 4);
    model.shell(43, 0, 13, 28, 24, 16, 9);
    model.shell(49, 0, 9, 17, 25, 6, 4);
    model.shell(-33, 0, 31, 28, 24, 3, 3);
    model.shell(35, 0, 25, 21, 20, 12, 7);
    model.shell(46, 0, 24, 8, 18, 5, 3, electronics: true);
    model.shell(-18, 0, 31, 29, 18, 7, 3);
    for (final side in [-1, 1]) {
      model.shell(8, side * 13, 15, 55, 3, 9, 1);
      model.shell(32, side * 9, 32, 11, 1.5, 4, .3, electronics: true);
      for (final x in [-36.0, -25.0, 22.0, 33.0]) {
        model.shell(x, side * 8, 3, 9, 5, 7, 3, drive: true);
      }
      for (var i = 0; i < 8; i++) {
        model.shell(-22 + i * 5.0, side * 12.2, 18, 1.3, 1.8, 5, .4);
      }
    }
    for (final x in [-34.0, -27.0, -20.0]) {
      model.shell(x, 0, 31, 3.6, 16, 2.0, .7);
    }
    model.shell(-48, 0, 29, 2, 2, 9, .4);
    return MachineProjection._(model.faces, 140);
  }

  factory MachineProjection.gun(Gun gun, {int mark = 1}) {
    final frame = _Shape();
    frame.shell(0, 0, 0, 35, 30, 7, 5, drive: true);
    frame.shell(0, 0, 8, 23, 20, 5, 5);
    switch (gun) {
      case Gun.repeater:
      case Gun.lance:
        final lance = gun == Gun.lance;
        frame.shell(-3, 0, 15, 27, lance ? 16 : 21, 8, 4);
        for (final y in lance ? [-5.5, 5.5] : [0.0]) {
          frame.shell(13, y, 19, 19, 5, 4, 1);
          frame.shell(26, y, 19, lance ? 25 : 13, 3.3, 3.4, .7);
          frame.shell(lance ? 37 : 31, y, 19, 4, 5, 5, 1);
        }
        frame.shell(-16, 0, 16, 7, 11, 6, 2);
      case Gun.mortar:
        frame.shell(-2, 0, 15, 17, 22, 13, 4);
        frame.shell(3, 0, 22, 13, 12, 12, 4);
        frame.shell(7, 0, 29, 10, 10, 7, 3);
        frame.shell(9, 0, 34, 14, 13, 5, 4);
        frame.shell(10, 0, 37, 8, 8, 2, 2);
        for (final y in [-11.0, 11.0]) {
          frame.shell(-6, y, 14, 19, 4, 5, 1);
        }
      case Gun.arc:
        frame.shell(-5, 0, 14, 22, 19, 10, 6);
        frame.shell(-9, 0, 23, 13, 9, 8, 3);
        for (final side in [-1, 1]) {
          frame.shell(6, side * 9, 18, 20, 6, 7, 2);
          frame.shell(15, side * 11, 20, 14, 4, 5, 1);
          frame.shell(23, side * 9, 23, 8, 4, 6, 1);
        }
        frame.shell(21, 0, 23, 4, 6, 4, 1);
      case Gun.flechette:
        frame.shell(-5, 0, 15, 22, 29, 8, 5);
        for (final y in [-11.0, 0.0, 11.0]) {
          frame.shell(11, y, 18, 23, 5, 4, 1);
          frame.shell(24, y, 18, 4, 6, 5, .8);
        }
      case Gun.tether:
        frame.shell(-4, 0, 13, 25, 22, 7, 5);
        for (final y in [-8.0, 8.0]) {
          frame.shell(-7, y, 20, 13, 7, 13, 2, electronics: true);
        }
        frame.shell(13, 0, 21, 26, 5, 5, 1);
        frame.shell(27, 0, 20, 6, 8, 6, 2);
      case Gun.phalanx:
        frame.shell(-9, 0, 14, 21, 25, 7, 8);
        frame.shell(-11, 9, 19, 13, 8, 12, 2, electronics: true);
        frame.drum(-6, 4, 0, 22, 8.5, sides: 12);
        frame.drum(5, 9, 0, 22, 7.7, sides: 12);
        frame.drum(24, 28, 0, 22, 7.8, sides: 12);
        for (var i = 0; i < 6; i++) {
          final angle = i * math.pi / 3;
          frame.drum(
            8,
            32,
            4.6 * math.cos(angle),
            22 + 4.6 * math.sin(angle),
            1.25,
          );
        }
      case Gun.rocket:
        frame.shell(-5, 0, 14, 26, 24, 10, 5);
        for (final y in [-9.0, 9.0]) {
          frame.shell(8, y, 24, 35, 13, 12, 3);
          frame.shell(26, y, 25, 5, 15, 14, 2);
          frame.shell(-4, y, 31, 3, 12, 2, 1, electronics: true);
        }
    }
    if (mark > 1) {
      for (final side in [-1, 1]) {
        frame.shell(-11, side * 13, 13, 12, 6, 5, 2);
      }
    }
    if (mark == 4) {
      frame.shell(-10, 0, 6, 24, 28, 4, 7, electronics: true);
    }
    if (mark >= 3) {
      switch (gun) {
        case Gun.repeater:
          frame.shell(-8, 11, 18, 18, 8, 8, 2);
        case Gun.lance:
          frame.shell(-12, 0, 24, 13, 15, 8, 3, electronics: true);
        case Gun.mortar:
          frame.shell(-9, 0, 24, 13, 23, 7, 3);
          frame.shell(9, 0, 33, 16, 15, 5, 4);
        case Gun.arc:
          for (final side in [-1, 1]) {
            frame.shell(-6, side * 11, 23, 14, 7, 8, 2, electronics: true);
          }
        case Gun.flechette:
          frame.shell(-7, 0, 24, 14, 25, 5, 3);
        case Gun.tether:
          frame.shell(-12, 0, 25, 8, 10, 7, 3, electronics: true);
        case Gun.phalanx:
          frame.shell(-10, 0, 26, 12, 14, 7, 3, electronics: true);
        case Gun.rocket:
          frame.shell(-7, 0, 26, 10, 7, 14, 3, electronics: true);
      }
    }
    return MachineProjection._(frame.faces);
  }

  factory MachineProjection.supportContact(Contact contact) {
    final body = _Shape();
    for (final y in [-9.0, 9.0]) {
      body.shell(-1, y, 4, 29, 6, 8, 2, drive: true);
    }
    body.shell(-3, 0, 11, 27, 16, 8, 3);
    switch (contact) {
      case Contact.ward:
        body.shell(-4, 0, 20, 15, 13, 10, 4, electronics: true);
        for (final y in [-11.0, 11.0]) {
          body.shell(3, y, 23, 12, 6, 14, 2, electronics: true);
          body.shell(10, y * .9, 28, 7, 7, 5, 2);
        }
      case Contact.tender:
        body.shell(-9, 0, 18, 14, 17, 9, 3);
        for (final y in [-5.0, 5.0]) {
          body.shell(5, y, 22, 12, 5, 7, 1, electronics: true);
        }
        body.shell(11, 0, 26, 8, 5, 11, 1);
        body.shell(15, 0, 32, 10, 6, 4, 1);
      case Contact.ram:
        body.shell(-7, 0, 21, 14, 18, 10, 3);
        for (final y in [-10.0, 10.0]) {
          body.shell(10, y, 13, 23, 6, 10, 2);
          body.shell(21, y, 12, 7, 8, 7, 2);
        }
        body.shell(9, 0, 15, 16, 9, 6, 2);
      default:
        throw ArgumentError.value(contact, 'contact');
    }
    return MachineProjection._(body.faces, 60);
  }

  final List<_Face> _parts;
  final double _width;

  void render(
    Canvas canvas,
    Size size, {
    required double yaw,
    required bool driveOut,
    required bool hit,
    required bool jamOut,
    Color tint = white,
  }) {
    final cosine = math.cos(yaw);
    final sine = math.sin(yaw);
    final scale = math.min(size.width / _width, size.height / 57);
    final center = Offset(size.width / 2, size.height * .58);
    final visible = <(Path, double, _Face)>[];
    for (final face in _parts) {
      var depth = 0.0;
      final points = <Offset>[];
      for (final vertex in face.vertices) {
        final x = vertex.$1 * cosine - vertex.$2 * sine;
        final y = vertex.$1 * sine + vertex.$2 * cosine;
        points.add(center + Offset(x, y * .53 - vertex.$3 * .89) * scale);
        depth += y * .89 + vertex.$3 * .46;
      }
      final winding =
          (points[1].dx - points[0].dx) * (points[2].dy - points[0].dy) -
          (points[1].dy - points[0].dy) * (points[2].dx - points[0].dx);
      if (winding > .005) {
        visible.add((
          Path()..addPolygon(points, true),
          depth / points.length,
          face,
        ));
      }
    }
    visible.sort((a, b) => a.$2.compareTo(b.$2));
    final fill = Paint();
    final edges = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .74;
    for (final (path, _, face) in visible) {
      final ink = face.drive && driveOut
          ? amber
          : face.electronics && jamOut
          ? arcInk
          : hit
          ? red
          : tint;
      final fault = ink != tint;
      fill.color = ink.withValues(
        alpha: (fault ? .27 : .11) + face.tone * .055,
      );
      edges.color = ink.withValues(
        alpha: (fault ? .64 : .39) + face.tone * .06,
      );
      canvas.drawPath(path, fill);
      canvas.drawPath(path, edges);
    }
  }
}

typedef _Vertex = (double, double, double);

class _Face {
  const _Face(this.vertices, this.tone, this.drive, this.electronics);
  final List<_Vertex> vertices;
  final int tone;
  final bool drive, electronics;
}

class _Shape {
  final faces = <_Face>[];

  void drum(
    double start,
    double end,
    double y,
    double z,
    double radius, {
    int sides = 8,
  }) {
    final rear = <_Vertex>[];
    final front = <_Vertex>[];
    for (var i = 0; i < sides; i++) {
      final angle = i * math.pi * 2 / sides;
      final lateral = y + math.cos(angle) * radius;
      final vertical = z + math.sin(angle) * radius;
      rear.add((start, lateral, vertical));
      front.add((end, lateral, vertical));
    }
    for (var i = 0; i < sides; i++) {
      final next = (i + 1) % sides;
      faces.add(
        _Face(
          [rear[i], rear[next], front[next], front[i]],
          i % 4,
          false,
          false,
        ),
      );
    }
    faces.add(_Face(front.reversed.toList(), 4, false, false));
  }

  void shell(
    double x,
    double y,
    double z,
    double length,
    double width,
    double height,
    double chamfer, {
    bool drive = false,
    bool electronics = false,
  }) {
    final l = length / 2;
    final w = width / 2;
    final c = math.min(chamfer, math.min(l, w) * .87);
    final perimeter = [
      (-l + c, -w),
      (l - c, -w),
      (l, -w + c),
      (l, w - c),
      (l - c, w),
      (-l + c, w),
      (-l, w - c),
      (-l, -w + c),
    ];
    final bottom = [
      for (final (u, v) in perimeter) (x + u, y + v, z - height / 2),
    ];
    final shoulder = [
      for (final (u, v) in perimeter) (x + u, y + v, z + height * .19),
    ];
    final crest = [
      for (final (u, v) in perimeter)
        (x + u * .86, y + v * .82, z + height / 2),
    ];
    for (var i = 0; i < perimeter.length; i++) {
      final j = (i + 1) % perimeter.length;
      faces.add(
        _Face(
          [bottom[i], bottom[j], shoulder[j], shoulder[i]],
          i.isOdd ? 1 : 0,
          drive,
          electronics,
        ),
      );
      faces.add(
        _Face(
          [shoulder[i], shoulder[j], crest[j], crest[i]],
          i.isOdd ? 2 : 3,
          drive,
          electronics,
        ),
      );
    }
    faces.add(_Face(crest, 4, drive, electronics));
  }
}
