import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../models/category.dart';
import '../../../models/content_item.dart';
import '../../../models/episode.dart';
import '../../../models/season.dart';
import '../../../models/video_source.dart';
import '../application/admin_providers.dart';
import '../application/admin_repository.dart';
import 'admin_screen.dart';
import 'admin_scaffold.dart';

/// Per-title management: genre mapping, seasons/episodes (anime), and
/// provider-neutral video sources. All mutations are typed repository
/// calls — the SERVER (RLS 002 + 008) refuses non-admins. No form here
/// hand-executes SQL, and none stores raw stream URLs.
class TitleManagerScreen extends ConsumerWidget {
  const TitleManagerScreen({super.key, required this.contentId});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SecuredScaffold scaffold = SecuredScaffold(
      title: 'Manage Title',
      onBack: () => Navigator.of(context).maybePop(),
    );

    // SECURITY (SA-014): authorize BEFORE reading admin-scoped data.
    final Widget? guard = adminRouteGuard(
      context,
      ref,
      (Widget child) => scaffold.body(child),
    );
    if (guard != null) return guard;

    final AsyncValue<ContentItem> title =
        ref.watch(adminTitleProvider(contentId));

    if (title.isLoading) {
      return scaffold.body(const LoadingView(title: 'Loading title'));
    }
    if (title.hasError) {
      return scaffold.body(
        ErrorView(
          title: 'Could not load the title',
          subtitle: describeError(title.error),
          onRetry: () => ref.invalidate(adminTitleProvider(contentId)),
        ),
      );
    }
    final ContentItem? value = title.value;
    if (value == null) {
      return scaffold.body(
        const ErrorView(
          title: 'Title not found',
          subtitle: 'It may have been deleted by another session.',
        ),
      );
    }
    return scaffold.body(_ManagerBody(title: value));
  }
}

class _ManagerBody extends ConsumerWidget {
  const _ManagerBody({required this.title});

  final ContentItem title;

  void _refresh(WidgetRef ref) {
    ref.invalidate(adminTitleProvider(title.id));
    ref.invalidate(adminSeasonsProvider(title.id));
    ref.invalidate(adminEpisodesProvider(title.id));
    ref.invalidate(adminSourcesProvider(title.id));
    ref.invalidate(adminContentCategoryIdsProvider(title.id));
    ref.invalidate(adminStatsProvider);
    ref.invalidate(adminCatalogProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isAnime = title.type == ContentType.anime;

    return RefreshIndicator(
      backgroundColor: StreamXColors.surfaceHigh,
      color: StreamXColors.primaryBright,
      onRefresh: () async => _refresh(ref),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
        children: [
          _TitleHeader(title: title),
          const SizedBox(height: StreamXSpacing.lg),
          _CategoriesSection(
            title: title,
            onDone: () => _refresh(ref),
          ),
          const SizedBox(height: StreamXSpacing.lg),
          if (isAnime) ...[
            _SeasonsSection(
              title: title,
              onDone: () => _refresh(ref),
            ),
            const SizedBox(height: StreamXSpacing.lg),
          ] else
            Text(
              'Movies skip seasons — attach playback targets directly '
              'below.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          const SizedBox(height: StreamXSpacing.lg),
          _SourcesSection(
            title: title,
            onDone: () => _refresh(ref),
          ),
          const SizedBox(height: StreamXSpacing.xl),
        ],
      ),
    );
  }
}

class _TitleHeader extends StatelessWidget {
  const _TitleHeader({required this.title});

  final ContentItem title;

  @override
  Widget build(BuildContext context) {
    return StreamXCard(
      padding: const EdgeInsets.all(StreamXSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.title,
            style: StreamXTypography.headlineSmall.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Wrap(
            spacing: StreamXSpacing.xs,
            runSpacing: StreamXSpacing.xs,
            children: <Widget>[
              StreamXBadge(text: title.type.name.toUpperCase()),
              StreamXBadge(
                text: title.status == ContentStatus.published
                    ? 'LIVE'
                    : 'DRAFT',
                style: title.status == ContentStatus.published
                    ? StreamXBadgeStyle.cyan
                    : StreamXBadgeStyle.violet,
              ),
              if (title.isVip)
                const StreamXBadge(
                  text: 'VIP',
                  style: StreamXBadgeStyle.violet,
                ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.sm),
          StreamXSecondaryButton(
            label: 'Edit Title',
            icon: Icons.edit_outlined,
            height: 44,
            onPressed: () =>
                context.go(StreamXRouter.adminEditorRoute(title.id)),
          ),
        ],
      ),
    );
  }
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    required this.actionLabel,
    this.onAction,
  });

  final String label;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: StreamXTypography.headlineSmall.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ),
        StreamXSecondaryButton(
          label: actionLabel,
          icon: Icons.add_rounded,
          height: 40,
          onPressed: onAction,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// Genres / categories mapping
// ---------------------------------------------------------------------

class _CategoriesSection extends ConsumerWidget {
  const _CategoriesSection({required this.title, required this.onDone});

  final ContentItem title;
  final VoidCallback onDone;

  String _nameFor(WidgetRef ref, String id) {
    final List<Category>? all = ref.watch(adminCategoriesProvider).value;
    for (final Category category in all ?? const <Category>[]) {
      if (category.id == id) return category.name;
    }
    return '…';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<String>> attached =
        ref.watch(adminContentCategoryIdsProvider(title.id));
    final List<String>? attachedIds = attached.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          label: 'Genres',
          actionLabel: 'Edit Mapping',
          onAction: attachedIds != null
              ? () => _editMapping(context, ref, attachedIds)
              : null,
        ),
        const SizedBox(height: StreamXSpacing.sm),
        if (attached.isLoading && attachedIds == null)
          const LoadingView()
        else if (attached.hasError && attachedIds == null)
          StreamXCard(
            child: Text(
              'Genre mapping unavailable — ${describeError(attached.error)}',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          )
        else if (attachedIds == null || attachedIds.isEmpty)
          StreamXCard(
            child: Text(
              'No genres mapped yet.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          )
        else
          Wrap(
            spacing: StreamXSpacing.xs,
            runSpacing: StreamXSpacing.xs,
            children: <Widget>[
              for (final String id in attachedIds)
                StreamXFilterChip(label: _nameFor(ref, id), selected: false),
            ],
          ),
      ],
    );
  }

  Future<void> _editMapping(
    BuildContext context,
    WidgetRef ref,
    List<String> attachedIds,
  ) async {
    final List<Category> all =
        ref.read(adminCategoriesProvider).value ?? const <Category>[];
    if (all.isEmpty) {
      _snack(context, 'No genres defined yet — add one on the dashboard.');
      return;
    }

    final Map<String, bool> checked = <String, bool>{
      for (final Category category in all) category.id: false,
      for (final String id in attachedIds) id: true,
    };

    final List<String>? selection = await showModalBottomSheet<List<String>>(
      context: context,
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext sheetContext, StateSetter setSheetState) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              StreamXSpacing.lg,
              StreamXSpacing.sm,
              StreamXSpacing.lg,
              StreamXSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Genres for "${title.title}"',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
                const SizedBox(height: StreamXSpacing.xs),
                Text(
                  'Saving replaces the previous mapping.',
                  style: StreamXTypography.bodySmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                ),
                const SizedBox(height: StreamXSpacing.sm),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: <Widget>[
                        for (final Category category in all)
                          CheckboxListTile(
                            value: checked[category.id],
                            onChanged: (bool? now) => setSheetState(
                              () => checked[category.id] = now == true,
                            ),
                            title: Text(
                              category.name,
                              style: StreamXTypography.bodyMedium.copyWith(
                                color: StreamXColors.onSurface,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: StreamXSpacing.sm),
                StreamXPrimaryButton(
                  label: 'Save Mapping',
                  expand: true,
                  onPressed: () => Navigator.of(sheetContext).pop(
                    <String>[
                      for (final Category category in all)
                        if (checked[category.id] == true) category.id,
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (selection == null) return;

    try {
      await ref.read(adminRepositoryProvider).setCategoriesForContent(
            contentId: title.id,
            categoryIds: selection,
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

// ---------------------------------------------------------------------
// Seasons + episodes (anime only)
// ---------------------------------------------------------------------

class _SeasonsSection extends ConsumerWidget {
  const _SeasonsSection({required this.title, required this.onDone});

  final ContentItem title;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Season>> seasons =
        ref.watch(adminSeasonsProvider(title.id));
    final List<Season>? seasonList = seasons.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          label: 'Seasons',
          actionLabel: 'Add Season',
          onAction: () => _createSeason(context, ref),
        ),
        const SizedBox(height: StreamXSpacing.sm),
        if (seasons.isLoading && seasonList == null)
          const LoadingView()
        else if (seasons.hasError && seasonList == null)
          StreamXCard(
            child: Text(
              'Seasons unavailable — ${describeError(seasons.error)}',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          )
        else if (seasonList == null || seasonList.isEmpty)
          StreamXCard(
            child: Text(
              'No seasons yet — add Season 1 to attach episodes.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          )
        else
          Column(
            children: <Widget>[
              for (final Season season in seasonList)
                _SeasonRow(
                  title: title,
                  season: season,
                  onDone: onDone,
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _createSeason(BuildContext context, WidgetRef ref) async {
    final String nextNumber =
        '${(ref.read(adminSeasonsProvider(title.id)).value?.length ?? 0) + 1}';
    final TextEditingController number =
        TextEditingController(text: nextNumber);
    final TextEditingController label = TextEditingController();
    final TextEditingController poster = TextEditingController();

    final bool? created = await _showFormSheet<bool>(
      context,
      title: 'New Season',
      fields: <Widget>[
        _DialogTextField(
          controller: number,
          label: 'Season number',
          hint: '1',
          keyboardType: TextInputType.number,
        ),
        _DialogTextField(
          controller: label,
          label: 'Season title (optional)',
          hint: 'The Omega Arc',
        ),
        _DialogTextField(
          controller: poster,
          label: 'Season poster URL (optional)',
          hint: 'https://...',
        ),
      ],
      confirmLabel: 'Create Season',
      onConfirm: () {
        final int? parsed = int.tryParse(number.text.trim());
        if (parsed == null || parsed < 1) {
          _snack(context, 'Season number must be 1 or greater.');
          return false;
        }
        return true;
      },
    );
    if (created != true) return;

    try {
      await ref.read(adminRepositoryProvider).createSeason(
            contentId: title.id,
            seasonNumber: int.parse(number.text.trim()),
            title: _blankToNull(label.text),
            posterUrl: _blankToNull(poster.text),
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

class _SeasonRow extends ConsumerWidget {
  const _SeasonRow({
    required this.title,
    required this.season,
    required this.onDone,
  });

  final ContentItem title;
  final Season season;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Episode>> episodes =
        ref.watch(adminEpisodesProvider(title.id));
    final List<Episode> seasonEpisodes =
        (episodes.value ?? const <Episode>[])
            .where((Episode e) => e.seasonId == season.id)
            .toList(growable: false);

    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.sm),
      child: StreamXCard(
        padding: const EdgeInsets.all(StreamXSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Season ${season.seasonNumber}',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
                const SizedBox(width: StreamXSpacing.sm),
                StreamXBadge(
                  text: 'EP ${seasonEpisodes.length}',
                  style: StreamXBadgeStyle.cyan,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _editSeason(context, ref),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: StreamXColors.error,
                  ),
                  onPressed: () => _delete(context, ref),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Delete'),
                ),
              ],
            ),
            const SizedBox(height: StreamXSpacing.xs),
            StreamXSecondaryButton(
              label: 'Add Episode',
              icon: Icons.add_rounded,
              height: 40,
              onPressed: () => _addEpisode(context, ref),
            ),
            for (final Episode episode in seasonEpisodes)
              _EpisodeRow(
                titleId: title.id,
                seasonLabel: 'Season ${season.seasonNumber}',
                episode: episode,
                onDone: onDone,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editSeason(BuildContext context, WidgetRef ref) async {
    final TextEditingController label =
        TextEditingController(text: season.title ?? '');
    final TextEditingController poster =
        TextEditingController(text: season.posterUrl ?? '');

    final bool? saved = await _showFormSheet<bool>(
      context,
      title: 'Season ${season.seasonNumber}',
      fields: <Widget>[
        _DialogTextField(controller: label, label: 'Season title', hint: '—'),
        _DialogTextField(controller: poster, label: 'Poster URL', hint: 'https://...'),
      ],
      confirmLabel: 'Save Season',
      onConfirm: () => true,
    );
    if (saved != true) return;

    try {
      await ref.read(adminRepositoryProvider).updateSeason(
            seasonId: season.id,
            title: label.text.trim(),
            posterUrl: _blankToNull(poster.text),
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('Delete Season ${season.seasonNumber}?'),
        content: const Text(
          'Its episodes and their playback references are removed too.',
        ),
        actions: <TextButton>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(adminRepositoryProvider).deleteSeason(season.id);
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }

  Future<void> _addEpisode(BuildContext context, WidgetRef ref) async {
    final bool? created = await _EpisodeDialog.show(
      context,
      titleId: title.id,
      season: season,
      existing: null,
    );
    if (created != true) return;

    try {
      await ref.read(adminRepositoryProvider).createEpisode(
            contentId: title.id,
            seasonId: season.id,
            episodeNumber: _EpisodeDialog.lastNumber!,
            title: _EpisodeDialog.lastTitle!,
            thumbnailUrl: _EpisodeDialog.lastThumbnail,
            durationSeconds: _EpisodeDialog.lastDurationSeconds,
            introEndSeconds: _EpisodeDialog.lastIntroEndSeconds,
            published: _EpisodeDialog.lastPublished,
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

class _EpisodeRow extends ConsumerWidget {
  const _EpisodeRow({
    required this.titleId,
    required this.seasonLabel,
    required this.episode,
    required this.onDone,
  });

  final String titleId;
  final String seasonLabel;
  final Episode episode;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(top: StreamXSpacing.sm),
      child: Row(
        children: [
          Text(
            'EP ${episode.episodeNumber}',
            style: StreamXTypography.labelLarge.copyWith(
              color: StreamXColors.primaryBright,
            ),
          ),
          const SizedBox(width: StreamXSpacing.sm),
          Expanded(
            child: Text(
              episode.title,
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            onPressed: () => _edit(context, ref),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit'),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: StreamXColors.error,
            ),
            onPressed: () => _delete(context, ref),
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final bool? saved = await _EpisodeDialog.show(
      context,
      titleId: titleId,
      season: null,
      existing: episode,
    );
    if (saved != true) return;

    try {
      await ref.read(adminRepositoryProvider).updateEpisode(
            episodeId: episode.id,
            title: _EpisodeDialog.lastTitle!,
            thumbnailUrl: _EpisodeDialog.lastThumbnail,
            durationSeconds: _EpisodeDialog.lastDurationSeconds,
            introEndSeconds: _EpisodeDialog.lastIntroEndSeconds,
            published: _EpisodeDialog.lastPublished,
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('Delete EP ${episode.episodeNumber}?'),
        content: const Text(
          'Playback references attached to this episode are removed too.',
        ),
        actions: <TextButton>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(adminRepositoryProvider).deleteEpisode(episode.id);
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

/// Static-holder dialog for creating/editing an episode. The show/parsed
/// values round-trip through static fields (single-dialog-at-a-time UX)
/// so the caller keeps full control of the repository call.
class _EpisodeDialog {
  _EpisodeDialog._();

  static int? lastNumber;
  static String? lastTitle;
  static String? lastThumbnail;
  static int? lastDurationSeconds;
  static int? lastIntroEndSeconds;
  static bool lastPublished = false;

  static Future<bool?> show(
    BuildContext context, {
    required String titleId,
    required Season? season,
    required Episode? existing,
  }) {
    final bool isEdit = existing != null;
    final TextEditingController number = TextEditingController(
      text: existing == null ? '1' : existing.episodeNumber.toString(),
    );
    final TextEditingController label =
        TextEditingController(text: existing?.title ?? '');
    final TextEditingController thumbnail =
        TextEditingController(text: existing?.thumbnailUrl ?? '');
    final TextEditingController minutes = TextEditingController(
      text: existing?.durationSeconds == null
          ? ''
          : (existing!.durationSeconds! / 60).round().toString(),
    );
    final TextEditingController introEnd = TextEditingController(
      text: existing?.introEndSeconds?.toString() ?? '',
    );
    bool published = existing?.published ?? false;

    return _showFormSheet<bool>(
      context,
      title: isEdit ? 'Edit Episode' : 'New Episode',
      fields: <Widget>[
        if (!isEdit)
          _DialogTextField(
            controller: number,
            label: 'Episode number',
            hint: '1',
            keyboardType: TextInputType.number,
          ),
        _DialogTextField(
          controller: label,
          label: 'Episode title',
          hint: 'The Blade Awakens',
        ),
        _DialogTextField(
          controller: thumbnail,
          label: 'Thumbnail URL (optional)',
          hint: 'https://...',
        ),
        _DialogTextField(
          controller: minutes,
          label: 'Duration in minutes (optional)',
          hint: '24',
          keyboardType: TextInputType.number,
        ),
        _DialogTextField(
          controller: introEnd,
          label: 'Skip Intro end (seconds, optional)',
          hint: '90',
          keyboardType: TextInputType.number,
        ),
        StatefulBuilder(
          builder: (BuildContext sheetContext, StateSetter setSheetState) {
            return SwitchListTile(
              value: published,
              onChanged: (bool value) => setSheetState(() {
                published = value;
              }),
              title: Text(
                'Published (visible to users)',
                style: StreamXTypography.titleMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              contentPadding: EdgeInsets.zero,
            );
          },
        ),
      ],
      confirmLabel: isEdit ? 'Save Episode' : 'Create Episode',
      onConfirm: () {
        final String titleText = label.text.trim();
        if (titleText.isEmpty) return false;

        final int? parsedNumber = isEdit
            ? existing.episodeNumber
            : int.tryParse(number.text.trim());
        if (parsedNumber == null || parsedNumber < 1) return false;

        final int? parsedMinutes = minutes.text.trim().isEmpty
            ? null
            : int.tryParse(minutes.text.trim());
        if (parsedMinutes != null && parsedMinutes < 1) return false;

        final int? parsedIntroEnd = introEnd.text.trim().isEmpty
            ? null
            : int.tryParse(introEnd.text.trim());
        if (parsedIntroEnd != null && parsedIntroEnd < 1) return false;

        lastNumber = parsedNumber;
        lastTitle = titleText;
        lastThumbnail = _blankToNull(thumbnail.text);
        lastDurationSeconds = parsedMinutes == null ? null : parsedMinutes * 60;
        lastIntroEndSeconds = parsedIntroEnd;
        lastPublished = published;
        return true;
      },
    );
  }
}

// ---------------------------------------------------------------------
// Video sources (provider-neutral)
// ---------------------------------------------------------------------

class _SourcesSection extends ConsumerWidget {
  const _SourcesSection({
    required this.title,
    required this.onDone,
  });

  final ContentItem title;
  final VoidCallback onDone;

  String _targetLabel(List<Episode> episodes, VideoSource source) {
    if (source.episodeId == null) return 'Whole title';
    for (final Episode episode in episodes) {
      if (episode.id == source.episodeId) {
        return 'EP ${episode.episodeNumber} · ${episode.title}';
      }
    }
    return 'EP …';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VideoSource>> sources =
        ref.watch(adminSourcesProvider(title.id));
    final List<Episode> episodes =
        ref.watch(adminEpisodesProvider(title.id)).value ?? const <Episode>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          label: 'Playback Targets',
          actionLabel: 'Add Source',
          onAction: () => _addOrEdit(context, ref),
        ),
        const SizedBox(height: StreamXSpacing.sm),
        switch (sources) {
          AsyncLoading() => const LoadingView(),
          AsyncError(:final Object error) => StreamXCard(
              child: Text(
                'Sources unavailable — ${describeError(error)}',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.textMuted,
                ),
              ),
            ),
          _ when sources.value == null || sources.value!.isEmpty =>
            StreamXCard(
              child: Text(
                'No playback targets yet.',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.textMuted,
                ),
              ),
            ),
          _ => Column(
              children: <Widget>[
                for (final VideoSource source in sources.value!)
                  _SourceRow(
                    source: source,
                    targetLabel: _targetLabel(episodes, source),
                    onDone: onDone,
                  ),
              ],
            ),
        },
      ],
    );
  }

  /// Attach targets: whole title + every episode ('(id, label)' pairs).
  /// Entries: first one ('', 'Whole title') is the movie-level scope.
  Future<void> _addOrEdit(BuildContext context, WidgetRef ref) async {
    final List<Episode> episodes =
        ref.read(adminEpisodesProvider(title.id)).value ?? const <Episode>[];
    final List<(String, String)> targets = <(String, String)>[
      ('', 'Whole title'),
      for (final Episode episode in episodes)
        (
          episode.id,
          'EP ${episode.episodeNumber} · ${episode.title}',
        ),
    ];

    final bool? created = await _SourceDialog.show(
      context,
      isAnime: title.type == ContentType.anime,
      existing: null,
      targets: targets,
    );
    if (created != true) return;

    try {
      final int order =
          (ref.read(adminSourcesProvider(title.id)).value?.length ?? 0);
      await ref.read(adminRepositoryProvider).createVideoSource(
            contentId: title.id,
            provider: _SourceDialog.lastProvider!,
            providerReference: _SourceDialog.lastReference!,
            quality: _SourceDialog.lastQuality!,
            language: _SourceDialog.lastLanguage!,
            episodeId: _SourceDialog.lastEpisodeId,
            active: _SourceDialog.lastActive,
            sortOrder: order,
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

class _SourceRow extends ConsumerWidget {
  const _SourceRow({
    required this.source,
    required this.targetLabel,
    required this.onDone,
  });

  final VideoSource source;
  final String targetLabel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.sm),
      child: StreamXCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${source.provider} · ${source.quality} · '
                    '${source.language}',
                    style: StreamXTypography.titleMedium.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                StreamXBadge(
                  text: source.isActive ? 'ACTIVE' : 'OFF',
                  style: source.isActive
                      ? StreamXBadgeStyle.cyan
                      : StreamXBadgeStyle.violet,
                ),
              ],
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'ref: ${source.providerReference}',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'target: $targetLabel',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => _edit(context, ref),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: StreamXColors.error,
                  ),
                  onPressed: () => _delete(context, ref),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final List<Episode> episodes = ref
            .read(adminEpisodesProvider(source.contentId))
            .value ??
        const <Episode>[];
    final List<(String, String)> targets = <(String, String)>[
      ('', 'Whole title'),
      for (final Episode episode in episodes)
        (
          episode.id,
          'EP ${episode.episodeNumber} · ${episode.title}',
        ),
    ];

    final bool? saved = await _SourceDialog.show(
      context,
      isAnime: episodes.isNotEmpty,
      existing: source,
      targets: targets,
    );
    if (saved != true) return;

    try {
      await ref.read(adminRepositoryProvider).updateVideoSource(
            sourceId: source.id,
            provider: _SourceDialog.lastProvider!,
            providerReference: _SourceDialog.lastReference!,
            quality: _SourceDialog.lastQuality!,
            language: _SourceDialog.lastLanguage!,
            episodeId: _SourceDialog.lastEpisodeId,
            active: _SourceDialog.lastActive,
          );
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(adminRepositoryProvider).deleteVideoSource(source.id);
      onDone();
    } on Object catch (error) {
      if (!context.mounted) return;
      _snack(context, describeError(error));
    }
  }
}

/// Create/edit dialog for provider-neutral playback targets. Parsed
/// values round-trip through static fields (single dialog at a time).
class _SourceDialog {
  _SourceDialog._();

  static String? lastProvider;
  static String? lastReference;
  static String? lastQuality;
  static String? lastLanguage;
  static String? lastEpisodeId;
  static bool lastActive = false;

  static Future<bool?> show(
    BuildContext context, {
    required bool isAnime,
    required VideoSource? existing,
    required List<(String, String)> targets,
  }) {
    final bool isEdit = existing != null;
    final TextEditingController provider =
        TextEditingController(text: existing?.provider ?? '');
    final TextEditingController reference =
        TextEditingController(text: existing?.providerReference ?? '');
    String quality = existing?.quality ?? '720p';
    String language = existing?.language ?? 'english';
    bool active = existing?.isActive ?? false;
    String? episodeId = existing?.episodeId ?? '';

    final Map<String, String> targetLabels = <String, String>{
      for (final (String, String) target in targets) target.$1: target.$2,
    };

    return _showFormSheet<bool>(
      context,
      title: isEdit ? 'Edit Playback Target' : 'New Playback Target',
      fields: <Widget>[
        _DialogTextField(
          controller: provider,
          label: 'Provider key',
          hint: 'hls_r2 / mux / telegram_mtproto',
        ),
        _DialogTextField(
          controller: reference,
          label: 'Provider reference',
          hint: 'opaque id/path owned by the provider',
        ),
        StatefulBuilder(
          builder:
              (BuildContext sheetContext, StateSetter setSheetState) =>
                  Column(
            children: <Widget>[
              _DialogDropdown<String>(
                label: 'Quality',
                value: quality,
                values: kSourceQualities,
                onChanged: (String value) =>
                    setSheetState(() => quality = value),
              ),
              _DialogDropdown<String>(
                label: 'Language',
                value: language,
                values: kSourceLanguages,
                onChanged: (String value) =>
                    setSheetState(() => language = value),
              ),
              if (isAnime && targets.length > 1)
                _DialogDropdown<String>(
                  label: 'Attach to',
                  value: episodeId ?? '',
                  values: <String>[
                    for (final (String, String) target in targets) target.$1,
                  ],
                  labels: targetLabels,
                  onChanged: (String value) =>
                      setSheetState(() => episodeId = value),
                ),
              SwitchListTile(
                value: active,
                onChanged: (bool value) =>
                    setSheetState(() => active = value),
                title: Text(
                  'Active (playable)',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ],
      confirmLabel: isEdit ? 'Save Target' : 'Create Target',
      onConfirm: () {
        final String providerText = provider.text.trim();
        if (providerText.isEmpty) return false;
        final String referenceText = reference.text.trim();
        if (referenceText.isEmpty) return false;

        lastProvider = providerText;
        lastReference = referenceText;
        lastQuality = quality;
        lastLanguage = language;
        lastEpisodeId = isAnime && targets.length > 1
            ? episodeId!.isEmpty ? null : episodeId!
            : null;
        lastActive = active;
        return true;
      },
    );
  }
}

// ---------------------------------------------------------------------
// Shared dialog chrome
// ---------------------------------------------------------------------

Future<bool?> _showFormSheet<B extends bool>(
  BuildContext context, {
  required String title,
  required List<Widget> fields,
  required String confirmLabel,
  required bool Function() onConfirm,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          left: StreamXSpacing.lg,
          right: StreamXSpacing.lg,
          top: StreamXSpacing.sm,
          bottom:
              MediaQuery.of(sheetContext).viewInsets.bottom + StreamXSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: StreamXTypography.titleMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              const SizedBox(height: StreamXSpacing.md),
              for (final Widget field in fields)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: StreamXSpacing.xs,
                  ),
                  child: field,
                ),
              const SizedBox(height: StreamXSpacing.md),
              StreamXPrimaryButton(
                label: confirmLabel,
                expand: true,
                onPressed: () {
                  if (onConfirm()) {
                    Navigator.of(sheetContext, rootNavigator: true).pop(true);
                  }
                },
              ),
              const SizedBox(height: StreamXSpacing.sm),
              StreamXSecondaryButton(
                label: 'Cancel',
                expand: true,
                height: 44,
                onPressed: () =>
                    Navigator.of(sheetContext, rootNavigator: true).pop(false),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DialogTextField extends StatelessWidget {
  const _DialogTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: StreamXTypography.labelMedium.copyWith(
            color: StreamXColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: StreamXSpacing.xs),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}

class _DialogDropdown<T extends Object> extends StatefulWidget {
  const _DialogDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
    this.labels,
  });

  final String label;
  final T value;
  final List<T> values;
  final Map<String, String>? labels;
  final ValueChanged<T> onChanged;

  @override
  State<_DialogDropdown<T>> createState() => _DialogDropdownState<T>();
}

class _DialogDropdownState<T extends Object> extends State<_DialogDropdown<T>> {
  @override
  Widget build(BuildContext context) {
    final Map<String, String>? labels = widget.labels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          widget.label,
          style: StreamXTypography.labelMedium.copyWith(
            color: StreamXColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: StreamXSpacing.xs),
        DropdownButtonFormField<T>(
          initialValue: widget.value,
          dropdownColor: StreamXColors.surfaceContainer,
          style: StreamXTypography.bodyMedium.copyWith(
            color: StreamXColors.onSurface,
          ),
          items: <DropdownMenuItem<T>>[
            for (final T item in widget.values)
              DropdownMenuItem<T>(
                value: item,
                child: Text(
                  labels?[item.toString()] ?? item.toString(),
                  style: StreamXTypography.bodyMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
              ),
          ],
          onChanged: (T? selected) {
            if (selected != null) widget.onChanged(selected);
          },
        ),
      ],
    );
  }
}

String? _blankToNull(String raw) => raw.trim().isEmpty ? null : raw.trim();
