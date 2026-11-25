import 'dart:math' as math;
import 'dart:ui';

import 'console_map.dart' show amber, arcInk, red, white;
import 'operation.dart';

class MachineProjection {
  MachineProjection._(this._parts, [this._width = 77]);

  factory MachineProjection.locomotive() {
    final model = _Shape();
    model.shell(0, 0, 7, 107, 24, 8, 4, drive: true);
    model.shell(3, 0, 19, 81, 23, 17, 6);
    model.shell(-32, 0, 19, 28, 25, 22, 4);
    model.shell(43, 0, 13, 28, 24, 16, 9);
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

  factory MachineProjection.gun(Gun gun) {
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
    }
    return MachineProjection._(frame.faces);
  }

  factory MachineProjection.contact(Contact kind) {
    final frame = _Shape();
    switch (kind) {
      case Contact.scout:
        frame.shell(-3, 0, 8, 29, 17, 8, 5);
        frame.shell(2, 0, 15, 18, 13, 7, 4);
        for (final side in [-1, 1]) {
          frame.shell(-5, side * 10, 5, 27, 6, 8, 2, drive: true);
          frame.shell(12, side * 5, 13, 13, 3, 3, .7);
        }
      case Contact.interceptor:
        frame.shell(-3, 0, 13, 26, 16, 10, 5);
        frame.shell(7, 0, 17, 16, 10, 7, 4);
        frame.shell(14, 0, 22, 19, 5, 5, 1.5);
        frame.shell(24, 0, 22, 6, 7, 6, 2);
        for (final side in [-1, 1]) {
          frame.shell(-12, side * 8, 11, 12, 10, 8, 3);
          frame.shell(-9, side * 13, 8, 11, 6, 8, 2, drive: true);
          frame.shell(2, side * 17, 4, 17, 6, 7, 2, drive: true);
          frame.shell(7, side * 17, 0, 16, 8, 3, 2, drive: true);
          frame.shell(-16, side * 8, 16, 7, 7, 5, 2);
        }
      case Contact.jammer:
        frame.shell(0, 0, 7, 33, 20, 9, 5);
        for (final side in [-1, 1]) {
          frame.shell(-2, side * 11, 2, 29, 6, 7, 2, drive: true);
          frame.shell(-10, side * 5, 19, 2, 2, 13, .5, electronics: true);
          frame.shell(-10, side * 5, 25, 5, 5, 3, 1, electronics: true);
        }
        frame.shell(-1, 0, 15, 16, 13, 6, 3);
        frame.shell(1, 0, 20, 7, 13, 3, 2, electronics: true);
      case Contact.demolition:
        frame.shell(-6, 0, 8, 34, 22, 9, 4);
        frame.shell(4, 0, 16, 23, 16, 8, 3);
        frame.shell(16, 0, 20, 22, 8, 7, 2);
        frame.shell(27, 0, 20, 6, 10, 9, 2);
        for (final side in [-1, 1]) {
          frame.shell(-2, side * 12, 4, 32, 7, 8, 2, drive: true);
          frame.shell(-13, side * 7, 17, 13, 6, 7, 2);
        }
      case Contact.armor:
        frame.shell(-3, 0, 10, 39, 25, 12, 6);
        frame.shell(0, 0, 18, 28, 19, 9, 5);
        frame.shell(7, 0, 25, 19, 14, 6, 4);
        for (final side in [-1, 1]) {
          frame.shell(-1, side * 14, 5, 37, 9, 9, 3, drive: true);
          frame.shell(17, side * 5, 22, 21, 4, 4, 1);
          frame.shell(26, side * 5, 22, 6, 6, 6, 1.5);
        }
    }
    return MachineProjection._(frame.faces);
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
