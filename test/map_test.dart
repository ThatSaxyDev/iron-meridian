import 'package:iron_meridian/console_map.dart';
import 'package:iron_meridian/operation.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('overview fits the full field and zoom preserves the cursor anchor', () {
    final map = ConsoleMap(() {})..onGameResize(Vector2(1440, 700));
    expect(map.visibleField, field);

    const cursor = Offset(465, 265);
    final anchor = map.toWorld(cursor);
    map.zoomAt(1.7, cursor);
    expect((map.toWorld(cursor) - anchor).distance, lessThan(.01));
    expect(map.visibleField.width, lessThan(field.width));

    final oldCenter = map.cameraCenter;
    map.pan(const Offset(-25, 17));
    expect(map.cameraCenter.dx, greaterThan(oldCenter.dx));
    map.pan(const Offset(-20000, 20000));
    expect(map.visibleField.right, closeTo(field.right, .01));
    expect(map.visibleField.top, closeTo(field.top, .01));

    map.overview();
    expect(map.zoom, 1);
    expect(map.visibleField, field);
  });

  test('the placement cue advances after covering each approach', () {
    final map = ConsoleMap(() {});
    expect(map.suggestedPad, 0);
    map.run.place(2, Gun.repeater);
    expect(map.suggestedPad, 1);
    map.run.place(3, Gun.repeater);
    expect(map.suggestedPad, isNull);
  });
}
