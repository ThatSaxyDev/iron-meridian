import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iron_freight/campaign/campaign_finale.dart';
import 'package:iron_freight/ui/rail_ui.dart';

void main() {
  setUpAll(() async {
    final title = FontLoader('Oxanium')
      ..addFont(rootBundle.load('assets/fonts/Oxanium-Bold.ttf'));
    final body = FontLoader('Chakra Petch')
      ..addFont(rootBundle.load('assets/fonts/ChakraPetch-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/ChakraPetch-SemiBold.ttf'));
    await Future.wait([title.load(), body.load()]);
  });

  const cases = [
    (Size(320, 568), 1.0, FakeViewPadding()),
    (Size(568, 320), 1.0, FakeViewPadding()),
    (Size(844, 390), 1.0, FakeViewPadding(left: 47, right: 47, bottom: 21)),
    (Size(320, 568), 2.0, FakeViewPadding()),
    (Size(844, 390), 2.0, FakeViewPadding(left: 47, right: 47, bottom: 21)),
    (Size(768, 1024), 1.0, FakeViewPadding()),
    (Size(1024, 768), 1.0, FakeViewPadding()),
    (Size(1280, 720), 1.0, FakeViewPadding()),
    (Size(2560, 1080), 1.0, FakeViewPadding()),
    (Size(3840, 2160), 1.0, FakeViewPadding()),
  ];

  for (final (size, textScale, padding) in cases) {
    testWidgets('finale fits $size at ${textScale}x text', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = padding;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      var routesOpened = 0;
      var menuOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: consoleUiFont),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: textScale > 1,
              ),
              child: Scaffold(
                body: CampaignFinale(
                  legs: 9,
                  hull: 47,
                  terminal: 67,
                  elapsed: '07:13',
                  intercepted: 124,
                  disabled: 4,
                  onViewRoute: () => routesOpened++,
                  onMainMenu: () => menuOpened++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.text('Aster is back online.');
      final route = find.widgetWithText(TextButton, 'View completed route');
      final menu = find.widgetWithText(TextButton, 'Main menu');
      final heading = tester.getRect(title);
      expect(heading.top, greaterThanOrEqualTo(padding.top));
      expect(heading.bottom, lessThanOrEqualTo(size.height - padding.bottom));
      expect(find.text('9 legs cleared'), findsOneWidget);
      expect(
        tester
            .widget<RichText>(
              find.descendant(of: title, matching: find.byType(RichText)),
            )
            .textScaler
            .scale(16),
        16 * textScale,
      );
      for (final action in [route, menu]) {
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final bounds = tester.getRect(action);
        expect(bounds.left, greaterThanOrEqualTo(padding.left));
        expect(bounds.right, lessThanOrEqualTo(size.width - padding.right));
        expect(bounds.bottom, lessThanOrEqualTo(size.height - padding.bottom));
        expect(bounds.height, greaterThanOrEqualTo(44));
        await tester.tap(action);
      }
      expect(routesOpened, 1);
      expect(menuOpened, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
