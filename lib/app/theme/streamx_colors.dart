import 'package:flutter/material.dart';

/// StreamX color system, extracted from the Google Stitch
/// "AniVerse / KuroStream" design identity.
///
/// Deep obsidian canvas + electric cyan interactive accents +
/// neon-violet premium auras, all with glassmorphic surfaces.
class StreamXColors {
  const StreamXColors._();

  // Canvas & surfaces
  /// Level 0 — pure base canvas behind all content.
  static const Color canvas = Color(0xFF0A0A10);

  /// Level 1 — base glass surface (rgba(18, 17, 26)).
  static const Color surface = Color(0xFF12111A);

  /// Level 2 — active card / floating sheet surface (rgba(24, 22, 34)).
  static const Color surfaceHigh = Color(0xFF181622);

  /// Identity container shades for M3 surface roles.
  static const Color surfaceContainerLowest = Color(0xFF0E0E14);
  static const Color surfaceContainerLow = Color(0xFF1B1B21);
  static const Color surfaceContainer = Color(0xFF1F1F25);
  static const Color surfaceContainerHigh = Color(0xFF2A2930);
  static const Color surfaceContainerHighest = Color(0xFF35343B);

  // Content
  static const Color onSurface = Color(0xFFE4E1EA);
  static const Color onSurfaceVariant = Color(0xFFBCC9CD);
  static const Color textMuted = Color(0xFF64748B);

  // Primary — electric cyan interactive accent.
  static const Color primary = Color(0xFF06B6D4);

  /// Bright cyan for icons, badges and selected states (surface-tint).
  static const Color primaryBright = Color(0xFF4CD7F6);
  static const Color primaryDeep = Color(0xFF0891B2);
  static const Color onPrimary = Color(0xFF0A0A10);

  // Secondary — neon violet (VIP / premium tier aura).
  static const Color violet = Color(0xFF8B5CF6);
  static const Color violetContainer = Color(0xFF571BC1);
  static const Color onViolet = Color(0xFFFFFFFF);

  // Tertiary — sky accent for tag-along highlights.
  static const Color tertiary = Color(0xFF7BD0FF);

  // Error
  static const Color error = Color(0xFFFFB4AB);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color onErrorContainer = Color(0xFFFFDAD6);

  // Borders & glass
  /// Structural twilight rim (#2D274A).
  static const Color border = Color(0xFF2D274A);

  /// rgba(18, 17, 26, 0.72) — Level 1 glass panel fill.
  static const Color glassSurface = Color(0xB812111A);

  /// rgba(24, 22, 34, 0.84) — Level 2 active surface fill.
  static const Color glassSurfaceHigh = Color(0xD6181622);

  /// rgba(45, 39, 74, 0.45) — structural glass panel border.
  static const Color glassBorder = Color(0x732D274A);

  /// rgba(6, 182, 212, 0.25) — active / focused card border.
  static const Color activeBorder = Color(0x4006B6D4);

  /// Cyan glow (focused CTA halo).
  static const Color primaryGlow = Color(0x5A06B6D4);

  // Chips / badges
  /// rgba(6, 182, 212, 0.15) — SUB / DUB / 4K badge fill.
  static const Color badgeCodeFill = Color(0x2606B6D4);

  /// 135° cyan→teal gradient used by the primary CTA.
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, primaryDeep],
  );

  /// Ambient aura glow for focused / playing states.
  static const List<BoxShadow> focusedGlow = [
    BoxShadow(
      color: Color(0x5906B6D4),
      blurRadius: 24,
      spreadRadius: 0,
      offset: Offset.zero,
    ),
    BoxShadow(
      color: Color(0x408B5CF6),
      blurRadius: 32,
      spreadRadius: 0,
      offset: Offset(0, 8),
    ),
  ];
}

/// Alpha values as doubles, handy when building semi-transparent variants.
class StreamXOpacity {
  const StreamXOpacity._();

  static const double panelLow = 0.72;

  static const double panelHigh = 0.84;

  static const double borderSubtle = 0.45;

  static const double activeBorder = 0.25;
}
