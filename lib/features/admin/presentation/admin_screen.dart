import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../../../models/content_item.dart';
import '../application/admin_providers.dart';
import '../application/admin_repository.dart';
import '../domain/admin_stats.dart';

/// Admin entry point — dashboard for admin accounts only.
///
/// GATE MODEL: the panel itself is UX; the SERVER authorizes everything
/// (RLS + `admin_content_stats`/`current_is_admin`, schema 008). A user
/// whose role claim is not `admin` gets the denied panel and never sees
/// a single management tool.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool backendReady = ref.watch(backendReadyProvider);
    final AsyncValue<bool> access = backendReady
        ? ref.watch(adminAccessProvider)
        : const AsyncValue<bool>.data(false);

    Widget body;
    if (!backendReady) {
      body = const AdminBackendHint();
    } else {
      body = switch (access) {
        AsyncLoading() => const LoadingView(title: 'Checking admin access'),
        AsyncError(:final Object error) => ErrorView(
            title: 'Admin access check failed',
            subtitle: describeError(error),
            onRetry: () => ref.invalidate(adminAccessProvider),
          ),
        _ when access.value == true => const _AdminDashboard(),
        _ => const AdminDeniedPanel(),
      };
    }

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        backgroundColor: StreamXColors.canvas,
        leading: StreamXGlassIconButton(
          icon: Icons.arrow_back_rounded,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const StreamXLogo(size: StreamXLogoSize.small),
      ),
      body: SafeArea(child: body),
    );
  }
}

/// Shared by every admin route: shown to callers the server does not
/// recognize as admins (including the server checking at RPC level).
class AdminDeniedPanel extends StatelessWidget {
  const AdminDeniedPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: StreamXColors.glassSurfaceHigh,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: StreamXColors.glassBorder),
                ),
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                size: 28,
                color: StreamXColors.textMuted,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              'Admin access required',
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'This console is restricted to StreamX admin accounts. '
              'The role is verified server-side on every action.',
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown while no Supabase project is linked — nothing can be
/// administrated without the backend anyway.
class AdminBackendHint extends StatelessWidget {
  const AdminBackendHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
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
                'Admin panel needs a connected backend. '
                'Add SUPABASE_URL / SUPABASE_ANON_KEY to .env first.',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared admin-route gate: `null` when the server says the caller may
/// use the panel; otherwise the widget to render instead (denied panel,
/// backend hint or error state). Shows loading while the server answers.
Widget? adminRouteGuard(
  BuildContext context,
  WidgetRef ref,
  Widget Function(Widget child) scaffold,
) {
  final bool backendReady = ref.watch(backendReadyProvider);
  if (!backendReady) {
    return scaffold(const AdminBackendHint());
  }

  final AsyncValue<bool> access = ref.watch(adminAccessProvider);
  if (access.isLoading) {
    return scaffold(const LoadingView(title: 'Checking admin access'));
  }
  if (access.hasError) {
    return scaffold(
      ErrorView(
        title: 'Admin access check failed',
        subtitle: describeError(access.error),
        onRetry: () => ref.invalidate(adminAccessProvider),
      ),
    );
  }
  if (access.value == true) return null;
  return scaffold(const AdminDeniedPanel());
}

class _AdminDashboard extends ConsumerWidget {
  const _AdminDashboard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> catalog =
        ref.watch(adminCatalogProvider);
    final List<ContentItem>? titles = catalog.value;

    Widget body;
    if (catalog.isLoading) {
      body = const LoadingView(title: 'Loading catalog');
    } else if (catalog.hasError) {
      body = ErrorView(
        title: 'Could not load the catalog',
        subtitle: describeError(catalog.error),
        onRetry: () => ref.invalidate(adminCatalogProvider),
      );
    } else if (titles == null || titles.isEmpty) {
      body = _EmptyCatalog(
        onNewTitle: () => context.go(StreamXRouter.adminEditorRoute(null)),
      );
    } else {
      body = _CatalogListView(titles: titles);
    }

    return RefreshIndicator(
      backgroundColor: StreamXColors.surfaceHigh,
      color: StreamXColors.primaryBright,
      onRefresh: () async {
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminCatalogProvider);
      },
      child: body,
    );
  }
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.onNewTitle});

  final VoidCallback onNewTitle;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
      children: [
        const _StatsSection(),
        const SizedBox(height: StreamXSpacing.lg),
        EmptyView(
          title: 'No titles yet',
          subtitle: 'Add the first movie or anime title to the catalog.',
          icon: Icons.movie_creation_outlined,
          actionLabel: 'New Title',
          onAction: onNewTitle,
        ),
      ],
    );
  }
}

class _CatalogListView extends ConsumerWidget {
  const _CatalogListView({required this.titles});

  final List<ContentItem> titles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
      children: [
        const _StatsSection(),
        const SizedBox(height: StreamXSpacing.lg),
        Row(
          children: [
            Text(
              'Catalog',
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            const Spacer(),
            StreamXSecondaryButton(
              label: 'New Title',
              icon: Icons.add_rounded,
              height: 44,
              onPressed: () =>
                  context.go(StreamXRouter.adminEditorRoute(null)),
            ),
            const SizedBox(width: StreamXSpacing.xs),
            StreamXSecondaryButton(
              label: 'v2 Tools',
              icon: Icons.tune_rounded,
              height: 44,
              onPressed: () => context.go(StreamXRouter.adminV2),
            ),
          ],
        ),
        const SizedBox(height: StreamXSpacing.md),
        for (final ContentItem item in titles) _TitleRow(item: item),
        const SizedBox(height: StreamXSpacing.xl),
      ],
    );
  }
}

class _StatsSection extends ConsumerWidget {
  const _StatsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AdminStats> stats = ref.watch(adminStatsProvider);
    final AdminStats? value = stats.value;

    if (stats.isLoading && value == null) {
      return const StreamXCard(child: LoadingView());
    }
    if (stats.hasError && value == null) {
      return StreamXCard(
        child: Text(
          'Stats unavailable — ${describeError(stats.error)}',
          style: StreamXTypography.bodySmall.copyWith(
            color: StreamXColors.textMuted,
          ),
        ),
      );
    }
    if (value == null) {
      return const StreamXCard(child: LoadingView());
    }
    return _StatsGrid(stats: value);
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    final List<StatCell> cells = <StatCell>[
      StatCell('Titles', stats.titles, Icons.movie_outlined),
      StatCell('Published', stats.published, Icons.public_outlined),
      StatCell('VIP', stats.vipTitles, Icons.workspace_premium_outlined),
      StatCell('Seasons', stats.seasons, Icons.grid_view_outlined),
      StatCell('Episodes', stats.episodes, Icons.play_circle_outline),
      StatCell('Sources', stats.sources, Icons.video_library_outlined),
      StatCell('Categories', stats.categories, Icons.category_outlined),
      StatCell('Drafts', stats.unpublished, Icons.edit_note_outlined),
    ];

    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: StreamXSpacing.sm,
      crossAxisSpacing: StreamXSpacing.sm,
      childAspectRatio: 0.95,
      children: [
        for (final StatCell cell in cells)
          StreamXCard(
            padding: const EdgeInsets.all(StreamXSpacing.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(cell.icon, size: 18, color: StreamXColors.primaryBright),
                const SizedBox(height: StreamXSpacing.xs),
                Text(
                  '${cell.value}',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
                Text(
                  cell.label,
                  style: StreamXTypography.labelSmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class StatCell {
  const StatCell(this.label, this.value, this.icon);

  final String label;
  final int value;
  final IconData icon;
}

class _TitleRow extends ConsumerWidget {
  const _TitleRow({required this.item});

  final ContentItem item;

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete this title?'),
        content: Text(
          '"${item.title}" and its seasons, episodes, sources and genre '
          'mapping are removed permanently.',
        ),
        actions: [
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

    if (confirmed != true || !context.mounted) return;

    // SECURITY (SA-013): destructive admin actions require fresh password
    // verification. The server still authorizes the delete via RLS.
    final String? email = ref.read(authRepositoryProvider).user?.email;
    if (email == null || email.isEmpty) {
      if (context.mounted) _showSnack(context, 'Sign in again to continue.');
      return;
    }
    final TextEditingController password = TextEditingController();
    final bool? reauthenticated = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Confirm your identity'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Re-enter the password for $email to delete this title.'),
            const SizedBox(height: StreamXSpacing.md),
            TextField(
              controller: password,
              obscureText: true,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Verify & delete'),
          ),
        ],
      ),
    );
    if (reauthenticated != true) return;
    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithPassword(email: email, password: password.text);
    } on Object catch (_) {
      password.dispose();
      if (context.mounted) {
        _showSnack(context, 'Identity verification failed. No data was changed.');
      }
      return;
    }
    password.dispose();

    try {
      await ref.read(adminRepositoryProvider).deleteTitle(item.id);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminCatalogProvider);
    } on AdminRequiredException catch (error) {
      if (!context.mounted) return;
      _showSnack(context, describeError(error));
    } on Object catch (error) {
      if (!context.mounted) return;
      _showSnack(context, describeError(error));
    }
  }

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
                    item.title,
                    style: StreamXTypography.titleMedium.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: StreamXSpacing.xs),
                StreamXBadge(text: item.type.name.toUpperCase()),
                const SizedBox(width: StreamXSpacing.xs),
                StreamXBadge(
                  text: item.status == ContentStatus.published
                      ? 'LIVE'
                      : 'DRAFT',
                  style: item.status == ContentStatus.published
                      ? StreamXBadgeStyle.cyan
                      : StreamXBadgeStyle.violet,
                ),
                if (item.isVip) ...[
                  const SizedBox(width: StreamXSpacing.xs),
                  const StreamXBadge(
                    text: 'VIP',
                    style: StreamXBadgeStyle.violet,
                  ),
                ],
              ],
            ),
            const SizedBox(height: StreamXSpacing.sm),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () =>
                      context.go(StreamXRouter.adminEditorRoute(item.id)),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                ),
                const SizedBox(width: StreamXSpacing.xs),
                TextButton.icon(
                  onPressed: () =>
                      context.go(StreamXRouter.adminManageRoute(item.id)),
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Manage'),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: StreamXColors.error,
                  ),
                  onPressed: () => _confirmDelete(context, ref),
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
}
