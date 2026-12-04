import 'dart:async';

import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../app/theme/streamx_typography.dart';

/// In-app YouTube player for the official (licensed) uploads.
///
/// youtube_player_flutter 10 wraps youtube_player_iframe 6: the
/// controller is created via `YoutubePlayerController.fromVideoId` and
/// is owned (and disposed) by this StatefulWidget so a hot back/forward
/// navigation never leaks a webview.
class YouTubePlayerScreen extends StatefulWidget {
  const YouTubePlayerScreen({super.key, required this.videoId});

  final String videoId;

  @override
  State<YouTubePlayerScreen> createState() => _YouTubePlayerScreenState();
}

class _YouTubePlayerScreenState extends State<YouTubePlayerScreen> {
  late final YoutubePlayerController _controller =
      YoutubePlayerController.fromVideoId(
    videoId: widget.videoId,
    params: const YoutubePlayerParams(
      enableCaption: true,
      showControls: true,
      showFullscreenButton: true,
      strictRelatedVideos: true,
    ),
    autoPlay: true,
  );

  @override
  void dispose() {
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Official Stream',
          style: StreamXTypography.titleMedium.copyWith(color: Colors.white),
        ),
      ),
      body: Column(
        children: [
          YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
          Expanded(
            child: Center(
              child: Text(
                'Licensed upload · playback and captions are served by '
                "YouTube with the rights-holder's own ads.",
                textAlign: TextAlign.center,
                style: StreamXTypography.bodySmall.copyWith(
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
