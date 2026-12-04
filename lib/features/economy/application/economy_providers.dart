import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import 'economy_repository.dart';

/// Raw RPC I/O for the v4.2 economy features.
final Provider<EconomyRepository> economyRepositoryProvider =
    Provider<EconomyRepository>((ref) {
      return EconomyRepository(ref.watch(supabaseClientProvider));
    });
