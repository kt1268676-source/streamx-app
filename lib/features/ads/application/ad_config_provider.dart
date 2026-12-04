import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import '../infrastructure/ad_link_config.dart';

/// Remote ad configuration. Offline, empty, or malformed rows fall back to
/// [AdLinkConfig.defaults] so ad flows degrade without crashing the app.
final FutureProvider<AdLinkConfig> adConfigProvider =
    FutureProvider<AdLinkConfig>((ref) async {
  try {
    final Map<String, dynamic>? row = await ref
        .watch(supabaseClientProvider)
        .from('ad_config')
        .select()
        .eq('id', 1)
        .maybeSingle();
    if (row == null || row.isEmpty) return AdLinkConfig.defaults;
    return AdLinkConfig.fromMap(row);
  } on Object {
    return AdLinkConfig.defaults;
  }
});
