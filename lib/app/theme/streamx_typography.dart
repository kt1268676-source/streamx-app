import 'package:flutter/material.dart';

/// StreamX typography, matching the Stitch design system:
///
/// - Headlines & titles: **Outfit** (tight tracking, punchy cinematic feel).
/// - Body & metadata: **Plus Jakarta Sans** (neutral tracking, open counters).
///
/// Font sizes, weights, and line heights mirror the named styles in
/// `DESIGN.md` (display-hero → label-sm). Physical letter-spacing values
/// are `-0.02em` for Outfit headlines and `+0.04em` for label-sm badges.
class StreamXTypography {
  const StreamXTypography._();

  static const String displayFamily = 'Outfit';
  static const String bodyFamily = 'Plus Jakarta Sans';

  // Display / hero
  static const TextStyle displayLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 40,
    fontWeight: FontWeight.w800,
    height: 48 / 40,
    letterSpacing: -0.8,
  );

  /// Mobile hero size — this is the one used on Android screens.
  static const TextStyle displayMedium = TextStyle(
    fontFamily: displayFamily,
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 38 / 32,
    letterSpacing: -0.64,
  );

  static const TextStyle displaySmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 30 / 24,
    letterSpacing: -0.48,
  );

  // Headlines
  static const TextStyle headlineLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 34 / 28,
    letterSpacing: -0.56,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontFamily: displayFamily,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 28 / 22,
    letterSpacing: -0.44,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 24 / 18,
    letterSpacing: -0.36,
  );

  // Titles (Outfit, mid sizes for app bars and cards)
  static const TextStyle titleLarge = TextStyle(
    fontFamily: displayFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 26 / 20,
    letterSpacing: -0.4,
  );

  static const TextStyle titleMedium = TextStyle(
    fontFamily: displayFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 22 / 16,
    letterSpacing: -0.32,
  );

  static const TextStyle titleSmall = TextStyle(
    fontFamily: displayFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    letterSpacing: -0.28,
  );

  // Body (Plus Jakarta Sans)
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 16 / 12,
  );

  // Labels (Plus Jakarta Sans, semibold/bold)
  static const TextStyle labelLarge = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 18 / 14,
  );

  static const TextStyle labelMedium = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 16 / 12,
  );

  /// Metadata & badges ("4K HDR", "SUB", "DUB", "EP 24").
  static const TextStyle labelSmall = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 10,
    fontWeight: FontWeight.w700,
    height: 12 / 10,
    letterSpacing: 0.4,
  );

  /// Full Material 3 text theme with the StreamX families applied.
  static const TextTheme textTheme = TextTheme(
    displayLarge: displayLarge,
    displayMedium: displayMedium,
    displaySmall: displaySmall,
    headlineLarge: headlineLarge,
    headlineMedium: headlineMedium,
    headlineSmall: headlineSmall,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );
}
