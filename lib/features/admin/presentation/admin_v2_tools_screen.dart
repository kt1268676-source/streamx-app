import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../community/application/community_providers.dart';
import '../../community/domain/community_models.dart';
import 'admin_screen.dart';

class AdminV2ToolsScreen extends ConsumerStatefulWidget {
  const AdminV2ToolsScreen({super.key});

  @override
  ConsumerState<AdminV2ToolsScreen> createState() => _AdminV2ToolsScreenState();
}

class _AdminV2ToolsScreenState extends ConsumerState<AdminV2ToolsScreen> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _group = TextEditingController(text: 'Live');
  final _telegram = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _group.dispose();
    _telegram.dispose();
    super.dispose();
  }

  Future<void> _addLive() async {
    if (_name.text.trim().isEmpty || _url.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(communityRepositoryProvider).addLiveChannel(
            name: _name.text,
            streamUrl: _url.text,
            group: _group.text,
          );
      _name.clear();
      _url.clear();
      ref.invalidate(liveChannelsProvider);
    } catch (_) {
      _toast('Could not save live channel.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveTelegram() async {
    if (_telegram.text.trim().isEmpty) return;
    try {
      await ref.read(communityRepositoryProvider).setTelegramSupportUrl(_telegram.text);
      ref.invalidate(supportUrlProvider);
      _toast('Support link saved.');
    } catch (_) {
      _toast('Could not save support link.');
    }
  }

  void _toast(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final Widget? denied = adminRouteGuard(context, ref, (child) => Scaffold(body: child));
    if (denied != null) return denied;
    final requests = ref.watch(adminRequestsProvider);
    final channels = ref.watch(liveChannelsProvider);
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(title: const Text('v2 Admin Tools')),
      body: ListView(
        padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
        children: [
          StreamXCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Live HLS channels', style: StreamXTypography.titleMedium),
                const SizedBox(height: StreamXSpacing.sm),
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'Channel name')),
                const SizedBox(height: StreamXSpacing.xs),
                TextField(controller: _url, decoration: const InputDecoration(labelText: 'M3U8 / HLS URL')),
                const SizedBox(height: StreamXSpacing.xs),
                TextField(controller: _group, decoration: const InputDecoration(labelText: 'Group')),
                const SizedBox(height: StreamXSpacing.sm),
                StreamXPrimaryButton(label: _saving ? 'Saving…' : 'Add live channel', expand: true, onPressed: _saving ? null : _addLive),
                const SizedBox(height: StreamXSpacing.sm),
                channels.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const Text('Channels unavailable.'),
                  data: (items) => Column(children: [
                    for (final LiveChannel item in items)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.name),
                        subtitle: Text(item.channelGroup),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await ref.read(communityRepositoryProvider).deleteLiveChannel(item.id);
                            ref.invalidate(liveChannelsProvider);
                          },
                        ),
                      ),
                  ]),
                ),
              ],
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          StreamXCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Telegram support link', style: StreamXTypography.titleMedium),
                const SizedBox(height: StreamXSpacing.sm),
                TextField(controller: _telegram, decoration: const InputDecoration(labelText: 'https://t.me/...')),
                const SizedBox(height: StreamXSpacing.sm),
                StreamXSecondaryButton(label: 'Save support link', expand: true, onPressed: _saveTelegram),
              ],
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          StreamXCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Content requests', style: StreamXTypography.titleMedium),
                const SizedBox(height: StreamXSpacing.sm),
                requests.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const Text('Requests unavailable.'),
                  data: (items) => items.isEmpty
                      ? const Text('No requests yet.')
                      : Column(children: [
                          for (final ContentRequest item in items)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.title),
                              subtitle: Text('${item.category} · ${item.status}'),
                              trailing: PopupMenuButton<String>(
                                onSelected: (status) async {
                                  await ref.read(communityRepositoryProvider).updateRequest(id: item.id, status: status);
                                  ref.invalidate(adminRequestsProvider);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'reviewing', child: Text('Reviewing')),
                                  PopupMenuItem(value: 'added', child: Text('Added + notify')),
                                  PopupMenuItem(value: 'rejected', child: Text('Reject')),
                                ],
                              ),
                            ),
                        ]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
