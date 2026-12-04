import '../../../models/video_source.dart';

/// Provider-neutral stream selection for the player.
///
/// Kept as pure functions (no Riverpod, no IO) so the selection rules that
/// drive the quality/language switchers can be unit-tested directly.
///
/// Rules:
///  - The catalog's first active row (sort_order) is the default.
///  - An explicit [selectedSourceId] (language-tag tap) pins the row.
///  - A requested [quality] is matched WITHIN the pinned language first,
///    then across any language, and finally ignored (keeping the current
///    row) — the player must never silently switch language just because
///    the requested quality only exists in another audio track.

/// Returns the row that should drive playback for the current selection.
///
/// [sources] must be non-empty and already ordered by `sort_order`.
VideoSource pickSource(
  List<VideoSource> sources, {
  String? selectedSourceId,
  String quality = 'Auto',
}) {
  if (sources.isEmpty) {
    throw ArgumentError.value(sources, 'sources', 'must not be empty');
  }

  VideoSource base = sources.first;
  if (selectedSourceId != null) {
    for (final VideoSource source in sources) {
      if (source.id == selectedSourceId) {
        base = source;
        break;
      }
    }
  }

  final String wanted = quality.trim();
  if (wanted.isEmpty || wanted.toLowerCase() == 'auto') return base;

  // Same audio track first — quality switching must not change language.
  for (final VideoSource source in sources) {
    if (source.language == base.language && source.quality == wanted) {
      return source;
    }
  }
  // Then any row that actually carries that quality.
  for (final VideoSource source in sources) {
    if (source.quality == wanted) return source;
  }
  // Not offered for this title: keep what is playing instead of failing.
  return base;
}

/// Distinct qualities that ACTUALLY exist for the active language, ordered
/// from highest to lowest. The player builds its chips from this list so it
/// never offers a quality the catalog does not have.
List<String> qualitiesFor(
  List<VideoSource> sources, {
  String? selectedSourceId,
}) {
  if (sources.isEmpty) return const <String>[];

  String language = sources.first.language;
  if (selectedSourceId != null) {
    for (final VideoSource source in sources) {
      if (source.id == selectedSourceId) {
        language = source.language;
        break;
      }
    }
  }

  final Set<String> found = <String>{};
  for (final VideoSource source in sources) {
    if (source.language == language && source.quality.trim().isNotEmpty) {
      found.add(source.quality);
    }
  }

  final List<String> ordered = found.toList()
    ..sort((String a, String b) => _rank(b).compareTo(_rank(a)));
  return ordered;
}

/// Whether a quality/language badge carries real information. Aggregator
/// sources (HTML hosts) leave both at their defaults, and the player already
/// shows real language chips — so "Auto" / "auto" badges are pure noise.
bool hasPlaybackDetail(String value) {
  final String normalized = value.trim().toLowerCase();
  return normalized.isNotEmpty && normalized != 'auto';
}

/// Numeric rank for a quality label; unknown labels sort below known ones.
int _rank(String quality) {
  final String digits = quality.replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(digits) ?? 0;
}
