import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/state_views.dart';
import '../application/youtube_providers.dart';

/// "Official Streams" hub — the current legal uploads from licensed
/// channels (Muse Asia / Ani-One). Always fresh via the edge function.
class OfficialStreamsScreen extends ConsumerWidget {
  const OfficialStreamsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streams = ref.watch(officialStreamsProvider);

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          'Official Streams',
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: streams.when(
          loading: () => const LoadingView(title: 'Loading official uploads'),
          error: (_, _) => ErrorView(
            title: 'Could not load official streams',
            subtitle: 'The feed may be rate-limited — retry in a moment.',
            onRetry: () => ref.invalidate(officialStreamsProvider),
          ),
          data: (List<OfficialStream> items) {
            if (items.isEmpty) {
              return const EmptyView(
                icon: Icons.smart_display_rounded,
                title: 'No official uploads right now',
                subtitle: 'Licensed channels post here continuously.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: StreamXSpacing.md),
              itemBuilder: (_, int index) {
                final OfficialStream stream = items[index];
                return Card(
                  color: StreamXColors.surface,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push(
                      '/youtube/${stream.videoId}',
                    ),
                    child: Row(
                      children: [
                        Image.network(
                          'https://img.youtube.com/vi/${stream.videoId}/mqdefault.jpg',
                          width: 140,
                          height: 80,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => SizedBox(
                            width: 140,
                            height: 80,
                            child: Container(
                              color: StreamXColors.surfaceContainerHigh,
                              child: const Icon(Icons.smart_display_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: StreamXSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                stream.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: StreamXTypography.titleSmall.copyWith(
                                  color: StreamXColors.onSurface,
                                ),
                              ),
                              const SizedBox(height: StreamXSpacing.xs),
                              Text(
                                stream.channel,
                                style: StreamXTypography.labelSmall.copyWith(
                                  color: StreamXColors.primaryBright,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.all(StreamXSpacing.md),
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            color: StreamXColors.primaryBright,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
