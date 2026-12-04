import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import 'video_provider.dart';

/// TEST-ONLY public demonstration stream. Do not ship user data through
/// this — real hosting adapters in the hosting phase replace this route
/// entirely by registering themselves in the resolver registry.
const String kDevDemoStreamUrl = 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8';

/// Dev/offline stand-in implementing the adapter contract so the whole
/// pipeline (catalog → resolution → player shell) is testable before any
/// real hosting integration exists.
///
/// Behaviour:
///  - `provider_reference` that is already an absolute URL is passed
///    through (classified by extension useful in tests).
///  - any other non-empty reference (tags like 'demo-hls') resolves to
///    [kDevDemoStreamUrl] as HLS.
///  - an empty/blank reference fails with [MalformedSourceException] —
///    exercising the graceful failure path end to end.
final class DevVideoProvider extends VideoProvider {
  const DevVideoProvider();

  @override
  String get id => 'dev';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final String reference = source.providerReference.trim();

    if (reference.isEmpty) {
      throw MalformedSourceException(
        'Source ${source.id} has an empty provider_reference and cannot '
        'be resolved.',
      );
    }

    final String url =
        reference.startsWith('http') ? reference : kDevDemoStreamUrl;

    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: url,
      streamType: StreamType.ofUrl(url),
      quality: source.quality,
      language: source.language,
      // Dev origin requires nothing special; real adapters fill referer
      // or token headers when their host demands it.
      headers: const <String, String>{},
      expiresAt: null,
    );
  }
}
