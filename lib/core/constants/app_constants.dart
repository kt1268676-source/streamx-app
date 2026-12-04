/// App-wide constants for StreamX.
///
/// Anything project- or environment-specific (API keys, video URLs,
/// ad IDs, ...) must come from configuration or Supabase — never
/// from this file or anywhere else in the UI / business logic.
class AppConstants {
  const AppConstants._();

  static const String appName = 'StreamX';
  static const String appTagline = 'Anime & Movies';
  static const String packageName = 'com.keshav.streamx';
}

/// Spacing scale from the Stitch design system ("AniVerse / KuroStream").
class StreamXSpacing {
  const StreamXSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Outer horizontal margin: 1.25rem (20px) on mobile.
  static const double screenMargin = 20;
}

/// Corner radius scale from the Stitch design system.
class StreamXRadius {
  const StreamXRadius._();

  /// Small elements: 0.5rem.
  static const double sm = 8;

  /// Default container radius: 1rem.
  static const double md = 16;

  /// Cards / bottom sheets: 1.5rem (rounded-2xl) and above.
  static const double card = 24;

  /// XL sheets: 2rem.
  static const double sheet = 32;

  /// Fully rounded (pill) geometry.
  static const double pill = 999;

  /// App icon / logo tile radius.
  static const double logo = 14;
}
