import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/app/startup.dart';

void main() {
  testWidgets('starts on black with Flame, then godKiishi, then the menu', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Startup(home: Text('Ready to play'))),
    );
    final flame = find.byKey(const ValueKey('startup-flame'));
    final creator = find.byKey(const ValueKey('startup-godkiishi'));
    for (var attempt = 0; attempt < 10 && flame.evaluate().isEmpty; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    expect(flame, findsOneWidget);
    expect(creator, findsNothing);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xff000000),
    );

    await tester.pump(const Duration(milliseconds: 2400));
    expect(flame, findsNothing);
    expect(creator, findsOneWidget);
    expect(find.text('Ready to play'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1800));
    expect(creator, findsNothing);
    expect(find.text('Ready to play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
