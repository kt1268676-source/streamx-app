import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import 'video_provider.dart';

/// The single entry point between the app and any video host.
///
/// Registers adapters by the `video_sources.provider` column value and
/// resolves catalog rows into [ResolvedVideoSource] objects:
///
///  - picks the adapter registered for `source.provider`, falling back to
///    a dev/mock adapter when configured (keeps tests + empty-env demo
///    runs working without polluting the architecture);
///  - normalises every failure into [VideoProviderException] subtypes, so
///    call sites handle "unavailable / expired / unsupported / crashed"
///    uniformly;
///  - refuses to hand out expired links — throw & re-resolve instead.
///
/// Migration rule (master plan): when the hosting phase adds Cloudflare /
/// Mux / adapter-X, ONLY this registry changes. UI, models, watch history,
/// rewards and VIP logic stay untouched.
class VideoResolutionService {
  VideoResolutionService({
    required Map<String, VideoProvider> adapters,
    this.fallbackAdapter,
  }) : _adapters = Map<String, VideoProvider>.of(adapters);

  final Map<String, VideoProvider> _adapters;

  /// Optional dev/mock adapter used when no registered adapter matches.
  /// null in production builds = unknown providers fail fast.
  final VideoProvider? fallbackAdapter;

  VideoProvider? adapterFor(String providerId) =>
      _adapters[providerId] ?? fallbackAdapter;

  /// Resolves a provider-neutral catalog row into playable information.
  Future<ResolvedVideoSource> resolve(VideoSource source) async {
    final VideoProvider? adapter = adapterFor(source.provider);

    if (adapter == null) {
      throw UnsupportedProviderException(
        'No video adapter registered for provider "${source.provider}".',
      );
    }

    final ResolvedVideoSource resolved;
    try {
      resolved = await adapter.resolve(source: source);
    } on VideoProviderException {
      rethrow;
    } on Object catch (error) {
      throw ProviderCrashedException(
        'Provider "${source.provider}" failed unexpectedly: $error',
      );
    }

    if (resolved.isExpired) {
      throw SourceUnavailableException(
        'Resolved playback link expired at ${resolved.expiresAt}. '
        'Re-resolve the source.',
      );
    }

    if (resolved.playbackUrl.trim().isEmpty) {
      throw const MalformedSourceException(
        'Adapter returned an empty playback URL.',
      );
    }

    return resolved;
  }
}
