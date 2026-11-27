import 'package:flutter/material.dart';

/// Semantic colors from `docs/areas/stitch-design.md` beyond standard M3 roles.
@immutable
class AhorraColors extends ThemeExtension<AhorraColors> {
  const AhorraColors({
    required this.surfaceCard,
    required this.surfaceHigh,
    required this.outlineDivider,
    required this.outlineControl,
    required this.tagBcv,
    required this.tagUsdt,
    required this.positive,
    required this.negative,
    required this.warning,
    required this.priceTag,
    required this.onPriceTag,
  });

  final Color surfaceCard;
  final Color surfaceHigh;
  final Color outlineDivider;
  final Color outlineControl;
  final Color tagBcv;
  final Color tagUsdt;
  final Color positive;
  final Color negative;
  final Color warning;

  /// Price-tag yellow. Background only, never a text color.
  final Color priceTag;

  /// Text on [priceTag]; stays dark in both modes so the tag keeps 10.6:1.
  final Color onPriceTag;

  static const light = AhorraColors(
    surfaceCard: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFF3EEE3),
    outlineDivider: Color(0xFFE6DFD0),
    outlineControl: Color(0xFF857F70),
    tagBcv: Color(0xFF1F5FBF),
    tagUsdt: Color(0xFF0E6E73),
    positive: Color(0xFF276B2C),
    negative: Color(0xFFB3261E),
    warning: Color(0xFF8A5300),
    priceTag: Color(0xFFF5C518),
    onPriceTag: Color(0xFF1C1B17),
  );

  static const dark = AhorraColors(
    surfaceCard: Color(0xFF1B1E17),
    surfaceHigh: Color(0xFF252920),
    outlineDivider: Color(0xFF333828),
    outlineControl: Color(0xFF7E7A6C),
    tagBcv: Color(0xFF7FB0FF),
    tagUsdt: Color(0xFF4FD1C5),
    positive: Color(0xFF7BC47F),
    negative: Color(0xFFF28B82),
    warning: Color(0xFFF2C94C),
    priceTag: Color(0xFFF5C518),
    onPriceTag: Color(0xFF1C1B17),
  );

  @override
  AhorraColors copyWith({
    Color? surfaceCard,
    Color? surfaceHigh,
    Color? outlineDivider,
    Color? outlineControl,
    Color? tagBcv,
    Color? tagUsdt,
    Color? positive,
    Color? negative,
    Color? warning,
    Color? priceTag,
    Color? onPriceTag,
  }) {
    return AhorraColors(
      surfaceCard: surfaceCard ?? this.surfaceCard,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      outlineDivider: outlineDivider ?? this.outlineDivider,
      outlineControl: outlineControl ?? this.outlineControl,
      tagBcv: tagBcv ?? this.tagBcv,
      tagUsdt: tagUsdt ?? this.tagUsdt,
      positive: positive ?? this.positive,
      negative: negative ?? this.negative,
      warning: warning ?? this.warning,
      priceTag: priceTag ?? this.priceTag,
      onPriceTag: onPriceTag ?? this.onPriceTag,
    );
  }

  @override
  AhorraColors lerp(ThemeExtension<AhorraColors>? other, double t) {
    if (other is! AhorraColors) return this;
    return AhorraColors(
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      outlineDivider: Color.lerp(outlineDivider, other.outlineDivider, t)!,
      outlineControl: Color.lerp(outlineControl, other.outlineControl, t)!,
      tagBcv: Color.lerp(tagBcv, other.tagBcv, t)!,
      tagUsdt: Color.lerp(tagUsdt, other.tagUsdt, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      priceTag: Color.lerp(priceTag, other.priceTag, t)!,
      onPriceTag: Color.lerp(onPriceTag, other.onPriceTag, t)!,
    );
  }
}

extension AhorraThemeLookup on BuildContext {
  AhorraColors get ahorraColors =>
      Theme.of(this).extension<AhorraColors>() ?? AhorraColors.light;
}

/// Builds the Rinde "Mercado" Material 3 themes from `stitch-design.md`.
///
/// Light is the default mode; dark follows the reference palette.
abstract final class AhorraTheme {
  static const double cardRadius = 12;
  static const double pillRadius = 999;

  /// Monospaced family for every money amount and rate, like a receipt.
  static const String moneyFontFamily = 'DMMono';

  static ThemeData light() => _buildTheme(
        brightness: Brightness.light,
        primary: const Color(0xFF1F7A4D),
        onPrimary: const Color(0xFFFFFFFF),
        background: const Color(0xFFFBF8F1),
        onSurface: const Color(0xFF1C1B17),
        onSurfaceMuted: const Color(0xFF5E5A50),
        colors: AhorraColors.light,
      );

  static ThemeData dark() => _buildTheme(
        brightness: Brightness.dark,
        primary: const Color(0xFF5CC98E),
        onPrimary: const Color(0xFF12140F),
        background: const Color(0xFF12140F),
        onSurface: const Color(0xFFF1EEE4),
        onSurfaceMuted: const Color(0xFFADA898),
        colors: AhorraColors.dark,
      );

  /// Returns [style] set in DM Mono with tabular figures, for amounts and rates.
  static TextStyle? money(TextStyle? style) => style?.copyWith(
        fontFamily: moneyFontFamily,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color primary,
    required Color onPrimary,
    required Color background,
    required Color onSurface,
    required Color onSurfaceMuted,
    required AhorraColors colors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: primary,
      onSecondary: onPrimary,
      secondaryContainer: colors.surfaceHigh,
      onSecondaryContainer: primary,
      error: colors.negative,
      onError: onPrimary,
      surface: background,
      onSurface: onSurface,
      surfaceContainerLowest: background,
      surfaceContainerLow: colors.surfaceCard,
      surfaceContainer: colors.surfaceCard,
      surfaceContainerHigh: colors.surfaceHigh,
      surfaceContainerHighest: colors.surfaceHigh,
      onSurfaceVariant: onSurfaceMuted,
      outline: colors.outlineControl,
      outlineVariant: colors.outlineDivider,
    );

    final textTheme = TextTheme(
      displayLarge: TextStyle(
        fontFamily: moneyFontFamily,
        fontSize: 32,
        height: 40 / 32,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: onSurface,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 24,
        height: 32 / 24,
        fontWeight: FontWeight.w700,
        color: onSurface,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 20,
        height: 28 / 20,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Inter',
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w400,
        color: onSurface,
      ),
      labelLarge: TextStyle(
        fontFamily: 'Inter',
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
      labelMedium: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: onSurfaceMuted,
      ),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(cardRadius),
      borderSide: BorderSide(color: colors.outlineControl),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      fontFamily: 'Inter',
      textTheme: textTheme,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colors.outlineDivider,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceCard,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: colors.negative),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          borderSide: BorderSide(color: colors.negative, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cardRadius),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceCard,
        elevation: 0,
        indicatorColor: colors.surfaceHigh,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return textTheme.labelMedium?.copyWith(
            color: isSelected ? primary : onSurfaceMuted,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
      ),
    );
  }
}
