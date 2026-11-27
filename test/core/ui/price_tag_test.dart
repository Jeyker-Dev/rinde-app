import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:ahorra_app/core/ui/price_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, ThemeData theme) {
  return MaterialApp(theme: theme, home: Scaffold(body: Center(child: child)));
}

void main() {
  for (final entry in {'light': AhorraTheme.light(), 'dark': AhorraTheme.dark()}.entries) {
    testWidgets('PriceTag shows the amount in DM Mono on yellow with dark text (${entry.key})', (tester) async {
      await tester.pumpWidget(_wrap(const PriceTag(text: r'$ 1,40'), entry.value));

      final text = tester.widget<Text>(find.text(r'$ 1,40'));
      expect(text.style!.fontFamily, AhorraTheme.moneyFontFamily);
      expect(text.style!.color, const Color(0xFF1C1B17));

      final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(PriceTag), matching: find.byType(DecoratedBox)),
      );
      expect((box.decoration as BoxDecoration).color, const Color(0xFFF5C518));
    });
  }

  testWidgets('PriceTag announces itself as a price', (tester) async {
    await tester.pumpWidget(_wrap(const PriceTag(text: r'$ 1,40'), AhorraTheme.light()));

    expect(find.bySemanticsLabel(r'Price $ 1,40'), findsOneWidget);
  });
}
