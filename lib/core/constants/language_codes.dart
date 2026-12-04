/// Standardized ISO-639-1-ish language tags for resolved video sources.
///
/// Phase 16 contract: the VIDEO SOURCE layer always carries these short
/// tags ('en', 'hi', ...) so the player's language selector can identify
/// tracks consistently — even though the DATABASE `language` column stores
/// the long-form names ('english', 'hindi', 'japanese', ...).
///
/// [fromCatalogLanguage] bridges the two worlds: the catalog row's long
/// name is mapped to its tag, and anything unknown degrades to the first
/// [fallbackTag] ('en' by default) instead of throwing — a missing
/// mapping can never break playback.
library;

/// The standardized tags, ordered primary-first ('en', 'hi').
///
/// 'ja' (Japanese audio) and the regional Indian tags exist so anime sources
/// can be tagged precisely when the catalog carries them.
const List<String> kStreamXLanguageTags = <String>[
  'en',
  'hi',
  'ja',
  'ta',
  'te',
];

/// Fallback tag used when no mapping (and no default list) applies.
const String kDefaultLanguageTag = 'en';

/// Maps a DATABASE `language` column value ('english', 'hindi', 'japanese',
/// 'tamil', 'telugu') to its standardized tag.
///
/// Case-insensitive and synonym-tolerant ('en', 'english' → 'en'). Unknown
/// values fall back to [fallbackTag] rather than throwing.
String standardizeLanguageTag(String? catalogLanguage,
    {String fallbackTag = kDefaultLanguageTag}) {
  if (catalogLanguage == null) return fallbackTag;
  switch (catalogLanguage.trim().toLowerCase()) {
    case 'english':
    case 'en':
      return 'en';
    case 'hindi':
    case 'hi':
      return 'hi';
    case 'japanese':
    case 'ja':
      return 'ja';
    case 'tamil':
    case 'ta':
      return 'ta';
    case 'telugu':
    case 'te':
      return 'te';
    default:
      return fallbackTag;
  }
}
