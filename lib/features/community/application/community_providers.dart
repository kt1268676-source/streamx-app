import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import '../domain/community_models.dart';

final commentsProvider = FutureProvider.family<List<StreamXComment>, String>(
  (ref, contentId) => ref.watch(communityRepositoryProvider).listComments(contentId),
);

final notificationsProvider = FutureProvider<List<StreamXNotification>>(
  (ref) => ref.watch(communityRepositoryProvider).listNotifications(),
);

final myRequestsProvider = FutureProvider<List<ContentRequest>>(
  (ref) => ref.watch(communityRepositoryProvider).listMyRequests(),
);

final liveChannelsProvider = FutureProvider<List<LiveChannel>>(
  (ref) => ref.watch(communityRepositoryProvider).listLiveChannels(),
);

final adminRequestsProvider = FutureProvider<List<ContentRequest>>(
  (ref) => ref.watch(communityRepositoryProvider).listAllRequests(),
);

final supportUrlProvider = FutureProvider<String?>(
  (ref) => ref.watch(communityRepositoryProvider).telegramSupportUrl(),
);
