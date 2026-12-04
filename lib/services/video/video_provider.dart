import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';

/// Base exception for every playback-resolution failure.
///
/// Call sites (player, watch history, UI) only ever need to catch this one
/// type — adapter-specific errors are normalised by the service layer.
sealed class VideoProviderException implements Exception {
  const VideoProviderException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The source exists but cannot be served right now: expired link,
/// inactive row, host outage. Retry/re-resolve later.
final class SourceUnavailableException extends VideoProviderException {
  const SourceUnavailableException(super.message);
}

/// No adapter registered for the provider id stored in
/// `video_sources.provider`. Missing migration/registration problem.
final class UnsupportedProviderException extends VideoProviderException {
  const UnsupportedProviderException(super.message);
}

/// The adapter output or upstream reference is unusable (empty
/// provider_reference, empty resolved URL, malformed data).
final class MalformedSourceException extends VideoProviderException {
  const MalformedSourceException(super.message);
}

/// The adapter itself crashed with an unexpected error. Wrapped by the
/// service so every provider failure stays a [VideoProviderException].
final class ProviderCrashedException extends VideoProviderException {
  const ProviderCrashedException(super.message);
}

/// Access authorization failure raised BY THE SERVER (Phase 12): the
/// title is VIP-locked and the calling user has no live
/// `premium_until > now()` window. This is decided in the protected
/// source-resolution RPC — the client cannot bypass it by hiding UI
/// elements. Routes the player to the "VIP Required" upgrade state.
final class VipRequiredException extends VideoProviderException {
  const VipRequiredException(super.message);
}

/// Provider-independent contract every hosting integration implements.
///
/// The UI, player engine, watch history, rewards and VIP logic NEVER see
/// concrete adapters — they only touch [VideoProviderException] and
/// [ResolvedVideoSource]. Migrating providers (temporary dev adapter →
/// Cloudflare/hosting phase) is a change under this file only.
abstract base class VideoProvider {
  const VideoProvider();

  /// Stable identifier matching the `video_sources.provider` column value,
  /// e.g. 'dev', 'r2', 'mux'.
  String get id;

  /// Turn a provider-neutral catalog row into playable information.
  ///
  /// Implementations must throw [VideoProviderException] subclasses for
  /// any failure (never raw platform errors) so the service layer can
  /// keep error handling uniform.
  Future<ResolvedVideoSource> resolve({required VideoSource source});
}
