import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/audio/sfx_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/providers/watch_history_providers.dart';
import '../../../core/utils/subtitle_text.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../models/content_item.dart';
import '../../../models/episode.dart';
import '../../../models/external_content.dart';
import '../../../models/resolved_video_source.dart';
import '../../../models/video_source.dart';
import '../../../models/watch_history_item.dart';
import '../../../shared_widgets/source_badge_row.dart';
import '../../../services/video/video_provider.dart';
import '../../details/application/content_providers.dart';
import '../application/playback_providers.dart';
import '../application/mini_player_provider.dart';
import '../application/stream_playability.dart';
import '../application/stream_selection.dart';
import '../application/watch_progress_recorder.dart';
import 'player_motion.dart';

/// Video player screen.
///
/// Architecture rule (Phase 6/7): the widget NEVER learns which provider
/// serves the stream and never touches raw catalog references. It only
/// consumes a [ResolvedVideoSource] handed over by
/// [playbackInfoProvider] — playback URL, stream type, quality, language
/// and optional headers — through the VideoProvider abstraction layer.
///
/// State coverage: resolving → engine loading → buffering (Chewie UI) →
/// ready → error (with Retry) → engine disposed on every transition and
/// on route exit to prevent leaks. Progress recording (Phase 8) is
/// throttled via [WatchProgressRecorder] ticks + an exit flush, and
/// resume seeks to the saved checkpoint before playback starts.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.titleId, this.episodeId});

  final String titleId;
  final String? episodeId;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;

  /// V4.2 sleep timer: auto-pause at the armed deadline.
  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;

  /// The catalog source the loaded engine belongs to — used to skip
  /// redundant re-initialisation when the same source re-resolves.
  String? _playbackSourceId;

  /// Whether the resolved stream is an embed page (not decodable here).
  bool _embedOnly = false;

  /// Short error text from engine initialisation (kept out of the
  /// provider so Retry is purely local to the engine).
  String? _initError;

  /// URL of the engine currently attached. Used together with
  /// [_playbackSourceId] to detect a REAL change: aggregator rows resolve to
  /// a different URL for the same catalog row when the audio language
  /// changes, so comparing ids alone would silently keep the old stream.
  String? _playbackUrl;

  /// Guards auto-advance so a single video completion fires exactly one
  /// navigation to the next episode (Chewie/video_player can emit several
  /// completed ticks while the route teardown happens).
  bool _autoAdvanced = false;

  /// Last resolved playback, kept so the CC sheet can list provider-advertised
  /// subtitle tracks without re-resolving.
  ResolvedVideoSource? _lastResolved;

  /// Parsed cues of the selected sidecar track. Chewie only draws subtitles
  /// when a track is selected on its controller, so cues are pushed through
  /// `setLiveSubtitle` as playback advances.
  Subtitles? _activeSubtitles;
  Timer? _subtitleTimer;

  /// Guards against dispose/init races when the user retries rapidly.
  int _generation = 0;

  /// Maximum wait for the platform engine's `initialize()` handshake.
  ///
  /// A dead/hanging stream origin used to hold the spinner forever; after
  /// this window the engine is failed into the error panel with Retry. The
  /// window must cover slow upstream HLS/CDN handshakes (the edge resolver
  /// can itself take a couple of seconds before the first segment arrives),
  /// so 5s used to falsely mark working Director's Cut streams as offline.
  static const Duration _kStreamLoadTimeout = Duration(seconds: 20);

  /// Phase 8: throttled progress recorder + periodic tick timer.
  Timer? _progressTimer;
  WatchProgressRecorder? _recorder;

  (String, String?) get _key => (widget.titleId, widget.episodeId);

  /// External titles are not Supabase rows: no watch-history writes and no
  /// season/episode navigation for them.
  bool get _isExternal =>
      ExternalContentRef.tryParse(widget.titleId) != null;

  @override
  void initState() {
    super.initState();
    // Publish the session so the shell's mini-player bar can offer a
    // one-tap resume while the user browses other tabs.
    ref.read(miniPlayerProvider.notifier).state = MiniPlayerSession(
      contentId: widget.titleId,
      episodeId: widget.episodeId,
    );

    // v5.7: mute all UI SFX while this screen is active (only the
    // player-safe events in SfxService may sound).
    ref.read(sfxServiceProvider).setVideoPlaybackActive(true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Fullscreen landscape mutes SFX entirely per the master rules.
    ref.read(sfxServiceProvider).setPlayerLandscape(
          MediaQuery.orientationOf(context) == Orientation.landscape,
        );
  }

  @override
  void dispose() {
    _generation++;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _resetSubtitlePlayback();
    _progressTimer?.cancel();
    _progressTimer = null;
    _flushProgressOnExit();
    _disposeEngine();

    // v5.7: restore SFX on route exit (including landscape mute).
    final SfxService sfx = ref.read(sfxServiceProvider);
    sfx.setPlayerLandscape(false);
    sfx.setVideoPlaybackActive(false);
    super.dispose();
  }

  /// Fire-and-forget final checkpoint (recorder lives app-scoped, so the
  /// async write survives route exit; recorder coalesces failures).
  void _flushProgressOnExit() {
    if (_isExternal) return;
    final VideoPlayerController? controller = _videoController;
    if (controller == null) {
      return;
    }
    final VideoPlayerValue value = controller.value;
    if (value.duration <= Duration.zero) {
      return;
    }
    final WatchProgressRecorder recorder =
        _recorder ?? ref.read(watchProgressRecorderProvider);
    recorder.record(
      contentId: widget.titleId,
      episodeId: widget.episodeId,
      positionSeconds: value.position.inSeconds,
      durationSeconds: value.duration.inSeconds,
      force: true,
    );
  }

  /// Periodic tick: source-agnostic seconds only — nothing about the
  /// host adapter is recorded. Throttling and offline coalescing live in
  /// the recorder; ticks merely observe the player clock.
  void _recordTick(Timer _) {
    if (_isExternal) return;
    final VideoPlayerController? controller = _videoController;
    if (controller == null || !controller.value.isPlaying) {
      return;
    }
    final VideoPlayerValue value = controller.value;
    if (value.duration <= Duration.zero) {
      return;
    }
    final WatchProgressRecorder recorder =
        _recorder ?? ref.read(watchProgressRecorderProvider);
    recorder.record(
      contentId: widget.titleId,
      episodeId: widget.episodeId,
      positionSeconds: value.position.inSeconds,
      durationSeconds: value.duration.inSeconds,
    );
  }

  /// V4.2 sleep timer picker. 0 = off; any other choice arms a countdown
  /// that pauses the engine when it expires.
  Future<void> _pickSleepTimer() async {
    final int? minutes = await showDialog<int>(
      context: context,
      builder: (BuildContext dialogContext) => SimpleDialog(
        title: const Text('Sleep Timer'),
        children: <Widget>[
          for (final (int, String) option in const <(int, String)>[
            (0, 'Off'),
            (15, '15 minutes'),
            (30, '30 minutes'),
            (45, '45 minutes'),
            (60, '60 minutes'),
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(option.$1),
              child: Text(option.$2),
            ),
        ],
      ),
    );
    if (minutes == null) return;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    if (!mounted) return;
    setState(() => _sleepEndsAt = null);
    if (minutes == 0) return;
    setState(
      () => _sleepEndsAt = DateTime.now().add(Duration(minutes: minutes)),
    );
    _sleepTimer = Timer(Duration(minutes: minutes), () async {
      final VideoPlayerController? controller = _videoController;
      if (controller != null) {
        try {
          await controller.pause();
        } catch (_) {}
      }
      if (mounted) setState(() => _sleepEndsAt = null);
    });
  }

  Future<void> _showSubtitleTrackPicker(
    List<SubtitleTrackOption> tracks,
  ) async {
    final bool subtitlesOn = _chewieController?.showSubtitles == true;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: StreamXColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                StreamXSpacing.lg,
                StreamXSpacing.lg,
                StreamXSpacing.lg,
                StreamXSpacing.sm,
              ),
              child: Text(
                'Subtitles (CC)',
                style: StreamXTypography.headlineSmall,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.subtitles_off_rounded),
              title: const Text('Off'),
              trailing: subtitlesOn ? null : const Icon(Icons.check_rounded),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _disableSubtitles();
              },
            ),
            for (final SubtitleTrackOption track in tracks)
              ListTile(
                leading: const Icon(Icons.closed_caption_rounded),
                title: Text(track.label),
                subtitle:
                    track.language.isEmpty ? null : Text(track.language),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  final ChewieController? chewie = _chewieController;
                  if (chewie != null) {
                    unawaited(_applySubtitleTrack(track, chewie));
                  }
                },
              ),
            const SizedBox(height: StreamXSpacing.sm),
          ],
        ),
      ),
    );
  }

  /// Fetches a VTT sidecar and feeds it to Chewie's caption renderer.
  ///
  /// Subtitles are a bonus, never a playback blocker: any failure (dead
  /// host, malformed file) silently leaves the video running.
  Future<void> _applySubtitleTrack(
    SubtitleTrackOption track,
    ChewieController chewie,
  ) async {
    try {
      final http.Response response = await http
          .get(Uri.parse(track.url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      if (!mounted || !identical(chewie, _chewieController)) return;

      final WebVTTCaptionFile file =
          WebVTTCaptionFile(SubtitleText.toWebVtt(response.body));
      final List<Subtitle> cues = <Subtitle>[
        for (final Caption caption in file.captions)
          Subtitle(
            index: caption.number,
            start: caption.start,
            end: caption.end,
            text: caption.text,
          ),
      ];
      if (cues.isEmpty) return;

      final Subtitles parsed = Subtitles(cues);
      final SubtitleTrack selected = SubtitleTrack(
        id: track.url,
        label: track.label,
        language: track.language,
      );
      _activeSubtitles = parsed;

      // Chewie's controls only draw cues when a track is selected on the
      // controller. Assigning `subtitle`/`showSubtitles` directly leaves its
      // internal `_subtitleOn` false, which is why sidecars never appeared.
      // Selecting a track also makes Chewie use its live-subtitle slot, so
      // feed the cue active at the current player position.
      chewie
        ..setSubtitleTracks(<SubtitleTrack>[selected])
        ..selectSubtitleTrack(selected)
        ..showSubtitles = true;

      _subtitleTimer?.cancel();
      _subtitleTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        final VideoPlayerController? controller = _videoController;
        final Subtitles? active = _activeSubtitles;
        if (!mounted || controller == null || active == null) return;
        final String text = active
            .getByPosition(controller.value.position)
            .whereType<Subtitle>()
            .map((Subtitle cue) => '${cue.text}')
            .join('\n');
        chewie.setLiveSubtitle(text.isEmpty ? null : text);
      });
      if (mounted) setState(() {});
    } on Object {
      // Unreachable/invalid subtitle host: keep the video playing.
    }
  }

  void _resetSubtitlePlayback() {
    _subtitleTimer?.cancel();
    _subtitleTimer = null;
    _activeSubtitles = null;
  }

  void _disableSubtitles() {
    final ChewieController? chewie = _chewieController;
    if (chewie == null) return;
    _resetSubtitlePlayback();
    chewie
      ..selectSubtitleTrack(null)
      ..setSubtitleTracks(const <SubtitleTrack>[])
      ..showSubtitles = false
      ..setLiveSubtitle(null);
    if (mounted) setState(() {});
  }

  /// CC sheet: real provider tracks when available, request flow otherwise.
  Future<void> _showSubtitleSheet() async {
    final List<SubtitleTrackOption> tracks =
        _lastResolved?.subtitleTracks ?? const <SubtitleTrackOption>[];
    if (tracks.isNotEmpty) {
      await _showSubtitleTrackPicker(tracks);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: StreamXColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
      ),
      builder: (BuildContext sheetContext) => Padding(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Subtitles (CC)', style: StreamXTypography.headlineSmall),
            const SizedBox(height: StreamXSpacing.sm),
            Text(
              'This stream has no selectable subtitle tracks right now. '
              'You can request Hindi / English subtitle tracks for this '
              'title — requests are reviewed in the admin panel.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('Close'),
                  ),
                ),
                const SizedBox(width: StreamXSpacing.md),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      context.push(StreamXRouter.request);
                    },
                    icon: const Icon(Icons.translate_rounded, size: 18),
                    label: const Text('Request Subtitles'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _disposeEngine() {
    // Chewie does NOT dispose the underlying video controller on its own.
    // Exit fullscreen first if active — prevents orphaned fullscreen route.
    if (_chewieController?.isFullScreen == true) {
      _chewieController?.exitFullScreen();
    }
    _resetSubtitlePlayback();
    _progressTimer?.cancel();
    _progressTimer = null;
    _videoController?.removeListener(_onEngineTick);
    _chewieController?.dispose();
    _chewieController = null;
    _videoController?.dispose();
    _videoController = null;
  }

  /// Auto-advance listener: fires only when the current video genuinely
  /// completes — no Skip Intro / Next Episode pills, no outro guessing.
  void _onEngineTick() {
    final VideoPlayerController? controller = _videoController;
    if (controller == null || !mounted) return;
    final VideoPlayerValue value = controller.value;
    if (!value.isInitialized) return;

    if (value.isCompleted || _autoAdvanced) {
      if (_autoAdvanced) return;
      _autoAdvanced = true;
      // Defer navigation out of the player's notify loop.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final String? next = _nextEpisodeId();
        if (next != null) {
          context.go(StreamXRouter.watchRoute(widget.titleId, episodeId: next));
        }
      });
    }
  }

  void _onResolved(ResolvedVideoSource playback) {
    // Guard: skip if already processed for this exact URL+generation
    if (_playbackSourceId == playback.sourceId &&
        _playbackUrl == playback.playbackUrl &&
        _videoController != null &&
        _initError == null) {
      return;
    }
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      
      // Double-check: another callback might have started the same source
      final bool alreadyFresh =
          _playbackSourceId == playback.sourceId &&
          _playbackUrl == playback.playbackUrl &&
          _videoController != null;
      if (alreadyFresh) return;
      
      _lastResolved = playback;
      _startEngine(playback);
    });
  }

  /// (Re)creates the engine for a resolved source. SAFE to call for the
  /// same source again — used by the Retry button.
  Future<void> _startEngine(ResolvedVideoSource playback) async {
    final int generation = ++_generation;
    _autoAdvanced = false;

    // Preserve position for in-session switches (language/quality on same
    // source). Resume-from-history is only used on first load.
    final int preservedPositionMs =
        _videoController?.value.position.inMilliseconds ?? 0;
    final bool isSwitch =
        _playbackSourceId == playback.sourceId && _videoController != null;

    _disposeEngine();
    if (mounted) {
      setState(() {
        _initError = null;
        _embedOnly = !isDirectlyPlayable(playback.streamType);
        _playbackSourceId = playback.sourceId;
        _playbackUrl = playback.playbackUrl;
      });
    }

    if (_embedOnly) {
      return; // Informative state rendered in build().
    }

    final VideoPlayerController controller = VideoPlayerController.networkUrl(
      Uri.parse(playback.playbackUrl),
      httpHeaders: playback.headers,
    );

    try {
      await controller.initialize().timeout(_kStreamLoadTimeout);
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }

      // On language/quality switch keep current position; on first load
      // restore watch-history resume point.
      if (isSwitch && preservedPositionMs > 1000) {
        final int maxMs = controller.value.duration.inMilliseconds;
        final int target = maxMs > 0 && preservedPositionMs > maxMs - 2000
            ? (maxMs - 2000).clamp(0, maxMs)
            : preservedPositionMs;
        await controller.seekTo(Duration(milliseconds: target));
      } else if (!_isExternal) {
        try {
          final WatchHistoryItem? progress = await ref
              .read(resumePointProvider(_key).future);
          if (mounted && generation == _generation && progress != null) {
            final int totalSeconds = controller.value.duration.inSeconds;
            final bool nearEnd = totalSeconds > 0 &&
                progress.positionSeconds >= totalSeconds - 5;
            if (!progress.isCompleted &&
                !nearEnd &&
                progress.positionSeconds > 5) {
              await controller.seekTo(
                Duration(seconds: progress.positionSeconds),
              );
            }
          }
        } on Object {
          // Resume is optional niceness; never block playback start.
        }
      }

      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }

      controller.addListener(_onEngineTick);

      final ChewieController chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: true,
        looping: false,
        allowFullScreen: true,
        showControls: true,
        errorBuilder: (BuildContext context, String message) =>
            _EngineErrorPanel(
          message: describeErrorMessage(message),
          onRetry: () => _startEngine(playback),
        ),
      );

      setState(() {
        _videoController = controller;
        _chewieController = chewie;
      });

      // Provider-advertised subtitles: enable the English track (or the
      // first one) automatically so CC is useful out of the box.
      if (playback.subtitleTracks.isNotEmpty) {
        final SubtitleTrackOption preferred = playback.subtitleTracks
            .firstWhere(
              (SubtitleTrackOption track) => track.language == 'en',
              orElse: () => playback.subtitleTracks.first,
            );
        unawaited(_applySubtitleTrack(preferred, chewie));
      }

      // Phase 8: periodic throttled checkpoints while the engine lives.
      _recorder ??= ref.read(watchProgressRecorderProvider);
      _progressTimer?.cancel();
      _progressTimer = Timer.periodic(
        const Duration(seconds: 15),
        _recordTick,
      );
    } on TimeoutException {
      // The 5-second load watchdog: surface a retryable error instead of
      // the infinite "Loading stream…" spinner, and release the engine.
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      setState(() {
        _initError = 'Source Offline — Try Next Source. Loading the '
            'stream timed out; check the connection and retry.';
        _videoController = null;
        _chewieController = null;
      });
      await controller.dispose();
    } on Object catch (error) {
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      setState(() {
        _initError = describeError(error);
        _videoController = null;
        _chewieController = null;
      });
      await controller.dispose();
    }
  }

  /// String-safe shortening for messages that may already be short.
  static String describeErrorMessage(String message) {
    if (message.length <= 220) {
      return message;
    }
    return '${message.substring(0, 220)}…';
  }

  void _retryResolved() {
    _disposeEngine();
    setState(() {
      _initError = null;
      _playbackSourceId = null;
    });
    ref.invalidate(playbackInfoProvider(_key));
    ref.invalidate(videoSourcesProvider(_key));
  }

  /// Next episode id in the same season, or null when this is the last one.
  ///
  /// Works for BOTH database titles and external series: [allEpisodesProvider]
  /// resolves the full episode list (all seasons) for DB rows and the
  /// upstream episode tree for external sources.
  String? _nextEpisodeId() {
    final List<Episode>? episodes =
        ref.read(allEpisodesProvider(widget.titleId)).value;
    if (episodes == null || episodes.isEmpty) return null;
    final int index = episodes.indexWhere((e) => e.id == widget.episodeId);
    if (index < 0 || index + 1 >= episodes.length) return null;
    final Episode current = episodes[index];
    for (int i = index + 1; i < episodes.length; i++) {
      if (episodes[i].seasonId == current.seasonId) return episodes[i].id;
    }
    return null;
  }

  Widget _buildPlaybackArea(ResolvedVideoSource playback) {
    final ChewieController? chewie = _chewieController;
    final VideoPlayerController? videoController = _videoController;

    if (_embedOnly) {
      return _EngineMessagePanel(
        icon: Icons.web_outlined,
        title: 'Embed stream detected',
        message:
            'This source is a hosted page and plays through the web view '
            'surface arriving with the hosting phase. HLS and MP4 sources '
            'play directly in this build.',
      );
    }

    if (_initError != null) {
      return _EngineErrorPanel(
        message: _initError!,
        onRetry: () => _startEngine(playback),
      );
    }

    if (chewie == null || videoController == null) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(strokeWidth: 3),
          SizedBox(height: StreamXSpacing.sm),
          Text(
            'Loading stream…',
            style: StreamXTypography.labelMedium,
          ),
        ],
      );
    }

    // Chewie provides Play/Pause, the seek bar, fullscreen toggle and the
    // buffering indicator on top of the platform decoder. The StreamX
    // motion layer adds fading controls, skip ripple and a morphing
    // play/pause button. Next-episode auto-advance is handled by the engine
    // completion listener — no buttons.
    return PlayerMotionOverlay(
      controller: videoController,
      child: Chewie(controller: chewie),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool backendReady = ref.watch(backendReadyProvider);
    final bool canPlay = backendReady || _isExternal;
    final AsyncValue<ContentItem?> title =
        ref.watch(contentDetailProvider(widget.titleId));

    if (canPlay) {
      ref.listen(playbackInfoProvider(_key),
          (Object? _, AsyncValue<ResolvedVideoSource> next) {
        next.whenData(_onResolved);
      });
    }

    // Official Hindi-dub episodes are licensed YouTube uploads. Redirect to
    // the dedicated in-app YouTube player instead of feeding the ID into the
    // generic HLS engine (which falls back to a test stream).
    if (canPlay) {
      final List<VideoSource> sources =
          ref.watch(videoSourcesProvider(_key)).value ?? const <VideoSource>[];
      for (final VideoSource source in sources) {
        if (source.provider == 'youtube' && source.providerReference.isNotEmpty) {
          final String videoId = source.providerReference;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.go('/youtube/$videoId');
          });
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
      }
    }

    final String? titleName = title.value?.title;
    final String heading = titleName ?? 'Playback · ${widget.titleId}';

    // One error owner: a resolution failure replaces the whole body so the
    // source-list panel below cannot render a second error next to it.
    final AsyncValue<ResolvedVideoSource> initialPlayback =
        ref.watch(playbackInfoProvider(_key));
    if (canPlay && initialPlayback.hasError) {
      if (initialPlayback.error is VipRequiredException) {
        return _PlayerScaffold(
          heading: heading,
          body: _VipRequiredPanel(
            subtitle: 'This title needs active VIP access. '
                'Unlock it in the VIP tab, then come back to watch.',
          ),
        );
      }
      return _PlayerScaffold(
        heading: heading,
        body: ErrorView(
          title: 'Source Offline',
          subtitle: 'Try Next Source — this stream provider did not '
              'respond. Check the connection and retry.',
          onRetry: _retryResolved,
        ),
      );
    }

    return _PlayerScaffold(
      heading: heading,
      body: !canPlay
          ? _BackendOffPanel()
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
                children: [
                  Builder(
                    builder: (_) {
                      final AsyncValue<ResolvedVideoSource> playback =
                          ref.watch(playbackInfoProvider(_key));

                      // Only show full loading when there's no active engine
                      final bool hasActiveEngine =
                          _chewieController != null || _initError != null || _embedOnly;
                      if (playback.isLoading && playback.value == null && !hasActiveEngine) {
                        return const Padding(
                          padding: EdgeInsets.all(StreamXSpacing.lg),
                          child: LoadingView(title: 'Resolving source'),
                        );
                      }
                      final ResolvedVideoSource? resolved = playback.value;
                      if (resolved == null) {
                        return const Padding(
                          padding: EdgeInsets.all(StreamXSpacing.lg),
                          child: LoadingView(),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Container(
                              decoration: const BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(StreamXRadius.card),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _buildPlaybackArea(resolved),
                            ),
                          ),
                          const SizedBox(height: StreamXSpacing.sm),
                          Wrap(
                            spacing: StreamXSpacing.xs,
                            runSpacing: StreamXSpacing.xs,
                            children: [
                              StreamXBadge(
                                text: resolved.streamType.label,
                              ),
                              if (hasPlaybackDetail(resolved.quality))
                                StreamXBadge(text: resolved.quality),
                              if (hasPlaybackDetail(resolved.language))
                                StreamXBadge(text: resolved.language),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: StreamXSpacing.md),
                  StreamXCard(
                    child: InkWell(
                      borderRadius: const BorderRadius.all(
                        Radius.circular(StreamXRadius.md),
                      ),
                      onTap: _pickSleepTimer,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.bedtime_rounded,
                            color: StreamXColors.primaryBright,
                          ),
                          const SizedBox(width: StreamXSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sleep Timer',
                                  style: StreamXTypography.titleMedium
                                      .copyWith(
                                    color: StreamXColors.onSurface,
                                  ),
                                ),
                                Text(
                                  _sleepEndsAt == null
                                      ? 'Off — tap to set an auto-pause timer'
                                      : 'Pauses playback at '
                                          '${_sleepEndsAt!.hour.toString().padLeft(2, '0')}:${_sleepEndsAt!.minute.toString().padLeft(2, '0')}',
                                  style: StreamXTypography.bodySmall.copyWith(
                                    color: StreamXColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: StreamXSpacing.md),
                  StreamXCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Playback Streams',
                                style: StreamXTypography.titleMedium.copyWith(
                                  color: StreamXColors.onSurface,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Subtitles (CC)',
                              icon: const Icon(
                                Icons.closed_caption_rounded,
                                color: StreamXColors.primaryBright,
                              ),
                              onPressed: _showSubtitleSheet,
                            ),
                          ],
                        ),
                        const SizedBox(height: StreamXSpacing.sm),
                        Builder(
                          builder: (_) {
                            final AsyncValue<List<VideoSource>> sources =
                                ref.watch(videoSourcesProvider(_key));
                            if (sources.hasError) {
                              // VIP-locked titles carry NO source rows to
                              // a non-VIP caller — the server filtered them
                              // out. Never expose stream infrastructure.
                              final bool vipLocked =
                                  sources.error is VipRequiredException;
                              return Text(
                                vipLocked
                                    ? 'This title is VIP-locked — unlock '
                                        'it to see its streams.'
                                    : 'Could not load the source list.',
                                style: StreamXTypography.bodySmall.copyWith(
                                  color: StreamXColors.textMuted,
                                ),
                              );
                            }
                            final List<VideoSource> sourceList =
                                sources.value ?? const <VideoSource>[];
                            final String? selectedId =
                                ref.watch(selectedSourceIdProvider(_key));
                            final List<String> qualities = qualitiesFor(
                              sourceList,
                              selectedSourceId: selectedId,
                            );
                            final List<AudioTrackOption> languages =
                                _lastResolved?.audioTracks ??
                                    const <AudioTrackOption>[];
                            final String? selectedLanguage =
                                ref.watch(selectedLanguageProvider(_key));
                            final String activeLanguageTag = selectedLanguage ??
                                (_lastResolved?.languageTag ?? '');
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Catalog rows: offer ONLY qualities the
                                // provider actually carries for this
                                // language (no phantom 480p/720p chips).
                                if (!_isExternal && qualities.length > 1) ...[
                                  Wrap(
                                    spacing: StreamXSpacing.xs,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('Auto'),
                                        selected: ref.watch(
                                                selectedQualityProvider(_key)) ==
                                            'Auto',
                                        onSelected: (_) => ref
                                            .read(selectedQualityProvider(_key)
                                                .notifier)
                                            .state = 'Auto',
                                      ),
                                      for (final String quality in qualities)
                                        ChoiceChip(
                                          label: Text(quality),
                                          selected: ref.watch(
                                                  selectedQualityProvider(
                                                      _key)) ==
                                              quality,
                                          onSelected: (_) => ref
                                              .read(selectedQualityProvider(
                                                      _key)
                                                  .notifier)
                                              .state = quality,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: StreamXSpacing.sm),
                                ],
                                // Aggregator rows: one row serves several
                                // audio tracks — switch language directly.
                                if (_isExternal && languages.isNotEmpty) ...[
                                  Wrap(
                                    spacing: StreamXSpacing.xs,
                                    children: [
                                      for (final AudioTrackOption language
                                          in languages)
                                        ChoiceChip(
                                          label: Text(language.label),
                                          selected: language.language ==
                                              activeLanguageTag,
                                          onSelected: (_) => ref
                                              .read(selectedLanguageProvider(
                                                      _key)
                                                  .notifier)
                                              .state = language.language,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: StreamXSpacing.sm),
                                ],
                                // Catalog rows enumerate languages as real
                                // rows, so the badge row is their switcher.
                                // Aggregator rows use the language chips above
                                // instead of a meaningless "Auto · auto" badge.
                                if (!_isExternal)
                                  SourceBadgeRow(
                                    sources: sourceList,
                                    selectedSourceId: selectedId,
                                    onSourceSelected: (VideoSource source) {
                                      // Language-tag tap → the playback
                                      // provider re-resolves THIS row
                                      // instantly and the engine swaps over
                                      // (no screen restart).
                                      ref
                                          .read(selectedSourceIdProvider(_key)
                                              .notifier)
                                          .state = source.id;
                                    },
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: StreamXSpacing.md),
                        Text(
                          'Links resolve through the provider-neutral '
                          'abstraction every time this screen opens — the '
                          'app never stores or displays raw URLs.',
                          style: StreamXTypography.bodySmall.copyWith(
                            color: StreamXColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: StreamXSpacing.md),
                  StreamXCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About this title',
                          style: StreamXTypography.titleMedium.copyWith(
                            color: StreamXColors.onSurface,
                          ),
                        ),
                        const SizedBox(height: StreamXSpacing.sm),
                        Text(
                          titleName ??
                              'Title details load with the details screen.',
                          style: StreamXTypography.bodyMedium.copyWith(
                            color: StreamXColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: StreamXSpacing.md),
                        StreamXSecondaryButton(
                          label: 'Back to details',
                          expand: true,
                          onPressed: () => context.push(
                            StreamXRouter.detailsRoute(widget.titleId),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: StreamXSpacing.lg),
                ],
              ),
            ),
    );
  }
}

/// Playback failure inside the engine (network, decode, hostile URL).
class _EngineErrorPanel extends StatelessWidget {
  const _EngineErrorPanel({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(StreamXSpacing.md),
      color: StreamXColors.surface,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 36,
            color: StreamXColors.error,
          ),
          const SizedBox(height: StreamXSpacing.sm),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          StreamXSecondaryButton(
            label: 'Retry',
            icon: Icons.refresh_rounded,
            height: 40,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

/// Engine state that is not a failure but not playable either (embed page
/// until the web surface phase).
class _EngineMessagePanel extends StatelessWidget {
  const _EngineMessagePanel({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(StreamXSpacing.md),
      color: StreamXColors.surface,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: StreamXColors.primaryBright),
          const SizedBox(height: StreamXSpacing.sm),
          Text(
            title,
            style: StreamXTypography.titleSmall.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackendOffPanel extends StatelessWidget {
  const _BackendOffPanel();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
        child: StreamXCard(
          padding: const EdgeInsets.all(StreamXSpacing.md),
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                color: StreamXColors.primaryBright,
                size: 20,
              ),
              const SizedBox(width: StreamXSpacing.sm),
              Expanded(
                child: Text(
                  'Backend not configured: add SUPABASE_URL and '
                  'SUPABASE_ANON_KEY to .env to load playback sources.',
                  style: StreamXTypography.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phase 12: server-side VIP refusal (VipRequiredException) renders
/// this upgrade state instead of a generic playback error — playback is
/// blocked and the user is routed to the VIP/Redemption tab. It NEVER
/// mentions stream URLs or hosts.
class _VipRequiredPanel extends StatelessWidget {
  const _VipRequiredPanel({required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return StreamXCard(
      padding: const EdgeInsets.all(StreamXSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            Icons.workspace_premium_outlined,
            size: 40,
            color: StreamXColors.primaryBright,
          ),
          const SizedBox(height: StreamXSpacing.sm),
          Text(
            'VIP Required',
            textAlign: TextAlign.center,
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.textMuted,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          StreamXPrimaryButton(
            label: 'Unlock VIP',
            icon: Icons.workspace_premium_outlined,
            onPressed: () => context.go(StreamXRouter.premium),
          ),
        ],
      ),
    );
  }
}

class _PlayerScaffold extends StatelessWidget {
  const _PlayerScaffold({required this.body, required this.heading});

  final Widget body;
  final String heading;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          heading,
          style: StreamXTypography.titleMedium.copyWith(
            color: StreamXColors.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: body,
    );
  }
}
