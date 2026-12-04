# Adsterra link-ad migration — short design (approved 2026-12-04)

## Intent
Replace the disabled AdMob façade with link-based Adsterra ads. Keep the Google Stitch UI, catalog/playback and Supabase connection untouched. Make ad URLs and frequency remotely configurable so they can change without an APK rebuild.

## Goals
- Zero `google_mobile_ads` references, stubs, IDs or manifest entries in source.
- One `AdLinkService` with a resolver: remote `primary_ad_url` → `fallback_ad_url_1` → `fallback_ad_url_2` → hardcoded default `https://asiafilm.org/4/a86f7407e7125172849af73e15f93509`. Empty/null/invalid/disabled/failing-to-open entries are skipped silently; no raw errors surface to the user.
- `AdLinkService` exposes: `openPopAd()`, `showInterstitialAdFlow()`, `showRewardedAdFlow()`; all use the resolver and a cooldown/frequency cap from remote config.
- Remote config from Supabase `ad_config` (new columns: `primary_ad_url`, `fallback_ad_url_1`, `fallback_ad_url_2`, `ads_enabled`; existing `cooldown_seconds`, `min_ad_seconds`) + anon/public SELECT policy, with safe local defaults when offline/null/empty.
- Existing rewarded coin flow (`RewardedAdPlayer` seam → `ad_reward_controller` → server `start_ad_session` / `claim_ad_reward`) keeps working; no new coin-credit path.
- Ads wired to: app foreground/resume (pop, skipped on first cold launch), episode tap + "Watch Now" (interstitial), Rewards card (rewarded), spin wheel (interstitial before spin) and redeem/VIP redeem (interstitial before redeem). `openPopAd()` remains a reusable public helper for future download/server buttons.

## Non-goals / anti-goals
- No AdMob SDK, SSV, banner widgets or ad unit IDs.
- No new client-side coin granting; `claim_ad_reward` stays the only credit path.
- No changes to playback/catalog/Supabase auth or to Stitch UI styling conventions.

## Constraints
- Flutter app `com.keshav.streamx`; `url_launcher ^6.3.2` and `supabase_flutter ^2.18.3` already present; Android `<queries>` for http/https already present.
- `ad_config` currently SELECT-able only by authenticated role; needs an anon policy.
- Server `claim_ad_reward` enforces `min_ad_seconds` (default 10) + TTL + daily limit + cooldown; rewarded UI must not claim before that floor.

## Approaches considered
1. **Extend `ad_config` + public read policy (chosen)** — all ad fields in one already-existing singleton row, reuses `cooldown_seconds` / `min_ad_seconds`, one fetch, DB-editable. Slight schema change.
2. Store links as keys in `app_settings` — no schema change but several reads and stringly-typed values; rejected.
3. New `ad_links_config` table — clean separation but duplicates cooldown/min-ad concepts already in `ad_config`; rejected as unnecessary.

## Design decisions (builder's calls, stated)
- External launch uses `url_launcher` `LaunchMode.externalApplication`; no in-app WebView.
- Interstitial/rewarded dialogs follow existing `showDialog` / `showModalBottomSheet` patterns in `player_screen.dart` and use `StreamXColors` / `StreamXTypography`.
- Reward completion = user returns from the ad link, a visible countdown for `min_ad_seconds` elapses, then an explicit "Claim reward" action calls the existing controller; server still verifies time and TTL.
- Cooldown is tracked locally in `AdLinkService` (last opened/last shown per flow) so it also protects signed-out users; remote `cooldown_seconds` is the source of truth.
- `ads_enabled == false`, offline, or empty remote values → resolver uses the hardcoded default only for URL selection, but flows do not open ads while disabled; playback and rewards degrade gracefully.

## Files expected to change
- `lib/features/ads/…` (service + resolver + dialogs + replacement adapters), `lib/core/providers/ads_providers.dart`, `lib/core/constants/app_constants.dart`, `lib/shared_widgets/episode_list_item.dart`, `lib/features/details/presentation/details_screen.dart`, `lib/features/rewards/presentation/rewards_screen.dart`, `lib/features/economy/presentation/economy_sheets.dart`, `lib/features/vip/presentation/…` (redeem), `lib/features/home/presentation/home_screen.dart` (resume pop), `supabase/schema/006_rewarded_ads.sql` (or new migration), `test/ads_test.dart` (+ new tests).

## Left to the implementer
Exact class/API names, widget composition, and test fakes — all settled in the implementation plan under normal TDD.
