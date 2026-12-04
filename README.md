# StreamX

**StreamX** is a Flutter-based anime, movie, series and manga streaming application built for a clean, fast and organized entertainment experience.

The project combines a Google Stitch-inspired dark UI with Supabase-backed authentication, catalog data, playback routing, rewards, premium access, manga reading and an admin content workflow.

> StreamX is an independent open-source project. Always use content sources and upstream services only when you have the right to access them in your region.

## Why StreamX?

StreamX is designed to keep the viewing experience in one place instead of splitting users across multiple interfaces:

- Browse anime, movies, series and regional content from one home screen.
- Continue watching with saved progress.
- Choose available language and quality sources where upstream metadata supports it.
- Read manga with a dedicated reader experience.
- Earn rewards through server-validated daily rewards and ad flows.
- Unlock premium access through server-side VIP redemption.
- Use admin tools to manage catalog titles, seasons, episodes and sources.
- Keep the UI responsive with cached content, loading states and graceful offline fallbacks.

## Main features

### Streaming and catalog

- Stitch-style dark UI for home, details, search, player and profile screens.
- Anime, movie, web-series, regional and live-content shelves.
- Episode, season and source management.
- Playback adapters for the configured upstream providers, including AnimeSalt, AnimeWorld India, 4Movie and KissKH.
- Official YouTube player route for licensed YouTube uploads.
- Short-lived upstream playback URLs are handled as runtime values rather than displayed in normal source badges.

### Manga

- MangaDex and additional catalog adapters.
- Search, filtering, reading progress and reader layout controls.
- Zoom/grid improvements for a more comfortable reading experience.

### Accounts, rewards and premium

- Supabase email/password authentication.
- Auth sessions persisted through platform secure storage (Android Keystore/iOS Keychain via `flutter_secure_storage`).
- Daily check-in and reward flows backed by server-side RPCs.
- Adsterra link-ad configuration with Supabase remote fallback and cooldown controls.
- Redeem codes are stored as SHA-256 hashes, protected by expiry, atomic row locks, unique per-user redemption constraints and failed-attempt lockout.
- Premium and coin mutations are server-side; the mobile client cannot directly award coins or premium days.

### Admin workflow

- Server-backed admin role checks.
- Content, season, episode, source and category management.
- Live-channel and app-setting management where enabled by the backend.
- Admin audit log triggers for important catalog/settings changes.
- Fresh password verification before destructive title deletion.

## Security posture

StreamX is security-hardened, but it is **not a security certification** and no app can honestly promise absolute safety.

Current verified controls include:

- RLS enabled across the live public Supabase tables.
- FORCE RLS on the critical catalog, account, reward and source tables.
- Server-side RPC validation for rewards, VIP, playback and redeem-code operations.
- No Supabase service-role key in the Flutter client or public repository.
- Secure auth session storage instead of plain SharedPreferences.
- Android backup exclusions for persisted auth/session data.
- Release signing with a dedicated keystore; the keystore itself is never published.
- HTTPS/cleartext hardening and SSRF protections in the stream resolver.
- Public GitHub secret-pattern scan completed for the current repository snapshot.
- 296 Flutter tests passing in the audited workspace.

Read [`SECURITY_AUDIT_REPORT.md`](SECURITY_AUDIT_REPORT.md) for the complete findings, fixes, verification evidence and remaining dashboard-dependent checks.

## Download the APK

The latest Android APK is published on the GitHub Releases page:

**[Download StreamX releases](https://github.com/kt1268676-source/streamx-app/releases)**

Install only APKs downloaded from the official repository owner/release page. Android may show an unknown-source warning for GitHub-distributed APKs; review the release certificate and source before installing.

## Local development

### Requirements

- Flutter SDK compatible with the version declared in `pubspec.yaml`.
- Android Studio/Android SDK for Android builds.
- A Supabase project configured for this application.

### Setup

1. Copy the example environment file:

```bash
copy .env.example .env
```

2. Fill only public client configuration in `.env`:

```text
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-public-anon-or-publishable-key
```

Never place a Supabase service-role key, private API token, keystore password or signing secret in Flutter, `.env.example`, GitHub, or the APK.

3. Install dependencies and verify:

```bash
flutter pub get
flutter analyze
flutter test
```

4. Run locally:

```bash
flutter run
```

Supabase migrations under `supabase/migrations/` and SQL source under `supabase/schema/` must be reviewed and applied through an authorized deployment workflow.

## Release build

Release signing is secret-based and intentionally excluded from Git:

```text
storeFile=app/release-keystore.jks
storePassword=<secret>
keyAlias=streamx
keyPassword=<secret>
```

Create/configure these values locally or through CI secrets, then run:

```bash
flutter build apk --release
```

The repository CI workflow fails if required Android release-signing secrets are missing.

## Public-source rules

The repository intentionally excludes:

- `.env`
- `android/key.properties`
- `*.jks`, `*.keystore`, `*.p12`, `*.pem`
- `google-services.json` and `GoogleService-Info.plist`
- build output and local workspace metadata
- Supabase service-role keys and other private credentials

The Supabase anon/publishable key is a public client key by design. Its safety depends on server-side RLS and RPC authorization—not on hiding the value.

## Responsible use

Only test, deploy or access systems and upstream services that you own or are explicitly authorized to use. Do not use StreamX or its adapters to bypass access controls, copy protected content, or access private accounts.

For security reports, avoid public disclosure of credentials or personal data. Open a private report with reproduction steps and redacted evidence.

## License

Add the project license before wider redistribution. Upstream provider terms, content licenses and third-party trademarks remain the responsibility of the distributor.
