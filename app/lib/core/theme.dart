import 'package:material_ui/material_ui.dart';

/// Sizes for the child-facing UI (docs/01-technical-design.md §3.4).
abstract final class AkSizes {
  /// Minimum touch target in child screens (adult guideline is 48).
  static const double childTarget = 96;

  /// Minimum gap between child touch targets.
  static const double targetGap = 24;

  static const double radius = 28;
  static const double pagePadding = 24;

  /// Height of the "3D" lip under squishy buttons and tiles.
  static const double lip = 7;
}

/// Warm savanna palette: sunshine, acacia green, sky, terracotta. Cream instead of white.
abstract final class AkColors {
  static const seed = Color(0xFF2E9E6A); // acacia green
  static const sunshine = Color(0xFFFFC94D);
  static const sky = Color(0xFF5BB8F5);
  static const coral = Color(0xFFFF8A65); // terracotta
  static const grape = Color(0xFF9C7BE8);
  static const leaf = Color(0xFF7BCB5B);
  static const background = Color(0xFFFFF8EC); // soft cream, easier on the eyes than white
  static const card = Color(0xFFFFFDF8);
  static const ink = Color(0xFF3B2A1E); // warm dark brown instead of black
  static const inkSoft = Color(0xFF7A6656);

  /// Accent per tile so a grid feels hand-arranged, not uniform.
  static const accents = [sunshine, sky, coral, leaf, grape];

  /// Stable accent for an id, so a card keeps its colour across rounds and runs.
  static Color accentFor(String id) =>
      accents[id.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) & 0xffff) % accents.length];

  /// Darker shade for the lip/border of a coloured surface.
  static Color shade(Color c, [double amount = 0.22]) =>
      Color.lerp(c, const Color(0xFF3B2A1E), amount)!;
}

abstract final class AkTheme {
  static const fontFamily = 'Baloo2';

  /// Baloo 2 ships as one variable font; map FontWeight onto its weight axis
  /// so bold text really renders bold on every engine.
  static TextStyle? _withVariation(TextStyle? s) {
    if (s == null) return null;
    final w = (s.fontWeight ?? FontWeight.w400).value.clamp(400, 800).toDouble();
    return s.copyWith(fontVariations: [FontVariation('wght', w)]);
  }

  static TextTheme _textTheme(Color ink) {
    final base = Typography.material2021().englishLike.apply(
      fontFamily: fontFamily,
      fontSizeFactor: 1.15,
      bodyColor: ink,
      displayColor: ink,
    );
    TextStyle? bold(TextStyle? s, FontWeight w) => _withVariation(s?.copyWith(fontWeight: w, height: 1.15));
    return base.copyWith(
      displayLarge: bold(base.displayLarge, FontWeight.w800),
      displayMedium: bold(base.displayMedium, FontWeight.w800),
      displaySmall: bold(base.displaySmall, FontWeight.w800),
      headlineLarge: bold(base.headlineLarge, FontWeight.w800),
      headlineMedium: bold(base.headlineMedium, FontWeight.w700),
      headlineSmall: bold(base.headlineSmall, FontWeight.w700),
      titleLarge: bold(base.titleLarge, FontWeight.w700),
      titleMedium: bold(base.titleMedium, FontWeight.w600),
      titleSmall: bold(base.titleSmall, FontWeight.w600),
      bodyLarge: _withVariation(base.bodyLarge),
      bodyMedium: _withVariation(base.bodyMedium),
      bodySmall: _withVariation(base.bodySmall),
      labelLarge: bold(base.labelLarge, FontWeight.w700),
      labelMedium: bold(base.labelMedium, FontWeight.w600),
      labelSmall: bold(base.labelSmall, FontWeight.w600),
    );
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AkColors.seed,
      surface: AkColors.background,
      onSurface: AkColors.ink,
    );
    final text = _textTheme(AkColors.ink);
    return ThemeData(
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: AkColors.background,
      visualDensity: VisualDensity.standard,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: AkColors.ink,
        titleTextStyle: text.titleLarge,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          textStyle: text.titleMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AkColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AkSizes.radius)),
      ),
      chipTheme: ChipThemeData(labelStyle: text.labelLarge, shape: const StadiumBorder()),
    );
  }
}
