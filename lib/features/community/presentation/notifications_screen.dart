import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../application/community_providers.dart';
import '../domain/community_models.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider);
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(title: const Text('Notifications')),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('Notifications unavailable.')),
        data: (rows) => rows.isEmpty
            ? const Center(child: Text('No notifications yet.'))
            : ListView.separated(
                padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
                itemCount: rows.length,
                separatorBuilder: (_, _) => const SizedBox(height: StreamXSpacing.xs),
                itemBuilder: (_, index) {
                  final StreamXNotification item = rows[index];
                  return ListTile(
                    tileColor: item.isRead ? StreamXColors.surface : StreamXColors.glassSurfaceHigh,
                    title: Text(item.title),
                    subtitle: Text(item.message),
                    leading: Icon(item.isRead ? Icons.notifications_none : Icons.notifications_active),
                    onTap: () async {
                      if (!item.isRead) {
                        await ref.read(communityRepositoryProvider).markNotificationRead(item.id);
                        ref.invalidate(notificationsProvider);
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}
