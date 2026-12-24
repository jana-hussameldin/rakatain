# Rakatain

[![CI](https://github.com/janahussam1902/rakatain/actions/workflows/ci.yml/badge.svg)](https://github.com/janahussam1902/rakatain/actions/workflows/ci.yml)
[![Web](https://img.shields.io/badge/web-live-22564C)](https://janahussam1902.github.io/rakatain-website/)

Quran and daily worship companion for Android, iOS and the web, built with Flutter. It works offline first: the mushaf, prayer times, adhkar, habits and memorization all run on the device, and an account only adds sync and community features.

## About the author

**Jana Hussam** is a software engineer focused on AI solutions and business systems, with a B.Sc. in Computer Science (AI specialization) from the Arab Open University, Egypt.

## Requirements

- Flutter stable (3.35 or newer; checked against 3.47)
- Android Studio with the Android SDK, and JDK 17
- A Mac with Xcode, or a cloud Mac such as Codemagic, for iOS builds

## Run

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Without configuration the app runs in device-only mode. To enable accounts, sync and the community features, create a Supabase project and run with your keys:

```bash
cp config/example.json config/dev.json
flutter run --dart-define-from-file=config/dev.json
```

## Project layout

```
lib/
  app/            application shell, routes, providers, notification and alarm routing
  core/
    content/      read-only content: mushaf, hadith table, lessons
    data/         AppStore (all user data) and the sync service
    db/           encrypted SQLite store and forward-only migrations
    domain/       pure logic: prayer schedule, hijri, khatma, spaced review, intent matching
    platform/     contracts for device features and their implementations
    theme/, ui/   design tokens and the shared widget kit
  features/       one folder per product area
assets/content/   bundled religious content (see docs/CONTENT_REVIEW.md)
supabase/         database migrations and edge functions
```

## Architecture

```mermaid
flowchart LR
  UI[features/*] --> P[Riverpod providers]
  P --> S[AppStore]
  P --> C[Bundled content]
  P --> X[Platform services]
  S --> DB[(SQLCipher on device / IndexedDB on web)]
  S -. outbox, never private tables .-> Sync[Sync service]
  Sync --> SB[(Supabase: Postgres + RLS)]
  X --> Edge[Edge functions: rafiq, broadcast, circles, ...]
  Edge --> SB
```

Screens never touch storage or the network directly. Each device feature (notifications, alarms, audio, location, offline copies) is an interface in `core/platform/services.dart` with one implementation for devices and one for the browser, chosen once at start-up.

## Offline

The mushaf text, adhkar, duas and hadith ship inside the app, so reading never needs a connection (tafsir is fetched when opened). Settings › "القرآن من غير نت" adds the rest:

- **Recitation.** Surahs are saved per reciter (single surahs, Juz' Amma, a short favourites set, or all). Devices keep files in the app's support folder; the browser keeps them in Cache Storage.
- **The web app itself.** CI writes `offline-manifest.json` listing every file of the build. Saving copies them into Cache Storage, and `web/sw.js` answers from there only when the network fails, so online visits always get the latest deploy. The worker also answers ranged audio requests, which Safari needs to play saved verses.

## Tests

```bash
flutter test --coverage
```

| Suite | Covers |
|---|---|
| `test/domain` | prayer schedule, hijri dates, khatma and memorization planning, Arabic normalization |
| `test/db` | the SQL subset used by the web store |
| `test/data` | AppStore behaviour: khatma progress, reading logs, settings, saved recitations |
| `test/content` | integrity of bundled content: mushaf fingerprint, verse references, hadith grading, every dua and daily line resolves, flow evidence slices, surah facts recomputed from the mushaf, Rafiq's subject index and its routes |

CI runs analysis and tests first; the Android, iOS and web builds only start when they pass.

## Messages to everyone

An admin can send a dua or a short message to every user from Settings › "ابعت لكل الناس". It appears as a card on the home screen and in the inbox, shows once as a notification on the next launch, and can be emailed to users who have not opted out.

1. Run the migrations, including `20261206000000_broadcasts.sql`.
2. Deploy the function: `supabase functions deploy broadcast`.
3. Make an account admin (SQL editor):
   ```sql
   insert into public.admins (user_id) select id from auth.users where email = 'you@example.com';
   ```
4. Optional email: `supabase secrets set RESEND_API_KEY=... BROADCAST_FROM="Rakatain <hello@your-domain>"`. Without them, messages are delivered in the app only.

Notifications while the app is closed need a push service (FCM for devices, Web Push for browsers); today the notice is raised when the app next opens.

## Principles the code enforces

- **Religious text comes from data, by id.** Verses are read from the bundled mushaf by surah and ayah, and every verse and hadith shown carries its reference. The SHA-256 of every ayah of the bundled mushaf, concatenated in order with no separator, is kept in `docs/quran.sha256` and checked by the content tests.
- **"Agreed upon" is computed.** A hadith shows as agreed upon only if its sources include both Sahih collections. Weak narrations are not displayed.
- **Private stays on the device.** Repentance notes, personal duas, kin lists and children's progress are never added to the sync outbox.
- **Default deny on the server.** Every table has row level security, users can only reach their own rows, and deleting an account removes all of them.
- **The model never writes scripture.** Fixed commands are matched on the device. The optional gateway returns verse numbers only, and replies that quote text are rejected.

See [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) before publishing, and [SECURITY.md](SECURITY.md) to report a vulnerability.

## Licence

Copyright (c) 2026 Jana Hussam. All rights reserved. Third-party notices are in [NOTICE.md](NOTICE.md).
