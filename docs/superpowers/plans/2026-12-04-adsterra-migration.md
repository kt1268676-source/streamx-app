# Adsterra Link-Ad Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the disabled AdMob façade with Adsterra link ads resolved from Supabase `ad_config`, with pop/interstitial/rewarded flows wired into episode tap, Watch Now, app resume, rewards, spin wheel and VIP redeem.

**Architecture:** One `AdLinkService` owns URL resolution (remote primary → two fallbacks → hardcoded default), cooldown and external launch. Remote config comes from a single `ad_config` row via a Riverpod FutureProvider with local defaults. Dialogs live in `ad_presentation.dart` and call the service; the existing `RewardedAdPlayer` seam and `claim_ad_reward` server path remain unchanged.

**Tech Stack:** Flutter/Dart, `supabase_flutter ^2.18.3`, `url_launcher ^6.3.2`, `flutter_riverpod ^3.4.3`, PostgreSQL/RLS.

**Spec:** `docs/superpowers/specs/2026-12-04-adsterra-migration-design.md`

## Global Constraints
- Default primary URL verbatim: `https://asiafilm.org/4/a86f7407e7125172849af73e15f93509`.
- `ads_enabled` default `true`; empty/null/invalid remote values never crash or show raw errors.
- Cooldown source of truth: remote `ad_config.cooldown_seconds`; rewarded time floor: remote `ad_config.min_ad_seconds` (server also verifies).
- No `google_mobile_ads` identifier anywhere in `lib/`, `pubspec.yaml`, `pubspec.lock` or `AndroidManifest.xml`.
- `claim_ad_reward` stays the only coin-credit path.
- Keep Google Stitch UI conventions (`StreamXColors`, `StreamXTypography`, existing dialog/sheet patterns).

## Review Focus
- Empty/whitespace/null `primary_ad_url` with valid fallback → resolver must pick fallback, not default-first. Test in Task 2.
- `ads_enabled: false` → no link opens for any flow, but playback/rewards still work. Test in Tasks 2 and 5.
- Launch failure (`url_launcher` returns false / throws) → resolver advances to next candidate; final failure returns a typed result with no raw error text. Test in Task 2.
- Signed-out user reading config → anon SELECT policy must return the row; offline → local defaults used. Test in Task 1 (SQL) and Task 2 (null map).
- First cold launch must not pop; later resume respects cooldown. Test in Task 5.
- Spin wheel / redeem with `costMode 'ad'` must not double-charge or bypass server verification; interstitial is shown before the action and the action still calls the existing repository. Test in Task 6.

---

### Task 1: Supabase `ad_config` extension + anon read

**Files:**
- Modify: `supabase/schema/006_rewarded_ads.sql` (add columns + policy in a new numbered section; no destructive edits)
- Apply: via Supabase MCP `apply_migration` (DDL) and seed row via `execute_sql`

**Interfaces:**
- Produces: `public.ad_config` columns `primary_ad_url text`, `fallback_ad_url_1 text`, `fallback_ad_url_2 text`, `ads_enabled boolean default true`; policy `ad_config_public_select` for `anon`.

- [ ] **Step 1: Write migration**
  Add `alter table public.ad_config add column if not exists …` for the four columns, `update public.ad_config set primary_ad_url = coalesce(nullif(primary_ad_url,''), '<default>') where id = 1`, and `create policy ad_config_public_select on public.ad_config for select to anon using (true);`

- [ ] **Step 2: Apply and verify**
  Run via Supabase MCP. Verify with `select primary_ad_url, ads_enabled, cooldown_seconds, min_ad_seconds from public.ad_config where id=1;` Expected: default URL, `true`, existing cooldown/min values. Confirm `pg_policies` contains `ad_config_public_select`.

### Task 2: AdLinkConfig + AdLinkService resolver/cooldown (TDD)

**Files:**
- Create: `lib/features/ads/infrastructure/ad_link_config.dart`
- Create: `lib/features/ads/infrastructure/ad_link_service.dart`
- Create: `lib/features/ads/application/ad_config_provider.dart`
- Test: `test/ad_link_service_test.dart`

**Interfaces:**
- `class AdLinkConfig { final String? primaryAdUrl, fallbackAdUrl1, fallbackAdUrl2; final bool adsEnabled; final int cooldownSeconds, minAdSeconds; factory AdLinkConfig.fromMap(Map<String,dynamic>); static const AdLinkConfig defaults; AdLinkConfig copyWith({...}) }`
- `enum AdOpenResult { opened, disabled, coolingDown, noValidLink, failed }`
- `abstract interface class AdLinkLauncher { Future<bool> launch(Uri url); }` + `UrlLauncherAdLinkLauncher`
- `class AdLinkService { AdLinkService({required AdLinkConfig config, required AdLinkLauncher launcher, DateTime Function()? now}); Future<String?> resolveAdUrl(); bool get adsAllowed; bool isCoolingDown(String flow); Future<AdOpenResult> openPopAd({String flow = 'pop'}); Future<AdOpenResult> openResolvedLink({required String flow}); void noteFlowShown(String flow); }`

- [ ] **Step 1: Write failing tests** for `fromMap` defaults/empty strings, resolver chain order, `adsEnabled=false`, cooldown skip, launcher failure advancing to next candidate, and `AdOpenResult` for each case.
- [ ] **Step 2:** Run `flutter test test/ad_link_service_test.dart`, expect FAIL (classes missing).
- [ ] **Step 3:** Implement `AdLinkConfig`, `AdLinkLauncher`, `AdLinkService` with `Uri.tryParse`, `http/https` scheme validation, in-memory `Map<String, DateTime>` cooldown keyed by flow, and a `const Duration` derived from `cooldownSeconds`. Implement `UrlLauncherAdLinkLauncher` using `launchUrl(url, mode: LaunchMode.externalApplication)`.
- [ ] **Step 4:** Implement `adConfigProvider` as `FutureProvider<AdLinkConfig>` reading `client.from('ad_config').select().eq('id',1).maybeSingle()` with `AdLinkConfig.defaults` on any error/empty map.
- [ ] **Step 5:** Run tests, expect PASS.
- [ ] **Step 6:** Announce skill: use `test-driven-development` before writing implementation code; its red/green cycle is steps 1–5.

### Task 3: Ad flows (dialog UI) + seam replacement

**Files:**
- Create: `lib/features/ads/presentation/ad_presentation.dart`
- Create: `lib/features/ads/infrastructure/adsterra_rewarded_player.dart`
- Delete: `lib/features/ads/infrastructure/mobile_ads_banner.dart`, `mobile_ads_interstitial.dart`, `mobile_ads_rewarded_player.dart`, `ad_units.dart`, `ad_placement_gate.dart`
- Modify: `lib/core/providers/ads_providers.dart`, `test/ads_test.dart` (import seam only)

**Interfaces:**
- `RewardedAdOutcome` enum and `abstract interface class RewardedAdPlayer { Future<RewardedAdOutcome> showRewardedAd({required String adUnitId}); }` move verbatim into `adsterra_rewarded_player.dart`; `AdsterraRewardedAdPlayer` implements it using `AdLinkService` + `min_ad_seconds` countdown, returning `completed` only after user claims post-countdown.
- `Future<T?> showInterstitialAdFlow<T>({required BuildContext context, required AdLinkService service, required Future<T?> Function() onContinue, String title = 'Support StreamX'})` — dismissible dialog; Continue → `service.openResolvedLink(flow:'interstitial')` then `onContinue()`; Skip → `null`.
- `Future<bool> showRewardedAdFlow({required BuildContext context, required AdLinkService service, required Future<bool> Function() onRewardEarned})` — sheet with "Open Ad to Unlock", countdown from `min_ad_seconds`, then "Claim reward" → `onRewardEarned()`.
- `adLinkServiceProvider` in `ads_providers.dart` supplying `AdLinkService(config: ref.watch(adConfigProvider), launcher: const UrlLauncherAdLinkLauncher())`.

- [ ] **Step 1: Write failing widget tests** in `test/ad_flow_test.dart`: interstitial Skip → no launch/no action; Continue → launch + action; rewarded → claim disabled before countdown, enabled after; disabled ads → flow shows nothing and calls nothing.
- [ ] **Step 2:** Run, expect FAIL.
- [ ] **Step 3:** Implement dialogs using `showDialog` / `showModalBottomSheet`, `StreamXColors`, `StreamXTypography`; implement `AdsterraRewardedAdPlayer` by delegating to `showRewardedAdFlow`.
- [ ] **Step 4:** Delete the five stale files and update imports/providers/tests; ensure no `AdMob`/`google_mobile_ads` string remains in `lib/`.
- [ ] **Step 5:** Run `flutter test`, expect PASS.

### Task 4: Interstitial on episode tap + Watch Now

**Files:**
- Modify: `lib/shared_widgets/episode_list_item.dart:23-31`, `lib/features/details/presentation/details_screen.dart:559-568`

**Interfaces:**
- Consumes: `showInterstitialAdFlow`, `adLinkServiceProvider` from Task 3.
- Produces: both actions navigate/watch only after the flow returns (or user skips).

- [ ] **Step 1: Add tests** asserting both call sites await the interstitial flow before navigation (use existing test patterns / pump widget where practical).
- [ ] **Step 2:** Run, expect FAIL.
- [ ] **Step 3:** Replace `AdPlacementGate.showBeforePlayback()` with `showInterstitialAdFlow(context: ..., service: ..., onContinue: () { StreamXRouter.goWatch(...); })`; preserve the 800 ms router debounce.
- [ ] **Step 4:** Run targeted tests, expect PASS.

### Task 5: Pop on app resume (skip cold launch)

**Files:**
- Modify: `lib/features/home/presentation/home_screen.dart:41-79`

**Interfaces:**
- Consumes: `AdLinkService.openPopAd()` (reusable helper, no UI).

- [ ] **Step 1: Test** with a fake service: initial `initState` does not call `openPopAd`; first `didChangeDependencies`/resume after background does; second rapid resume within cooldown does not.
- [ ] **Step 2:** Run, expect FAIL.
- [ ] **Step 3:** Add a `_coldStartPending` flag consumed on first resume, call `ref.read(adLinkServiceProvider).openPopAd()` in `didChangeAppLifecycleState(AppLifecycleState.resumed)`; keep the existing rail invalidation logic intact.
- [ ] **Step 4:** Run targeted tests, expect PASS.

### Task 6: Rewarded card + spin wheel + redeem wiring

**Files:**
- Modify: `lib/features/rewards/presentation/rewards_screen.dart:580-606`, `lib/features/economy/presentation/economy_sheets.dart:247-269,379`, `lib/features/premium/presentation/premium_screen.dart:315-335`

**Interfaces:**
- Consumes: `showRewardedAdFlow`, `showInterstitialAdFlow`, `adLinkServiceProvider`; existing `economyRepositoryProvider.spinWheel(costMode)`, `vipRedeemControllerProvider.notifier.redeem(packageId)`.

- [ ] **Step 1: Tests** for each trigger: reward action goes through `showRewardedAdFlow`; spin and redeem go through `showInterstitialAdFlow` and still call their existing repositories exactly once; skip still allows underlying action (no forced ad).
- [ ] **Step 2:** Run, expect FAIL.
- [ ] **Step 3:** Wire the three call sites. Rewarded path must not change `ad_reward_controller` or server RPCs.
- [ ] **Step 4:** Run targeted tests, expect PASS.

### Task 7: Cleanup, full verification, device install

**Files:**
- Modify: stale comments in `lib/core/providers/ads_providers.dart`, `lib/core/constants/app_constants.dart`, `supabase/schema/006_rewarded_ads.sql`
- Verify: `pubspec.yaml`, `pubspec.lock`, `android/app/src/main/AndroidManifest.xml`, `GeneratedPluginRegistrant.java`

- [ ] **Step 1:** Grep for `google_mobile_ads|AdMob|GADApplicationIdentifier|MobileAds|adUnitId|kAdMob|kRewardedAdUnitId|kInterstitialAdUnitId|kBannerAdUnitId` in `lib/`, `pubspec.*`, `android/app/src/main`, `ios/`. Expect zero matches (except harmless historical docs outside those paths).
- [ ] **Step 2:** Run `flutter analyze` (expect only the pre-existing manga info), `flutter test` (expect all pass).
- [ ] **Step 3:** Run `flutter build apk --release`, then `adb -s cb08297a0c2e install -r …/app-release.apk`.
- [ ] **Step 4:** Report modified/created/deleted files and verification results.
