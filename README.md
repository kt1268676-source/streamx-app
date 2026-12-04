# StreamX

Flutter streaming app with Supabase-backed authentication, catalog, playback, rewards, premium access, manga, community and admin workflows.

## Security status

This repository is prepared for public source review:

- Supabase anon/publishable configuration is loaded from `.env`; no service-role key belongs in the app.
- Auth sessions use secure platform storage (`flutter_secure_storage`).
- Database authorization is enforced with RLS and server-side RPC validation.
- Redeem codes are stored as SHA-256 hashes, are atomic under row locks, support expiry, and lock repeated invalid attempts.
- Release signing files, `.env`, build output and local workspace metadata are ignored.
- Read `SECURITY_AUDIT_REPORT.md` before deploying. It contains verified fixes and items that still require dashboard/provider verification.

## Local setup

1. Install Flutter (Dart SDK constraint is declared in `pubspec.yaml`).
2. Copy `.env.example` to `.env`.
3. Fill only public client values: `SUPABASE_URL` and `SUPABASE_ANON_KEY`/publishable key. Never add a Supabase service-role key to Flutter or commit `.env`.
4. Run:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

The Supabase migrations under `supabase/migrations/` and SQL source under `supabase/schema/` must be reviewed and applied through an authorized deployment workflow.

## Release build

Release signing is intentionally secret-based. Do not commit `android/key.properties` or any keystore. Configure these locally or in CI secrets:

```text
storeFile=app/release-keystore.jks
storePassword=<secret>
keyAlias=streamx
keyPassword=<secret>
```

Then run:

```bash
flutter build apk --release
```

## Source adapters

AnimeSalt, AnimeWorld India and 4Movie adapters are retained in the source tree. Their upstream availability and licensing must be checked before distribution. Provider credentials or server-only secrets must not be placed in the client.

## Responsible security reporting

Do not test production accounts or third-party services without written permission. Report security issues privately to the project owner with reproduction steps and redacted evidence.
