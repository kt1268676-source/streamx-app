import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../models/content_item.dart';
import '../application/admin_providers.dart';
import '../application/admin_repository.dart';
import '../application/content_form_rules.dart';
import '../domain/content_draft.dart';
import 'admin_screen.dart';
import 'admin_scaffold.dart';

/// Create/edit a movie or anime title (Phase 13).
///
/// Metadata only — seasons, episodes and provider-neutral source rows
/// are managed from the per-title manager. Save calls are typed
/// repository writes; nothing here hand-executes SQL, and the SERVER
/// still decides whether the caller may write at all (RLS 002 + 008).
class ContentEditorScreen extends ConsumerStatefulWidget {
  const ContentEditorScreen({super.key, this.contentId});

  final String? contentId;

  @override
  ConsumerState<ContentEditorScreen> createState() =>
      _ContentEditorScreenState();
}

class _ContentEditorScreenState extends ConsumerState<ContentEditorScreen> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final TextEditingController _posterUrl = TextEditingController();
  final TextEditingController _bannerUrl = TextEditingController();
  final TextEditingController _releaseYear = TextEditingController();

  ContentType _type = ContentType.movie;
  bool _isVip = false;
  bool _published = false;
  bool _hydrated = false;
  bool _saving = false;
  String? _titleError;
  String? _yearError;

  bool get _isEdit => widget.contentId != null;

  bool get _fieldsLocked {
    if (_saving) return true;
    if (!_isEdit) return false;
    return ref.watch(adminTitleProvider(widget.contentId!)).isLoading;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _posterUrl.dispose();
    _bannerUrl.dispose();
    _releaseYear.dispose();
    super.dispose();
  }

  void _hydrateFrom(ContentItem item) {
    _title.text = item.title;
    _description.text = item.description ?? '';
    _posterUrl.text = item.posterUrl ?? '';
    _bannerUrl.text = item.bannerUrl ?? '';
    _releaseYear.text = item.releaseYear?.toString() ?? '';
    _type = item.type;
    _isVip = item.isVip;
    _published = item.status == ContentStatus.published;
    _hydrated = true;
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _save(BuildContext context) async {
    _titleError = ContentFormRules.validateTitle(_title.text);
    _yearError = ContentFormRules.validateReleaseYear(_releaseYear.text);
    if (_titleError != null || _yearError != null) {
      setState(() {});
      return;
    }

    final ContentDraft? draft = ContentFormRules.draftFrom(
      title: _title.text,
      type: _type,
      description: _description.text,
      posterUrl: _posterUrl.text,
      bannerUrl: _bannerUrl.text,
      rawReleaseYear: _releaseYear.text,
      isVip: _isVip,
      published: _published,
    );
    if (draft == null) return;

    setState(() => _saving = true);
    try {
      final AdminRepository repo = ref.read(adminRepositoryProvider);
      if (_isEdit) {
        await repo.updateTitle(widget.contentId!, draft);
      } else {
        await repo.createTitle(draft);
      }
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminCatalogProvider);
      if (widget.contentId != null) {
        ref.invalidate(adminTitleProvider(widget.contentId!));
      }
      if (!context.mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEdit ? 'Title updated.' : 'Title created.')),
      );
      Navigator.of(context).maybePop();
    } on AdminRequiredException catch (error) {
      setState(() => _saving = false);
      if (!context.mounted) return;
      _showSnack(describeError(error));
    } on Object catch (error) {
      setState(() => _saving = false);
      if (!context.mounted) return;
      _showSnack(describeError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final SecuredScaffold scaffold = SecuredScaffold(
      title: _isEdit ? 'Edit Title' : 'New Title',
      onBack: () => Navigator.of(context).maybePop(),
    );

    final Widget? guard = adminRouteGuard(
      context,
      ref,
      (Widget child) => scaffold.body(child),
    );
    if (guard != null) return guard;

    if (!_isEdit) {
      return scaffold.body(_buildForm());
    }

    final AsyncValue<ContentItem> title =
        ref.watch(adminTitleProvider(widget.contentId!));

    if (title.isLoading && !_hydrated) {
      return scaffold.body(const LoadingView(title: 'Loading title'));
    }
    if (title.hasError && !_hydrated) {
      return scaffold.body(
        ErrorView(
          title: 'Could not load the title',
          subtitle: describeError(title.error),
          onRetry: () => ref.invalidate(adminTitleProvider(widget.contentId!)),
        ),
      );
    }

    final ContentItem? existing = title.value;
    if (existing == null && !_hydrated) {
      return scaffold.body(
        const ErrorView(
          title: 'Title not found',
          subtitle: 'It may have been deleted by another session.',
        ),
      );
    }
    if (!_hydrated && existing != null) {
      _hydrateFrom(existing);
    }

    return scaffold.body(_buildForm());
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Metadata',
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          StreamXCard(
            padding: const EdgeInsets.all(StreamXSpacing.md),
            child: Column(
              children: [
                _buildTypeSelector(),
                const SizedBox(height: StreamXSpacing.md),
                _AdminField(
                  fieldKey: const Key('admin_editor_title'),
                  controller: _title,
                  label: 'Title',
                  hint: 'Cyber Blade: Omega',
                  errorText: _titleError,
                  enabled: !_fieldsLocked,
                ),
                const SizedBox(height: StreamXSpacing.sm),
                _AdminField(
                  controller: _description,
                  label: 'Description',
                  hint: 'Logline shown on the details screen',
                  maxLines: 3,
                  enabled: !_fieldsLocked,
                ),
                const SizedBox(height: StreamXSpacing.sm),
                _AdminField(
                  controller: _posterUrl,
                  label: 'Poster URL',
                  hint: 'https://... poster image',
                  enabled: !_fieldsLocked,
                ),
                const SizedBox(height: StreamXSpacing.sm),
                _AdminField(
                  controller: _bannerUrl,
                  label: 'Banner URL',
                  hint: 'https://... hero banner image',
                  enabled: !_fieldsLocked,
                ),
                const SizedBox(height: StreamXSpacing.sm),
                _AdminField(
                  controller: _releaseYear,
                  label: 'Release year',
                  hint: '2024',
                  keyboardType: TextInputType.number,
                  errorText: _yearError,
                  enabled: !_fieldsLocked,
                ),
                SwitchListTile(
                  value: _isVip,
                  onChanged: _fieldsLocked
                      ? null
                      : (bool value) => setState(() => _isVip = value),
                  title: const _TileLabel('VIP access required'),
                  subtitle: Text(
                    'Playback then enforces the Phase 12 premium gate.',
                    style: StreamXTypography.bodySmall.copyWith(
                      color: StreamXColors.textMuted,
                    ),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
                SwitchListTile(
                  value: _published,
                  onChanged: _fieldsLocked
                      ? null
                      : (bool value) => setState(() => _published = value),
                  title: const _TileLabel('Published'),
                  subtitle: Text(
                    'Visible to everyone only once published.',
                    style: StreamXTypography.bodySmall.copyWith(
                      color: StreamXColors.textMuted,
                    ),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          const SizedBox(height: StreamXSpacing.lg),
          StreamXPrimaryButton(
            label: _isEdit ? 'Save Changes' : 'Create Title',
            key: const Key('admin_editor_save'),
            expand: true,
            childOverride: _saving
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : null,
            onPressed: _fieldsLocked ? null : () => _save(context),
          ),
          const SizedBox(height: StreamXSpacing.xl),
        ],
      ),
    );
  }

  Widget _buildTypeSelector() {
    const List<(ContentType, String)> options = <(ContentType, String)>[
      (ContentType.movie, 'Movie'),
      (ContentType.anime, 'Anime'),
      (ContentType.webSeries, 'Web Series'),
    ];
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<ContentType>(
        showSelectedIcon: false,
        segments: <ButtonSegment<ContentType>>[
          for (final (ContentType, String) option in options)
            ButtonSegment<ContentType>(
              value: option.$1,
              label: Text(option.$2),
            ),
        ],
        selected: <ContentType>{_type},
        onSelectionChanged: _fieldsLocked
            ? null
            : (Set<ContentType> selection) =>
                setState(() => _type = selection.first),
      ),
    );
  }
}

class _TileLabel extends StatelessWidget {
  const _TileLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: StreamXTypography.titleMedium.copyWith(
        color: StreamXColors.onSurface,
      ),
    );
  }
}

class _AdminField extends StatelessWidget {
  const _AdminField({
    required this.controller,
    required this.label,
    required this.hint,
    this.fieldKey,
    this.maxLines = 1,
    this.keyboardType,
    this.errorText,
    this.enabled = true,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: StreamXTypography.labelMedium.copyWith(
            color: StreamXColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: StreamXSpacing.xs),
        TextField(
          key: fieldKey,
          controller: controller,
          enabled: enabled,
          maxLines: maxLines,
          keyboardType: keyboardType,
          decoration: InputDecoration(hintText: hint),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: StreamXSpacing.xs),
            child: Text(
              errorText!,
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.error,
              ),
            ),
          ),
      ],
    );
  }
}
