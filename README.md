# StreamX

**StreamX** is a Flutter-based anime, movie, series and manga streaming app with a clean, fast and organized entertainment experience.

## Features

- Browse anime, movies, web series, regional and live content from one home screen.
- New content sources: MyAnimes, MyAsianTV, 7Movies, Cinejoy and Atlantic, alongside the existing providers.
- Multiple language and quality options where the upstream supports them.
- Continue watching with saved progress.
- Manga catalog, search, reading progress and a comfortable reader.
- Daily rewards, ad flows and premium redemption.
- Admin tools to manage catalog titles, seasons, episodes and sources.
- Responsive UI with cached content, loading states and offline fallbacks.

## Download

**[Download the latest StreamX APK](https://github.com/kt1268676-source/streamx-app/releases)**

Install only APKs from the official repository release page. Android may show an unknown-source warning for APKs installed outside the Play Store.

## Local development

Requirements: Flutter SDK (see `pubspec.yaml`), Android SDK, and a Supabase project configured for the app.

```bash
copy .env.example .env
flutter pub get
flutter analyze
flutter test
flutter run
```

Fill in only the public client configuration in `.env`. Apply the SQL under `supabase/` through your own deployment workflow.

Release build:

```bash
flutter build apk --release
```

## License

Add the project license before wider redistribution. Upstream provider terms and content licenses remain the responsibility of the distributor.
