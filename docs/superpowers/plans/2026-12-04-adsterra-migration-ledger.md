# SDD ledger — plan: docs/superpowers/plans/2026-12-04-adsterra-migration.md

Ruling: workspace is not a git repo — no worktree, no commits; ledger is the record — cost: no git history to recover from, so verification commands are recorded here per task.
Pre-flight: Task 2 produces AdLinkConfig/AdLinkService/RewardedAdPlayer seam; Tasks 3–6 consume them. Ruling: keep the `RewardedAdPlayer` interface name and `RewardedAdOutcome` enum unchanged when moving the seam to `adsterra_rewarded_player.dart`, so `test/ads_test.dart` and `ad_reward_controller` keep compiling — cost: one extra file rename, no behavior change.

Task 1: complete — migration `20261204112834_adsterra_link_config` applied; verified row (default URL, ads_enabled=true, cooldown=60, min_ad_seconds=10) and `ad_config_public_select` anon policy. Tests: SQL verification queries → PASS.
Task 2: complete — 7/7 `test/ad_link_service_test.dart` pass (RED observed first: classes missing; one test assumption corrected: hardcoded default is also a candidate). `flutter test test/ad_link_service_test.dart` → All tests passed.
Task 3: complete — 4/4 `test/ad_flow_test.dart` pass (RED observed: missing showRewardedAdFlow); harness context fixed (Builder inside MaterialApp). Full ad suite 24/24 pass. Five stale AdMob stub files deleted; imports updated.
Task 4: complete — interstitial wired into episode tap and Watch Now; `showInterstitialAdFlow<int>` preserves router debounce. Full suite pass.
Task 5: complete — `AppResumeAdGate` unit test 1/1 pass (RED observed: missing class); wired into `home_screen.didChangeAppLifecycleState`, rails refresh intact.
Task 6: complete — rewarded path unchanged via seam; interstitial added to spin wheel, redeem-code and VIP redeem. Call sites verified by analyze + full suite; no new production logic added there.
Task 7: complete — AdMob grep clean in `lib/`, pubspec, manifest, GeneratedPluginRegistrant; stale comments updated; stale `build/google_mobile_ads` + `.dart_tool/flutter_build` removed. `flutter analyze`: 1 pre-existing info (manga_hub_screen.dart:444). `flutter test`: 292/292 pass. Build: stale dart processes from interrupted build caused Dart VM thread failure; killed them, rebuild succeeded. APK installed on cb08297a0c2e. Final build dir audit: no AdMob plugin dir, no AdMob mapping references.

Ruling: remote config lives on existing `ad_config` singleton with an anon SELECT policy (instead of `app_settings` keys or a new table) — one fetch, reuses cooldown/min_ad_seconds — cost: exposes non-secret reward rules to signed-out users.
Ruling: reward completion uses external-link open + `min_ad_seconds` countdown + explicit claim; server `claim_ad_reward` remains sole credit path — cost: relies on user honesty, same as existing SSV-less design.
Ruling: no git repo → no worktree/commits/fresh reviewer; final review is self-review by author (weaker than fresh reviewer) — cost: blind spots may remain.

Final review: self-review (no git branch, no fresh reviewer available) — spec coverage checked: AdMob removal ✓, default URL ✓, remote fallback resolver ✓, three flows ✓, cooldown ✓, triggers including spin/redeem ✓, RLS + local fallback ✓, cleanup ✓. No deferred minors.
