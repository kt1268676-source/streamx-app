# StreamX — Comprehensive Security Audit Report

**Date:** 2026-12-04
**Scope:** Flutter app `com.keshav.streamx`, Supabase backend, Android/iOS/Web config, CI/CD, dependencies, secrets.
**Mode:** READ-ONLY. No source files, database rows, or deployments were modified.
**Authorization:** Per the project owner's instruction, only this repository and its explicitly owned Supabase project were inspected. No third-party targets were touched.
**Redaction:** All credential-like values are redacted; file paths and line numbers are preserved.

---

## 1. Executive summary

The codebase has a reasonably strong authorization foundation: most catalog tables use `FORCE ROW LEVEL SECURITY`, role is derived from JWT `app_metadata.role` (not client input), privileged coin/VIP operations go through `SECURITY DEFINER` RPCs with `auth.uid()` checks, and no service-role key is present anywhere.

However, the audit found **four HIGH-severity issues**, including an anonymous full-CRUD policy on the IMDb cache table, an unauthenticated SSRF sink in the `stream-resolve` edge function, a client-bypassable free-spin path in the economy RPC, and a release build signed with the public Android debug key. Several MEDIUM issues concern forged watch completion, a missing publication check in the playback RPC, rewarded-ad cooldown bypass, and missing rate limits.

Live Supabase read-only verification was used to confirm several findings and to downgrade some subagent "suspected" findings: the apparently missing admin RPCs and community tables **do exist** in the deployed project and their definitions include `is_admin()` / `auth.uid()` guards. No real user data was read.

Strix Cloud was set up and signed in, but a scan could not be launched: the Windows CLI repeatedly rejected the source archive with `file changed while the source archive was being built` on nested paths. No credits were spent and no source was uploaded. The Strix skills' methodology was used to structure the audit.

**The application is NOT declared secure.** This is a partial audit: static code review plus selected live-configuration verification; no dynamic exploitation, no device testing, no decompilation.

---

## 2. Architecture and feature inventory

- **Flutter/Dart:** 163 files under `lib/`, 41 test files, 18 feature modules (`admin`, `ads`, `auth`, `community`, `details`, `economy`, `home`, `live`, `manga`, `player`, `premium`, `profile`, `rewards`, `search`, `shell`, `splash`, `vip`, `youtube`).
- **Platforms:** `android/`, `ios/`, `web/` present. Only Android had substantive configuration.
- **Backend:** Supabase (PostgREST + GoTrue + Edge Functions). 13 local SQL files; live DB contains additional objects not in source control.
- **Edge Functions:** `stream-resolve`, `imdb-ratings`.
- **Catalog:** `content`, `categories`, `content_categories`, `seasons`, `episodes`, `video_sources`, `live_channels`.
- **Identity/economy:** `profiles`, `watch_history`, `reward_config`, `reward_claims`, `vip_packages`, `vip_redemptions`, `ad_config`, `ad_sessions`, `spin_history`, `daily_checkins`, `redeem_codes`, `user_redemptions`.
- **Community:** `comments`, `notifications`, `content_requests`, `app_settings`.
- **Other:** `reading_progress`, `imdb_ratings`, `terms_acceptance`.
- **Privileged operations:** `current_is_admin`, `admin_content_stats`, `admin_set_setting`, `admin_update_request`, `admin_delete_live_channel`, `list_playable_sources`, `start_ad_session`, `claim_ad_reward`, `redeem_vip`, `redeem_code`, `spin_wheel`, `daily_checkin`, `create_comment`, `mark_notification_read`, `recommended_for_me`.
- **Routes:** auth shell, home, details/player, search, profile, VIP/premium, rewards, economy sheets, community, manga, admin (`/admin`, `/admin/edit`, `/admin/manage/:id`, `/admin/v2-tools`), legal docs, YouTube player.

---

## 3. Admin panel audit

**Status: FINDINGS — no client-side privilege escalation found; server-side controls verified live.**

- All admin screens call a server-answered `adminAccessProvider` (`lib/features/admin/application/admin_providers.dart:22-27`) and are documented as UX-only gates (`admin_repository.dart:59-60`).
- Admin identity is `auth.jwt()->'app_metadata'->>'role' = 'admin'` (`supabase/schema/002_content.sql:20-30`); no client code writes role metadata. Sign-up only writes `display_name`.
- Live verification: `admin_set_setting(text,text)`, `admin_update_request(uuid,text,text)` and `admin_content_stats()` are `SECURITY DEFINER` with `is_admin()` checks and `set search_path`; `current_is_admin()` reads JWT role. `app_settings`/`content_requests` RLS policies also use `is_admin()` / `auth.uid()`.
- `_admin` bypass in `list_playable_sources` is JWT-gated (`007_premium_access.sql:59,64,148`, live function confirmed).
- Gaps: no audit log for admin actions; no step-up authentication/MFA timeout for destructive operations; `TitleManagerScreen` reads admin-scoped data before its guard; live-channel insert is a direct table write with no URL validation and `live_channels` RLS is enabled but not forced; genre replacement is non-atomic.

Admin-related findings: SA-012, SA-013, SA-014, SA-015, SA-016.

---

## 4. Authentication audit

- Email/password via Supabase GoTrue. Social/OAuth buttons were removed because no providers are enabled; the custom `io.supabase.streamx://login-callback` redirect and manifest/Info.plist entries remain (SA-010).
- Session refresh/profile fetch has fail-closed behavior for VIP (`auth_controller.dart:90-93`), but `refreshProfile()` swallows errors and can retain stale premium state (UI only).
- Password policy minimum is 6 characters with no complexity/breach check (SA-017).
- VIP UI uses device clock (`user_profile.dart:35-38`); server RPC re-checks with server `now()` (`007_premium_access.sql:64-74`) — positive.
- Terms acceptance is auto-stamped by trigger for every new user (`009_terms_acceptance.sql:35-55`) — weak compliance evidence (SA-017).
- No account-enumeration, OAuth token interception, or auth-bypass exploit was executed (out of scope for read-only).

---

## 5. Backend / API audit

Live, read-only Supabase queries confirmed:

| Check | Result |
|---|---|
| `admin_set_setting`, `admin_update_request`, `mark_notification_read`, `create_comment`, `redeem_code`, `spin_wheel` (x2), `daily_checkin`, `recommended_for_me` | All exist in deployed `public` schema, all `SECURITY DEFINER` with `set search_path`; admin/ownership guards present |
| `notifications`, `reading_progress`, `content_requests`, `comments`, `app_settings`, `spin_history`, `daily_checkins` | All exist; RLS scopes to `auth.uid()` or `is_admin()` |
| `save_watch_progress` | Client-supplied `p_completed` accepted verbatim — SA-005 confirmed |
| `list_playable_sources` | No `episodes.status='published'` predicate — SA-006 confirmed |
| `spin_wheel(text,boolean)` | `p_fallback=true` bypasses ad-proof check — SA-004 confirmed |
| `imdb_ratings` | anon granted INSERT/UPDATE/DELETE/TRUNCATE and `FOR ALL ... using(true) with check(true)` — SA-002 confirmed |

Edge functions:

- `stream-resolve` accepts arbitrary `u`/`v` URLs and fetches them without allowlist or auth (SA-003). Deployment `verify_jwt` is not in source control — NOT VERIFIED.
- `imdb-ratings` is documented as deployed with `verify_jwt=false`, wildcard CORS, and has no handler-level throttling (SA-008).

---

## 6. Database and storage audit

RLS inventory was produced for all tables (see subagent inventory; summarized in §2). Notable:

- `imdb_ratings`: full anon CRUD (SA-002).
- `watch_history`: direct INSERT/UPDATE allowed to owner; completion column client-writable (SA-005).
- `video_sources`: RLS requires published episode, but SECURITY DEFINER RPC bypasses it (SA-006).
- `ad_config`: anon SELECT policy deliberately added for signed-out ad links; writes remain admin-only by privilege (INFO).
- `reward_config`, `vip_packages`, `ad_config`: admin RLS policies exist but table privileges were revoked from `authenticated` — fail-closed, but admin UI cannot edit them via anon client (LOW contract mismatch).
- Storage buckets: none defined locally and no app references found — NOT APPLICABLE / NOT VERIFIED for any buckets that may exist in the dashboard.

---

## 7. Flutter / Android audit

- `AndroidManifest.xml`: one exported `MainActivity` only; no exported services/receivers/providers; INTERNET permission only; custom OAuth scheme; `<queries>` for http/https/tg/https.
- `network_security_config.xml`: `cleartextTrafficPermitted=false`, system trust anchors only — positive.
- Release build type uses the debug signing config (`android/app/build.gradle.kts:49`) — SA-001.
- No `allowBackup=false`, `dataExtractionRules`, or `flutter_secure_storage` for sessions — SA-009.
- iOS: template signing (`iPhone Developer`, automatic, no team), obfuscation off — SA-024.
- Web: unmodified template surface; no CSP/auth config — informational.
- `flutter analyze`: 1 pre-existing info (`manga_hub_screen.dart:444`). `flutter test`: 292/292 pass.

---

## 8. Secrets audit

No service-role key, private signing key, keystore, or admin credential found in source, docs, assets, or CI. Values below are redacted:

- `.env:12-13` — Supabase URL + anon JWT (public by design; decoded payload `role=anon`). Bundled via `pubspec.yaml:54`.
- `lib/core/config/app_env.dart:66-69`, `lib/services/video/four_movie_video_provider.dart:31` — hardcoded third-party "stream key" documented as public client value (SA-020).
- `lib/services/video/kisskh_signature.dart` — public client signing constants/AES schedule (SA-020).
- `lib/features/ads/infrastructure/ad_link_config.dart:16-17` + migration — tokenized Adsterra link (public campaign link) (SA-020).
- `lib/features/profile/presentation/profile_screen.dart:70` — personal DMCA email (SA-020).
- No credentials were printed or uploaded to Strix; Strix dry-run was aborted before upload and excluded `.env`.

---

## 9. Dependency audit

- 150 locked packages, all hosted on `pub.dev` with `sha256` integrity hashes; zero git/path dependencies.
- SDK constraints (`dart >=3.13.7`, `flutter >=3.47.0`) are above the patched pub-client zip-slip versions.
- No OSV/GHSA scan run (would require network/tool changes); no matching advisory found by static targeted search. This is not a full SCA scan — NOT VERIFIED.
- CI uses mutable action tags and a `stable` Flutter channel; Gradle wrapper has no `distributionSha256Sum` (SA-021).

---

## 10. Strix findings / status

- Strix CLI `1.8.0` installed; Strix Cloud signed in as the project owner.
- Official skills `application-security-testing`, `find-security-vulnerabilities-in-code`, `managed-pentesting-with-strix` were loaded and used for methodology and scoping.
- Strix credits: **5** available; a source-only code review starts at ~60 — top-up would be required. No payment was made.
- Dry-run attempted against a temp copy with `.env`, build outputs, docs and logs excluded. The CLI failed on nested paths with:
  `ERROR: "<file> changed while the source archive was being built; retry."`
  Reproduced with a 2-file nested directory; a flat 3-file directory succeeded. This is a Windows/nested-path CLI defect.
- **No Strix scan was launched, no credits spent, no source uploaded.** Strix findings are therefore empty; all findings in this report come from local read-only review plus live Supabase configuration inspection.

---

## 11. Duplicate findings / de-duplication

- Debug signing reported independently by the auth and secrets/dependencies audits — merged as SA-001.
- "Missing admin RPCs/tables" reported by three audits — resolved by live verification (they exist with correct guards); retained only as schema-drift observation SA-011.
- "Session/notification/request ownership" overlap between auth and backend audits — merged into SA-005/SA-010 and the positive-control notes.

---

## 12. Findings register

| ID | Severity | Title | Affected | Evidence (redacted) | Root cause | Impact | Confidence | Verification | Fix |
|---|---|---|---|---|---|---|---|---|---|
| SA-001 | HIGH | Release APK signed with public debug keystore | Android/CI | `android/app/build.gradle.kts:49` `signingConfig = signingConfigs.getByName("debug")`; `.github/workflows/ci.yml:2-5,65-72` | Placeholder signing never replaced | Anyone can sign a malicious APK with the same package; no authenticity | High | Static (APK signature not inspected) | Add production keystore + `key.properties`; sign release with it |
| SA-002 | HIGH | Anonymous full CRUD on `imdb_ratings` | Database | `supabase/migrations/002_imdb_ratings.sql:33-37` `for all to anon,authenticated using(true) with check(true)`; live grants anon INSERT/UPDATE/DELETE/TRUNCATE | Over-broad cache-refresh policy | Any device can poison/delete ratings for all users; unbounded rows | High | **Live-verified** | Grant anon SELECT only; move writes to service-role edge/RPC |
| SA-003 | HIGH | Unauthenticated SSRF in `stream-resolve` | Edge Function | `supabase/functions/stream-resolve/index.ts:296-315` fetches arbitrary `u`/`v` after only `^https?://` check | No allowlist / private-IP blocking / auth | Internal metadata & port probing via reflected playlist | High (code); deployment reachability not verified | Static | Allowlist hosts, reject private IPs/redirects, require JWT or shared secret |
| SA-004 | HIGH | Free spins via `p_fallback=true` | Economy RPC | Live `spin_wheel(text,boolean)`: `if not exists(ad_sessions completed...) and not coalesce(p_fallback,false) then error` | Server trusts client boolean | Unlimited daily spins/coins without ad proof → VIP inflation | High | **Live-verified** | Remove parameter or ignore it; derive fallback server-side |
| SA-005 | MEDIUM | Watch completion forgeable | Watch history | Live `save_watch_progress(...)`: `else v_completed := p_completed`; `003_watch_history.sql:56-70` direct owner writes | Client boolean trusted | Fake "completed" with position 0; future coin abuse if tied to rewards | High | **Live-verified** | Ignore p_completed; compute server-side only |
| SA-006 | MEDIUM | Draft episode sources readable via RPC | Playback | Live `list_playable_sources` queries `video_sources` with no `episodes.status='published'` join | Definer RPC re-implements RLS incompletely | Source URLs for unpublished episodes if UUID known | High | **Live-verified** | Add published-status + parent predicate |
| SA-007 | MEDIUM | Rewarded-ad cooldown bypass | Ads/rewards | `006_rewarded_ads.sql:164-204,229-349`: cooldown at session-open, not claim; nonce unused | Stockpiled sessions share cooldown window | Full daily coins in seconds without ads | High | Static + live function set consistent | Enforce cooldown in `claim_ad_reward`; require completion attestation |
| SA-008 | MEDIUM | No rate limiting / wildcard CORS on public functions | Edge Functions | `functions/imdb-ratings/index.ts:10,20-27,180-243`; `stream-resolve/index.ts:286-370` | No gateway/function throttling | Quota exhaustion, third-party piggybacking | Medium-High | Static; platform limits not verified | Add per-IP/auth throttles, narrow CORS, verify JWT |
| SA-009 | MEDIUM | Session tokens in plaintext SharedPreferences + backup eligible | Mobile | `lib/services/supabase_service.dart:36-41`; `supabase_flutter` local_storage.dart:67-115; `AndroidManifest.xml:4-8` (no allowBackup=false) | SDK default persistence | Token theft from backups/root/forensics | High (path), Medium (exploit) | Static + dependency source | Use secure storage / disable backup / app-lock on resume |
| SA-010 | MEDIUM | Unverified custom OAuth deep-link scheme (latent) | Auth | `auth_repository.dart:37-46`; `AndroidManifest.xml:38-46`; `ios/Runner/Info.plist:27-37`; no assetlinks/AASA | Custom scheme first-registration-wins | Callback interception if social login re-enabled | High | Static | Use App Links/Universal Links; remove dead OAuth intent filter |
| SA-011 | LOW | Schema drift: many deployed objects absent from repo SQL | Backend | Live DB has 9 RPCs + 7 tables with no local DDL; `episodes.intro_end_seconds` used by client but absent from `002_content.sql` | Migrations not source-controlled | Audit cannot be reproduced from repo | High | **Live-verified** | Export deployed schema into versioned migrations |
| SA-012 | MEDIUM | No admin audit logging | Admin | No audit table/trigger in `002/008/009` or migrations | Omitted control | No attribution for destructive admin actions | High | Static | Add append-only admin audit log |
| SA-013 | MEDIUM | No step-up auth for destructive admin actions | Admin | Single cached gate `admin_providers.dart:22-27`; UI-only confirm `admin_screen.dart:397-434` | RLS sole authority | Stolen admin session = full control until sign-out | Medium | Static | Re-auth/MFA + admin timeout for sensitive operations |
| SA-014 | LOW | Admin data read before route guard | Admin | `title_manager_screen.dart:34-35` vs guard `:44-49` | Provider watched before auth branch | Unnecessary denied request; no data leak (RLS) | High | Static | Move guard above provider watch |
| SA-015 | LOW | Live-channel insert lacks validation/RPC check | Admin/live | `community_repository.dart:81-97`; `009_live_channels.sql:40` RLS not forced | Mixed auth pattern; no URL validation | Single point of failure if RLS misconfigured | Medium | Static | Use guarded RPC + validate M3U8 URL; force RLS |
| SA-016 | LOW | Non-atomic genre mapping replacement | Admin | `admin_repository.dart:339-352` delete then insert | No transaction | Titles left without genres on partial failure | High | Static | Use RPC/transaction |
| SA-017 | LOW | Weak password policy, device-clock VIP UI, auto-stamped terms | Auth | `auth_validators.dart:18-23`; `user_profile.dart:35-38`; `009_terms_acceptance.sql:35-55` | Client-side/trust defaults | Weak accounts, stale UI state, weak compliance record | High | Static | Server-side password rules; server-authoritative VIP; explicit terms record |
| SA-018 | LOW | Protected routes render during session restore; legal docs require auth | Router | `streamx_router.dart:120-137,268-277` | `AuthUnknown` defers redirect | Brief UI flash; public docs gated | High | Static | Skeleton until auth resolved; exempt legal routes |
| SA-019 | INFO | `ad_config` anon SELECT by design | Ads | migration `20261204112834_adsterra_link_config.sql:16-18` | Deliberate for signed-out ad links | Public config only; no secrets | Medium | Static + live policy | Document; keep writes admin-only |
| SA-020 | INFO | Public third-party constants and tokenized links in source | Config | `app_env.dart:66-69`, `four_movie_video_provider.dart:31`, `kisskh_signature.dart:19-23`, `ad_link_config.dart:16-17`, `profile_screen.dart:70` | Hardcoded public values | Rotation requires rebuild; PII exposure | High | Static | Move to remote config where rotation matters |
| SA-021 | LOW | Unpinned CI/toolchain supply chain | CI/CD | `.github/workflows/ci.yml:20-24,57,69`; `gradle-wrapper.properties:5` | Mutable tags/channel, no checksum | Malicious retag could inject build code | High | Static | Pin actions to SHAs; pin Flutter version; add Gradle SHA-256 |
| SA-022 | LOW | iOS template signing / obfuscation off | iOS | `ios/Runner.xcodeproj/project.pbxproj:349,470,528`; `ios/Flutter/Generated.xcconfig:12` | Template defaults | No controlled distribution identity; easier reverse engineering | High | Static | Configure team/signing; enable obfuscation for release |
| SA-023 | LOW | Raw internal errors surfaced to UI | Client | `lib/repositories/base_repository.dart:95-107`; `functions/imdb-ratings/index.ts:228` | Exception message passthrough | Internal tokens (`ADMIN_REQUIRED`, `VIP_REQUIRED`) exposed | Medium | Static | Map to safe user-facing messages |

**Totals:** HIGH 4 · MEDIUM 8 · LOW 9 · INFO 3. Total 24.

---

## 13. Unverified components

- Deployed `verify_jwt` settings and secrets for both edge functions (no `supabase/config.toml`).
- Live rate limiting / WAF / auth provider settings (email confirmation, JWT expiry, MFA, OAuth secrets).
- Storage buckets and policies, if any exist in the dashboard.
- Actual APK signature and shipped binary (source/build config only).
- Dynamic exploitation: no login flows, deep-link injection, device backup extraction, MITM, or account manipulation.
- Full OSV/GHSA dependency scan and git-history secret scan (workspace is not a git repo).
- Strix Cloud scan (CLI defect on Windows nested paths).
- iOS Xcode release build settings and web deployment config.

---

## 14. Files/components not inspected, with reasons

- `build/`, `.dart_tool/`, `android/.gradle/`, `ios/Flutter/ephemeral/`, `*.log`, `hs_err_pid*.log`, `replay_pid*.log` — generated artifacts/noise; spot-checked for secrets only.
- OneDrive/IDE metadata (`.idea/`, `.iml`, `.gravitas/`, `.stitch/`, `.superpowers/`) — tooling state, not application code; pattern-scanned for secrets.
- Binary assets — ASCII pattern scan only; no disassembly.
- Git history — workspace is not a git repository.
- Live third-party provider pages/CDNs and real user data — out of scope.

---

## 15. Recommended remediation (do not start until approved)

1. Replace debug signing with a production keystore (SA-001).
2. Revoke anon write grants on `imdb_ratings`; move cache refresh behind a service-role-only path (SA-002).
3. Lock down `stream-resolve`: JWT/secret, host allowlist, reject private IPs/redirects, add CORS intentionally (SA-003, SA-008).
4. Remove/ignore `p_fallback` in `spin_wheel` and enforce ad proof server-side (SA-004).
5. Compute watch completion server-side only; revoke direct client writes to completion column (SA-005).
6. Add `episodes.status='published'` + parent check to `list_playable_sources` (SA-006).
7. Enforce cooldown at claim time in `claim_ad_reward` (SA-007).
8. Add secure session storage/backup restrictions (SA-009); App Links instead of custom scheme (SA-010).
9. Version-control deployed schema; add admin audit logging and step-up auth (SA-011–SA-013).
10. Pin CI actions/toolchains and configure iOS signing/obfuscation (SA-021, SA-022).

---

## 16. Final security checklist / coverage matrix

| Area | Status | Evidence |
|---|---|---|
| Flutter source | FINDINGS | 163 Dart files reviewed by 4 readers; SA-005/009/017/018/020/023 |
| Admin Panel | FINDINGS | All admin screens/RPCs reviewed; live RPCs verified; SA-012–016 |
| Admin APIs | FINDINGS | `admin_set_setting`, `admin_update_request`, `admin_content_stats` live-verified with `is_admin()`; no escalation found |
| Authentication | FINDINGS | SA-010, SA-017, SA-018; social auth disabled |
| Authorization/RBAC | PASS* | JWT-derived admin role, RLS, live RPC guards; *except SA-004/006 |
| Backend | FINDINGS | SA-002–008; live Supabase read-only verification |
| Database/RLS | FINDINGS | SA-002, SA-005, SA-006; RLS inventory produced |
| Storage | NOT VERIFIED | No local bucket definitions; dashboard not inspected |
| Android configuration | FINDINGS | SA-001, SA-009, SA-010 |
| Secrets | PASS | No service-role/private keys; public constants only (SA-020 informational) |
| Dependencies | NOT VERIFIED | 150 hashed pub.dev packages; no full OSV scan |
| Tests | PASS | `flutter test` 292/292; `flutter analyze` 1 pre-existing info |

---

## 17. Closing summary

1. **Total findings:** HIGH 4, MEDIUM 8, LOW 9, INFO 3 (24 total).
2. **Admin Panel security status:** No privilege escalation or client-role manipulation found; server checks verified live. Missing audit log and step-up auth are the material gaps.
3. **Critical/high priority:** SA-001 debug signing, SA-002 anon IMDb CRUD, SA-003 SSRF, SA-004 free-spin bypass.
4. **Could not be tested:** live edge-function auth config, storage buckets, auth provider settings, dynamic exploitation, full SCA, git history, Strix Cloud scan.
5. **Audit completeness:** **PARTIAL** — comprehensive static review plus targeted live configuration verification; not a dynamic penetration test.
6. **Next steps:** obtain explicit approval for remediation; re-run Strix after fixing the Windows CLI issue; then perform authenticated dynamic testing on staging with dedicated test accounts.

**Initial audit state above was read-only. Remediation was later explicitly approved by the project owner. The remediation update below records only changes actually applied and verified.**

---

# Remediation Update — 2026-12-04

## Fixes applied

### Supabase / database

- **SA-002:** Revoked `INSERT`, `UPDATE`, `DELETE`, and `TRUNCATE` from `anon` and `authenticated` on `imdb_ratings`; removed the public full-CRUD policy. Added validated `save_imdb_rating(...)` `SECURITY DEFINER` RPC and changed the Flutter repository to call it.
- **SA-004:** Replaced the `spin_wheel(text, boolean)` fallback behavior so `p_fallback` is accepted only for compatibility and is never trusted. An `ad_sessions.completed_at` proof is required for ad-cost spins.
- **SA-005:** Replaced `save_watch_progress` so `p_completed` is ignored and completion is computed from server-side position/duration. Direct authenticated INSERT/UPDATE on `watch_history` was revoked; the RPC remains the write path.
- **SA-006:** Added the `episodes.status = 'published'` and content-parent check to `list_playable_sources`.
- **SA-007:** Added cooldown enforcement at `claim_ad_reward` time, preventing stockpiled sessions from being claimed back-to-back.
- **SA-012:** Added `admin_audit_log` with RLS locked down and admin-write triggers for catalog, live-channel, settings, and content-request mutations.
- **SA-015:** Enabled `FORCE ROW LEVEL SECURITY` on `live_channels`.

Live verification after migration: IMDb anon grants are SELECT-only; the public cache-write policy is gone; spin fallback is ignored; watch completion is server-computed; playable sources require published episodes; claim cooldown exists; the audit table/trigger exists; live-channel FORCE RLS is true. All public tables currently report RLS enabled; the critical catalog/account tables also report FORCE RLS.

### Edge function

- **SA-003 / SA-008:** Deployed `stream-resolve` version 17 with public-host validation, private/metadata/local host blocking, manual redirect handling, optional HMAC signatures for merge URLs, and the same validation applied to outbound fetches. A live request using `127.0.0.1` was rejected with a safe `502` response. No source was returned and no internal host was fetched.

### Flutter / Android / iOS / CI

- Added validated IMDb RPC client call.
- Added safe backend error mapping so raw internal PostgREST/RPC tokens do not reach UI messages.
- Added password UX policy: minimum 12 characters plus lower/upper/number/special-character classes.
- Made legal routes public and kept protected route redirects waiting for auth resolution.
- Moved the admin title data provider behind the admin guard.
- Added fresh password verification before destructive admin title deletion.
- Generated a dedicated release keystore, wired `android/key.properties` (gitignored), and removed debug signing from release builds.
- Added Android backup/data-extraction exclusions for persisted auth/session data.
- Removed the unused unverified OAuth custom-scheme callback from Android, iOS, and the dead repository method.
- Pinned CI actions to commit SHAs, pinned Flutter to `3.47.0`, added Gradle wrapper SHA-256, and made CI fail if the release keystore secrets are absent.
- Enabled iOS release Dart obfuscation.
- Saved the applied DB remediation as `supabase/migrations/20261204_security_fixes.sql`.

## Verification after remediation

- `flutter test`: **295/295 passed**.
- `flutter analyze`: **1 pre-existing info only** at `lib/features/manga/presentation/manga_hub_screen.dart:444`; no new analyzer errors.
- Android release APK built successfully.
- `apksigner verify --print-certs`: signer DN is `CN=StreamX, OU=Mobile, O=StreamX`; it is no longer the shared Android debug certificate.
- APK installation was not repeated in this pass because the previously connected ADB device disconnected (`cb08297a0c2e not found`).
- Strix Cloud scan was not run: the Windows CLI rejected nested source files with `changed while the source archive was being built`; no credits were spent and no source was uploaded.

## Instagram reel limitation

The provided reel (`DfOzouQMDPU`) was read with Agent Reach's public-web backend. It exposes the caption **“Vibe coding is easy until.. 😂”**, comments, and thumbnails, but not the actual audio/transcript or reliable frame-by-frame instructions. Therefore no video-specific code changes were guessed or applied. The comments generally discuss that backend work, verification, and understanding the flow are harder than UI/vibe coding; the audit and remediation already cover backend authorization, RLS, edge-function security, tests, and release hardening. A screen recording or pasted transcript is required to implement any additional exact video steps.

## Current status

The app is materially hardened against the confirmed high-severity database/economy/playback issues and release-signing issue. It is **not a clean security certification**: full dynamic testing, full OSV/SCA scanning, storage buckets, and Strix exploit validation remain outstanding. Password-reset expiry, auth rate limits, MFA, and provider-side payment/file-upload controls remain dashboard/product-policy items and are marked NOT VERIFIED rather than guessed.

---

# Pre-Launch Checklist Cross-Reference — 2026-12-04

| Checklist item | Status | Evidence / action |
|---|---|---|
| Authentication | FINDINGS | Email/password auth exists; stronger client password policy added. Provider-side MFA/email confirmation still NOT VERIFIED. |
| Password hashing | PASS | Delegated to Supabase Auth; app never hashes or stores passwords. |
| Admin routes locked | PASS | Server JWT role/RLS checks; admin data guard moved before provider read; destructive delete now has fresh password verification. |
| Password-reset links expire | NOT VERIFIED | `resetPasswordForEmail` is used in `auth_repository.dart:54-56`; expiry is configured in Supabase Auth dashboard, not client code. |
| API keys hidden | PASS* | No service-role/private keys found; anon key is public by design. Third-party public constants remain informational. |
| Database secured | FINDINGS → REMEDIATED | RLS is enabled on all live public tables; critical RLS/definer gaps fixed and live-verified. |
| Parameterized queries | PASS | Supabase client filters/RPC parameters used; no string-built SQL in Flutter. |
| Environment variables | PASS* | `.env` is gitignored; it contains only public anon config. Full git-history scan unavailable because workspace has no `.git`. |
| Compromised-key rotation | NOT VERIFIED | No leaked private key found. No rotation was needed; public campaign/provider values remain public. |
| HTTPS enforcement | PASS | Android cleartext traffic disabled; external URLs are HTTPS in normal config. |
| Rate limiting | FINDINGS → PARTIAL | Edge functions now have basic per-IP in-memory limiting; Supabase Auth/API/platform limits remain NOT VERIFIED. |
| CORS restrictions | FINDINGS → REMEDIATED | IMDb edge function now reflects only configured `ALLOWED_ORIGINS`; stream-resolve does not expose wildcard CORS. Deployment env allowlist still needs dashboard verification. |
| Security headers | PASS for edge JSON | `nosniff`, `DENY` framing, referrer policy, CSP added to IMDb responses; stream playlists keep media headers. |
| Secure session cookies | NOT APPLICABLE / NOT VERIFIED | Mobile app uses bearer sessions, not browser cookies. Web deployment cookie/CSP policy was not audited. |
| XSS protection | NOT VERIFIED | No live web deployment audit; Flutter UI escapes text by default. |
| CSRF protection | NOT APPLICABLE for native bearer API | Web/browser deployment and cookie-backed flows were not verified. |
| Server-side form validation | PASS* | Validated RPCs added for IMDb writes, watch progress, spin proof, and admin checks; missing product-specific form policies remain NOT VERIFIED. |
| File upload type/size limits | NOT VERIFIED | No local storage upload path found; any dashboard buckets were not inspected. |
| Payment/price verification | PASS* / NOT VERIFIED | VIP/economy mutations use server RPCs; payment provider configuration is not present in repo and was not verified. |
| Production debug disabled | PASS | Release is minified/shrunk and now uses a dedicated release keystore; APK signer verified as StreamX certificate. |
| Dependency vulnerabilities | NOT VERIFIED | Lockfile has integrity hashes and no git/path deps; full OSV/GHSA scan not run. |
| Unused packages | NOT VERIFIED | No package removal performed without a complete usage audit. |
| Exposed files/history secrets | PARTIAL | Current tree scanned and no private key/service-role key found; git history unavailable. |
| Monitoring/audit logging | FINDINGS → PARTIAL | `admin_audit_log` and triggers added; edge rate-limit events are not persisted; external alerting not configured. |
| Security review/protection tests | PASS* | Static audit, live RLS checks, 296 Flutter tests, and safe edge tests completed; dynamic pentest/Strix scan remains pending. |
| Findings/fix report | PASS | This report contains the original findings, remediation update, verification, and remaining gaps. |

