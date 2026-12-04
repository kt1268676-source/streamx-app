import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../core/providers/backend_providers.dart';
import '../core/widgets/state_views.dart';
import '../models/watch_history_item.dart';
import '../features/home/application/home_providers.dart';
import '../features/profile/application/watch_history_providers.dart';
import 'continue_watching_card.dart';

/// Home "Continue Watching" rail: horizontal resume cards, full
/// loading/error/empty coverage. Rendered only when the backend is
/// ready (the setup banner explains the offline state otherwise).
class ContinueWatchingRow extends ConsumerWidget {
  const ContinueWatchingRow({super.key, this.title = 'Continue Watching'});

  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool backendReady = ref.watch(backendReadyProvider);
    if (!backendReady) {
      return const SizedBox.shrink();
    }

    final AsyncValue<List<WatchHistoryItem>> rail =
        ref.watch(continueWatchingProvider);

    Widget body;
    if (rail.isLoading && rail.value == null) {
      body = const LoadingView(title: 'Loading resume points');
    } else if (rail.hasError) {
      body = ErrorView(
        title: 'Could not load resume points',
        subtitle: describeError(rail.error),
        onRetry: () => ref.invalidate(continueWatchingProvider),
      );
    } else {
      final List<WatchHistoryItem> items =
          rail.value ?? const <WatchHistoryItem>[];
      if (items.isEmpty) {
        body = const EmptyView(
          icon: Icons.history_rounded,
          title: 'Nothing to resume yet',
          subtitle: 'Start watching and your progress appears here.',
        );
      } else {
        body = ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: StreamXSpacing.screenMargin,
          ),
          itemCount: items.length,
          separatorBuilder: (_, _) =>
              const SizedBox(width: StreamXSpacing.sm),
          itemBuilder: (_, int index) => SizedBox(
            width: 180,
            child: ContinueWatchingCard(item: items[index], width: 180),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StreamXSpacing.screenMargin,
          ),
          child: Text(
            title,
            style: StreamXTypography.headlineSmall.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ),
        const SizedBox(height: StreamXSpacing.sm),
        SizedBox(height: 178, child: body),
      ],
    );
  }
}

/// Vertical recent-history list for the profile screen (completed
/// entries included, resumable from their last checkpoint). V4.3:
/// per-item delete (trash) + "Clear All" with a confirmation dialog.
class WatchHistoryList extends ConsumerWidget {
  const WatchHistoryList({super.key, this.title = 'Watch History'});

  final String title;

  void _refresh(WidgetRef ref) {
    ref.invalidate(watchHistoryProvider);
    ref.invalidate(continueWatchingProvider);
  }

  Future<void> _deleteItem(
    BuildContext context,
    WidgetRef ref,
    WatchHistoryItem item,
  ) async {
    await ref
        .read(watchHistoryRepositoryProvider)
        .deleteProgress(item.contentId, episodeId: item.episodeId);
    _refresh(ref);
  }

  Future<void> _confirmClearAll(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: StreamXColors.surfaceHigh,
        title: const Text('Clear all history?'),
        content: const Text(
          'Every resume point and completed entry will be removed. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(watchHistoryRepositoryProvider).deleteAllProgress();
    _refresh(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool backendReady = ref.watch(backendReadyProvider);
    if (!backendReady) {
      return const SizedBox.shrink();
    }

    final AsyncValue<List<WatchHistoryItem>> history =
        ref.watch(watchHistoryProvider);

    Widget body;
    if (history.isLoading && history.value == null) {
      body = const LoadingView(title: 'Loading history');
    } else if (history.hasError) {
      body = ErrorView(
        title: 'Could not load history',
        subtitle: describeError(history.error),
        onRetry: () => ref.invalidate(watchHistoryProvider),
      );
    } else {
      final List<WatchHistoryItem> items =
          history.value ?? const <WatchHistoryItem>[];
      if (items.isEmpty) {
        body = const EmptyView(
          icon: Icons.history_rounded,
          title: 'Nothing here yet',
          subtitle:
              'Every title and episode you watch will appear here with '
              'resume points.',
        );
      } else {
        body = Column(
          children: [
            for (final WatchHistoryItem item in items) ...[
              Stack(
                children: [
                  ContinueWatchingCard(item: item, thumbHeight: 140),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _deleteItem(context, ref, item),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: StreamXSpacing.sm),
            ],
          ],
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StreamXSpacing.screenMargin,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: StreamXTypography.headlineSmall.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
              ),
              if (history.value?.isNotEmpty ?? false)
                TextButton.icon(
                  onPressed: () => _confirmClearAll(context, ref),
                  icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                  label: const Text('Clear All'),
                ),
            ],
          ),
        ),
        const SizedBox(height: StreamXSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StreamXSpacing.screenMargin,
          ),
          child: body,
        ),
      ],
    );
  }
}
