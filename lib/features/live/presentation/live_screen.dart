import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../community/application/community_providers.dart';
import '../../community/domain/community_models.dart';

class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  VideoPlayerController? _controller;
  String? _activeId;
  String? _error;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _play(LiveChannel channel) async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(channel.streamUrl));
    setState(() => _error = null);
    try {
      await controller.initialize().timeout(const Duration(seconds: 10));
      await _controller?.dispose();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _activeId = channel.id;
      });
      await controller.play();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _error = 'Live stream unavailable right now.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final channels = ref.watch(liveChannelsProvider);
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(title: const Text('Live')),
      body: SafeArea(
        child: channels.when(
          loading: () => const LoadingView(title: 'Loading live channels'),
          error: (_, _) => const EmptyView(
            icon: Icons.live_tv_outlined,
            title: 'Live channels unavailable',
            subtitle: 'Admin-added HLS channels will appear here.',
          ),
          data: (items) => ListView(
            padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
            children: [
              if (_controller != null && _controller!.value.isInitialized)
                AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: VideoPlayer(_controller!),
                )
              else
                const StreamXCard(
                  child: SizedBox(
                    height: 190,
                    child: Center(child: Icon(Icons.live_tv, size: 56)),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: StreamXSpacing.sm),
                Text(_error!, style: StreamXTypography.bodySmall.copyWith(color: StreamXColors.error)),
              ],
              const SizedBox(height: StreamXSpacing.md),
              for (final channel in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: StreamXSpacing.sm),
                  child: ListTile(
                    tileColor: StreamXColors.surface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(StreamXRadius.md)),
                    leading: const Icon(Icons.circle, color: Colors.red, size: 12),
                    title: Text(channel.name),
                    subtitle: Text(channel.channelGroup),
                    trailing: Icon(_activeId == channel.id ? Icons.pause_circle : Icons.play_circle),
                    onTap: () => _play(channel),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
