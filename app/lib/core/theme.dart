import 'package:material_ui/material_ui.dart';

/// Sizes for the child-facing UI (docs/01-technical-design.md §3.4).
abstract final class AkSizes {
  /// Minimum touch target in child screens (adult guideline is 48).
  static const double childTarget = 96;

  /// Minimum gap between child touch targets.
  static const double targetGap = 24;

  static const double radius = 28;
  static const double pagePadding = 24;
}

abstract final class AkColors {
  static const seed = Color(0xFF2E9E6A); // calm green
  static const sunshine = Color(0xFFFFC94D);
  static const sky = Color(0xFF5BB8F5);
  static const coral = Color(0xFFFF8A65);
  static const background = Color(0xFFFFFBF2); // soft cream, easier on the eyes than white
}

abstract final class AkTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: AkColors.seed, surface: AkColors.background);
    // Scale the size geometry up a little for readability. The geometry theme
    // carries no colours, so set them explicitly or plain Text renders near-white.
    final sizes = Typography.material2021().englishLike.apply(
      fontSizeFactor: 1.15,
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: AkColors.background,
      visualDensity: VisualDensity.standard,
      textTheme: sizes,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AkSizes.radius)),
      ),
    );
  }
}
