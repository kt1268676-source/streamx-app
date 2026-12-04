/// Shared catalog hygiene used by every content source and every merged
/// search/home rail.
///
/// Three rules live here so they are applied consistently:
///  1. [isAdultContent] — adults are never shown or searchable anywhere.
///  2. [isRelevantToQuery] — a fuzzy upstream search may return unrelated
///     titles; only results that plausibly match the query are kept.
///  3. [dedupeKeyFor] — the same title returned by several sources (or in
///     several languages) is rendered once.
library;

/// Terms that identify adult/NSFW titles. Matched as whole words against the
/// title + genres (never the synopsis, which may legitimately mention them).
const Set<String> _adultTerms = <String>{
  'hentai',
  'hanime',
  'porn',
  'porno',
  'xxx',
  'nsfw',
  'ecchi',
  'uncensored',
  'r18',
  'r-18',
  'ahegao',
  'milf',
  'incest',
  'erotic',
  'erotica',
  'sex',
  '18+',
  'adult',
};

/// Exact, normalized titles that are adult works even without a keyword.
const Set<String> _adultTitles = <String>{
  'overflow',
};

/// True when [title]/[genres] describe adult content.
///
/// [description] is accepted for call-site symmetry but deliberately not
/// scanned: plot summaries often mention violence/sex in non-adult titles.
bool isAdultContent(
  String title, {
  String? description,
  List<String> genres = const <String>[],
}) {
  final String normalizedTitle = _normalize(title);
  if (normalizedTitle.isEmpty) return false;
  if (_adultTitles.contains(normalizedTitle)) return true;

  final String haystack = '$title ${genres.join(' ')}'.toLowerCase();
  for (final String term in _adultTerms) {
    final RegExp pattern = RegExp(
      '(^|[^a-z0-9])${RegExp.escape(term)}([^a-z0-9]|\$)',
    );
    if (pattern.hasMatch(haystack)) return true;
  }
  return false;
}

/// Words that carry no identifying meaning in a title query.
const Set<String> _stopWords = <String>{
  'the',
  'a',
  'an',
  'of',
  'and',
  'to',
  'in',
  'on',
  'for',
  'with',
  'at',
  'by',
  'from',
  'is',
  'season',
  'seasons',
  'part',
  'chapter',
  'episode',
  'series',
  'movie',
  'film',
  'ova',
  'ona',
  'special',
  'specials',
  'dub',
  'sub',
  'subbed',
  'dubbed',
};

/// Lowercase alphanumeric word tokens.
List<String> titleTokens(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .split(' ')
      .where((String token) => token.isNotEmpty)
      .toList(growable: false);
}

/// Whether [title] plausibly answers [query].
///
/// All meaningful query words (minus filler words and pure season numbers)
/// must appear in the candidate title, allowing a >=3 character prefix match
/// so `solo lev` still finds `Solo Leveling`. This is what stops KissKH's
/// fuzzy endpoint from injecting C-Dramas into anime searches.
/// For catalog browse (empty query), return true always.
bool isRelevantToQuery(String query, String title) {
  if (query.isEmpty) return true; // Catalog browse — show all
  final List<String> queryTokens = titleTokens(query)
      .where((String token) => !_stopWords.contains(token))
      .where((String token) => !RegExp(r'^\d+$').hasMatch(token))
      .toList(growable: false);
  if (queryTokens.isEmpty) return true;

  final List<String> candidates = titleTokens(title);
  if (candidates.isEmpty) return false;

  int matched = 0;
  for (final String needle in queryTokens) {
    final bool hit = candidates.any((String word) {
      if (word == needle) return true;
      if (needle.length >= 3 && word.startsWith(needle)) return true;
      if (word.length >= 3 && needle.startsWith(word)) return true;
      return false;
    });
    if (hit) matched++;
  }

  // One-word queries only need that word; longer queries tolerate a single
  // misspelling/abbreviation but never a completely different show.
  if (queryTokens.length == 1) return matched == 1;
  return matched / queryTokens.length >= 0.75;
}

/// Stable identity for duplicate removal: punctuation/case insensitive and
/// year-aware (a remake with a different year stays a separate title).
String dedupeKeyFor(String title, int? year) {
  final String normalized = _normalize(title);
  if (normalized.isEmpty) return '';
  return '$normalized|${year ?? '?'}';
}

/// Words that mark a *different* work in the same franchise.
const Set<String> _formatWords = <String>{
  'movie',
  'film',
  'ova',
  'ona',
  'special',
  'specials',
  'recap',
  'dub',
  'sub',
  'live',
  'action',
};

/// Season/part number encoded in a title (`Season 2`, `Part 1`, `S3`, `2nd
/// Season`), or null when the title is not explicitly numbered.
int? _seasonSignature(String title) {
  final String lower = title.toLowerCase();
  final RegExpMatch? explicit = RegExp(
    r'(?:season|part|cour)\s*(\d+)|\bs(\d+)\b|(\d+)(?:st|nd|rd|th)\s+season',
  ).firstMatch(lower);
  if (explicit == null) return null;
  return int.tryParse(explicit.group(1) ?? explicit.group(2) ?? explicit.group(3) ?? '');
}

/// Whether two listings describe the same work even though one source used
/// an English title and another the romaji title (or added the alias after
/// the dash). This is what stops KissKH's `English - Romaji` titles from
/// duplicating the same anime that 4movie lists under its English name.
bool titlesLikelySame(String titleA, int? yearA, String titleB, int? yearB) {
  if (yearA != null && yearB != null && yearA != yearB) return false;

  final int? seasonA = _seasonSignature(titleA);
  final int? seasonB = _seasonSignature(titleB);
  if (seasonA != null && seasonB != null && seasonA != seasonB) return false;

  Set<String> tokens(String value) => titleTokens(value)
      .where((String token) => !_stopWords.contains(token))
      .where((String token) => !RegExp(r'^\d+$').hasMatch(token))
      .toSet();

  final Set<String> a = tokens(titleA);
  final Set<String> b = tokens(titleB);
  if (a.length < 2 || b.length < 2) return false;

  final Set<String> intersection = a.intersection(b);
  final int smaller = a.length < b.length ? a.length : b.length;
  if (intersection.length != smaller) return false;

  // `One Piece` vs `One Piece Film: Red` are different works.
  final Set<String> extra = a.length > b.length
      ? a.difference(b)
      : b.difference(a);
  return !extra.any(_formatWords.contains);
}

String _normalize(String value) {
  return value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
}
