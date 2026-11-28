import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/rate_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('RateChip only breaks between the BCV, USDT/Bs and age groups', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AhorraTheme.light(),
        home: Scaffold(
          body: RateChip(
            bcvText: '220,00',
            usdtText: '300,00',
            ageText: '14 h ago',
            isStale: false,
            onTap: () {},
          ),
        ),
      ),
    );

    // Non-breaking spaces (U+00A0) and a word joiner after the slash keep each
    // group on one line; only the " · " separators can wrap.
    expect(
      find.text('BCV 220,00 · USDT/⁠Bs 300,00 · 14 h ago'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Exchange rates: BCV 220,00, USDT/Bs 300,00, 14 h ago. Open rate history.',
      ),
      findsOneWidget,
    );
  });
}
