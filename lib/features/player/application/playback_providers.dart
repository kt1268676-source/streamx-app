import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/backend_providers.dart';
import '../../../core/providers/video_providers.dart';
import '../../../models/resolved_video_source.dart';
import '../../../models/video_source.dart';
import '../../../models/watch_history_item.dart';
import '../../../services/video/video_provider.dart';
import '../../details/application/content_providers.dart';
import 'stream_selection.dart';

/// Language-tag selection override for a title (+ optional episode).
///
/// The player's language chips write the tapped row's source id here.
/// [playbackInfoProvider] watches this provider, so setting a value makes
/// it re-resolve THAT exact row immediately — the tap-to-switch flow stays
/// fully inside the provider layer (no screen restart, no rebuild).
final selectedSourceIdProvider =
    StateProvider.family<String?, (String, String?)>(
  (ref, ids) => null,
);

/// Audio-language override for AGGREGATOR sources (e.g. 4movie) that serve
/// every language from one catalog row. Holds a standardized tag ('hi',
/// 'en', 'ta'…); the resolver copies the primary row with this language so
/// the adapter can pick the matching audio stream.
///
/// Catalog-backed sources do not use this — their language variants are
/// real rows, selected through [selectedSourceIdProvider].
final selectedLanguageProvider =
    StateProvider.family<String?, (String, String?)>(
  (ref, ids) => null,
);

/// Optional quality preference. `Auto` leaves HLS adaptive bitrate selection
/// to the native player; an explicit value selects the matching catalog row.
final selectedQualityProvider =
    StateProvider.family<String, (String, String?)>(
  (ref, ids) => 'Auto',
);

/// Resolves the player's active playback for a title (+ optional episode).
///
/// Architecture contract: the player NEVER learns which provider serves
/// the stream. It receives a [ResolvedVideoSource] (URL/type/quality/
/// language) or a [VideoProviderException] — nothing else leaks out.
final playbackInfoProvider =
    FutureProvider.family<ResolvedVideoSource, (String, String?)>(
  (ref, ids) async {
    final List<VideoSource> sources =
        await ref.watch(videoSourcesProvider(ids).future);

    if (sources.isEmpty) {
      throw const SourceUnavailableException(
        'No active source for this item yet.',
      );
    }

    // Rows arrive sorted by sort_order; the first active row is the primary.
    // Language-tag taps pin an exact row; quality is matched WITHIN that
    // language (never silently swapping audio) — see stream_selection.dart.
    final String? selectedId = ref.watch(selectedSourceIdProvider(ids));
    final String quality = ref.watch(selectedQualityProvider(ids));
    VideoSource chosen = pickSource(
      sources,
      selectedSourceId: selectedId,
      quality: quality,
    );

    // Aggregator override: same row, different audio language. Catalog-
    // backed sources resolve to real rows instead, so this is a no-op for
    // them (their UI never writes this provider).
    final String? languageOverride = ref.watch(selectedLanguageProvider(ids));
    if (languageOverride != null && languageOverride.isNotEmpty) {
      chosen = chosen.copyWith(language: languageOverride);
    }

    return ref.watch(videoResolutionServiceProvider).resolve(chosen);
  },
);

/// The saved resume checkpoint for a title (+ optional episode). Used by
/// the player engine to seek seamlessly before playback starts. Errors
/// are reported — the engine treats them as "start from zero".
final resumePointProvider =
    FutureProvider.family<WatchHistoryItem?, (String, String?)>(
  (ref, ids) => ref
      .watch(watchHistoryRepositoryProvider)
      .getProgressFor(ids.$1, episodeId: ids.$2),
);
