import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../application/community_providers.dart';

class RequestScreen extends ConsumerStatefulWidget {
  const RequestScreen({super.key});

  @override
  ConsumerState<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends ConsumerState<RequestScreen> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  String _category = 'anime';
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(communityRepositoryProvider).submitRequest(
            title: _title.text,
            category: _category,
            notes: _notes.text,
          );
      _title.clear();
      _notes.clear();
      ref.invalidate(myRequestsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request submitted.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not submit request.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(myRequestsProvider);
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(title: const Text('Request Content')),
      body: ListView(
        padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
        children: [
          StreamXCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Request Anime / Movie', style: StreamXTypography.titleMedium),
                const SizedBox(height: StreamXSpacing.sm),
                TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
                const SizedBox(height: StreamXSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  items: const [
                    DropdownMenuItem(value: 'anime', child: Text('Anime')),
                    DropdownMenuItem(value: 'movie', child: Text('Movie')),
                    DropdownMenuItem(value: 'web_series', child: Text('Web Series')),
                    DropdownMenuItem(value: 'hindi_dub_audio', child: Text('Hindi Dub Audio')),
                    DropdownMenuItem(value: 'subtitle', child: Text('Subtitles (CC)')),
                  ],
                  onChanged: (v) => setState(() => _category = v ?? 'anime'),
                  decoration: const InputDecoration(labelText: 'Category'),
                ),
                const SizedBox(height: StreamXSpacing.sm),
                TextField(controller: _notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Notes (optional)')),
                const SizedBox(height: StreamXSpacing.md),
                StreamXPrimaryButton(label: _sending ? 'Sending…' : 'Submit Request', expand: true, onPressed: _sending ? null : _submit),
              ],
            ),
          ),
          const SizedBox(height: StreamXSpacing.lg),
          Text('My requests', style: StreamXTypography.titleMedium),
          const SizedBox(height: StreamXSpacing.sm),
          requests.when(
            loading: () => const LoadingView(),
            error: (_, _) => const Text('Requests unavailable.'),
            data: (items) => Column(children: [for (final item in items) ListTile(title: Text(item.title), subtitle: Text('${item.category} · ${item.status}'))]),
          ),
        ],
      ),
    );
  }
}
