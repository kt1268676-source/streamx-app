import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import '../../../models/watch_history_item.dart';

/// Full recent watch history for the profile screen (completed entries
/// included), newest first. RLS scopes rows to the signed-in user.
final watchHistoryProvider = FutureProvider<List<WatchHistoryItem>>(
  (ref) => ref.watch(watchHistoryRepositoryProvider).getRecentHistory(
        limit: 30,
      ),
);
