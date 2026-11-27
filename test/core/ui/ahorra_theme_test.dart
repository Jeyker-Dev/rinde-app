import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mercado light theme', () {
    final theme = AhorraTheme.light();
    final colors = theme.extension<AhorraColors>()!;

    test('uses the stitch-design.md light palette', () {
      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.primary, const Color(0xFF1F7A4D));
      expect(theme.colorScheme.onPrimary, const Color(0xFFFFFFFF));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFFBF8F1));
      expect(theme.colorScheme.onSurface, const Color(0xFF1C1B17));
      expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF5E5A50));
      expect(colors.surfaceCard, const Color(0xFFFFFFFF));
      expect(colors.surfaceHigh, const Color(0xFFF3EEE3));
      expect(colors.outlineDivider, const Color(0xFFE6DFD0));
      expect(colors.outlineControl, const Color(0xFF857F70));
      expect(colors.priceTag, const Color(0xFFF5C518));
      expect(colors.onPriceTag, const Color(0xFF1C1B17));
      expect(colors.tagBcv, const Color(0xFF1F5FBF));
      expect(colors.tagUsdt, const Color(0xFF0E6E73));
      expect(colors.positive, const Color(0xFF276B2C));
      expect(colors.negative, const Color(0xFFB3261E));
      expect(colors.warning, const Color(0xFF8A5300));
    });

    test('shows the main amount in DM Mono 32/500', () {
      final display = theme.textTheme.displayLarge!;
      expect(display.fontFamily, AhorraTheme.moneyFontFamily);
      expect(display.fontSize, 32);
      expect(display.fontWeight, FontWeight.w500);
    });
  });

  group('Mercado dark theme', () {
    final theme = AhorraTheme.dark();
    final colors = theme.extension<AhorraColors>()!;

    test('uses the stitch-design.md dark reference palette', () {
      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, const Color(0xFF5CC98E));
      expect(theme.colorScheme.onPrimary, const Color(0xFF12140F));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF12140F));
      expect(theme.colorScheme.onSurface, const Color(0xFFF1EEE4));
      expect(colors.surfaceCard, const Color(0xFF1B1E17));
      expect(colors.surfaceHigh, const Color(0xFF252920));
      expect(colors.tagBcv, const Color(0xFF7FB0FF));
      expect(colors.tagUsdt, const Color(0xFF4FD1C5));
    });

    test('keeps dark text on the yellow price tag', () {
      expect(colors.priceTag, const Color(0xFFF5C518));
      expect(colors.onPriceTag, const Color(0xFF1C1B17));
    });
  });

  test('money style switches any text style to DM Mono with tabular figures', () {
    final style = AhorraTheme.money(const TextStyle(fontSize: 20, fontFamily: 'Inter'))!;
    expect(style.fontFamily, AhorraTheme.moneyFontFamily);
    expect(style.fontSize, 20);
    expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
  });
}
