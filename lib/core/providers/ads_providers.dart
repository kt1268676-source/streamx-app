import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/ads/application/ad_reward_controller.dart';
import '../../features/ads/application/ad_reward_repository.dart';
import '../../features/ads/application/ad_config_provider.dart';
import '../../features/ads/application/ad_reward_service.dart';
import '../../features/ads/domain/ad_models.dart';
import '../../features/ads/infrastructure/ad_link_config.dart';
import '../../features/ads/infrastructure/ad_link_service.dart';
import '../../features/ads/infrastructure/adsterra_rewarded_player.dart';
import 'backend_providers.dart';

/// Rewarded-ad repository access — raw RPC I/O only.
final Provider<AdRewardRepository> adRewardRepositoryProvider =
    Provider<AdRewardRepository>((ref) {
      return AdRewardRepository(ref.watch(supabaseClientProvider));
    });

/// Service abstraction (DI seam): orchestration depends on
/// [AdRewardService], never on the Supabase client — tests swap fakes.
final Provider<AdRewardService> adRewardServiceProvider =
    Provider<AdRewardService>((ref) {
      return SupabaseAdRewardService(ref.watch(adRewardRepositoryProvider));
    });

/// Adsterra link resolver shared by pop, interstitial and rewarded flows.
final Provider<AdLinkService> adLinkServiceProvider = Provider<AdLinkService>(
  (ref) => AdLinkService(
    config: ref.watch(adConfigProvider).value ?? AdLinkConfig.defaults,
    launcher: const UrlLauncherAdLinkLauncher(),
  ),
);

/// Device-side rewarded-ad playback adapter (Adsterra links).
/// Tests override this with a scripted player.
final Provider<RewardedAdPlayer> rewardedAdPlayerProvider =
    Provider<RewardedAdPlayer>((ref) =>
        AdsterraRewardedAdPlayer(ref.watch(adLinkServiceProvider)));

/// Rewards-tab snapshot (daily limit, cooldown, per-ad coins, balance).
final FutureProvider<AdRewardStatus> adRewardStatusProvider =
    FutureProvider<AdRewardStatus>((ref) {
      return ref.watch(adRewardServiceProvider).getAdRewardStatus();
    });

/// One-shot ad-reward round trip state.
final NotifierProvider<AdRewardController, AdRewardState>
adRewardControllerProvider =
    NotifierProvider<AdRewardController, AdRewardState>(
      AdRewardController.new,
    );
