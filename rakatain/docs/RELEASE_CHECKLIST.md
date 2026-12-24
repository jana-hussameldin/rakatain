# Release checklist

The code cannot settle these. Each needs a person or an account.

## Must happen before anyone outside the team installs it

- [ ] Religious reviewer signs off every item in `docs/CONTENT_REVIEW.md`, including hadith numbers and wording.
- [ ] Quran text licence confirmed. The bundled text was compared letter by letter, with diacritics, against the King Fahd Complex Hafs edition (KFGQPC v13): all 6236 verses match.
- [ ] Tafsir licence confirmed with the King Fahd Complex for al-Tafsir al-Muyassar (now complete, 6236 entries).
- [ ] Rights confirmed for each reciter in `lib/core/content/reciters.dart`, and a sample of each reciter's audio listened to. The edition names and bitrates need checking on a device.
- [ ] Written permission from mp3quran.net to stream and offer downloads of its recordings inside the app, or replace `RecitationLibrary.catalogUrl` with a source that grants it. No licence statement was found on the site.
- [ ] Licences for al-Tafsir al-Wasit and the Saheeh International translation. Al-Wasit is fetched per surah from a public GitHub mirror (`WasitTafsir` in `lib/core/platform/tafsir_source.dart`); move it to our own storage before launch.
- [ ] Al-Azhar review: submit the content to Majma al-Buhuth al-Islamiyya for the mushaf and religious content permit before calling it approved anywhere in the app or store listing.
- [ ] Lawyer reviews privacy policy, child consent text, Egyptian data law 151/2020, and fatwa law 86/2025. The app gives no fatwas: questions are answered from reviewed content and referred to Dar Al-Ifta (107) and the Al-Azhar fatwa centre (19906).
- [ ] Security review against OWASP MASVS.

## Accounts and keys

- [ ] Supabase: apply `20261204000000_habit_options.sql` (habit amounts and lengths sync).
- [ ] Supabase: apply `20261202000000_circles.sql` and deploy the `circles` function; redeploy `rafiq` (it now returns an app route).
- [ ] Supabase: create staging and production projects, run `supabase db push`, deploy functions, set secrets: `CEREBRAS_API_KEY`, `GROQ_API_KEY`, `OPENROUTER_API_KEY`.
- [ ] Read each AI provider's current terms, confirm model names, then enable rows in `ai_providers`.
- [ ] Google sign-in configured in Supabase. Allowed redirect URLs: `com.rakatain.app://login-callback` plus each web address the site is served from. Apple sign-in needs a paid Apple developer account; once configured, build with `--dart-define=APPLE_SIGN_IN=true` to show its button.
- [ ] Supabase Auth email: OTP length 6, OTP expiry 10 minutes, and the "Magic Link" email template shows `{{ .Token }}` so users receive a code, not only a link.
- [ ] Supabase Auth sessions: leave "Time-box user sessions" and "Inactivity timeout" off, so users stay signed in until they sign out; refresh token rotation on.
- [ ] Supabase Auth rate limits left on, custom SMTP configured (the built-in sender is limited to a few emails per hour), and CAPTCHA enabled before public launch.
- [ ] Android signing: `android/key.properties` with `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
- [ ] Apple Developer account, bundle id `com.rakatain.app`, signing on the Mac or Codemagic.

## Must be tested on real devices

- [ ] Fajr alarm: seven days in a row on iPhone, Samsung, Xiaomi and Oppo, with the phone locked and on silent.
- [ ] Prayer times within a minute of an official source in 20 cities.
- [ ] Qibla in three cities with a known bearing.
- [ ] "Identify the verse" with a mosque recording, a radio recording and a phone video, on Android and iPhone; Arabic speech recognition quality varies by device.
- [ ] Android home screen widget on Samsung, Xiaomi and Pixel: next prayer rolls over by itself between app launches.
- [ ] iOS widget: add a WidgetKit extension target in Xcode with an App Group, then wire `HomeWidgetBridge` on iOS. Not built yet.
- [ ] Memorial khatma and friend circles with three accounts on three phones: claim, release, finish, next round, leave.
- [ ] Full-surah streaming and offline downloads from the recitations library, including a download interrupted by airplane mode.
- [ ] Verse story image shares to Instagram, WhatsApp and TikTok; the daily verse notification opens the right verse.
- [ ] Verse audio in background and on the lock screen. iOS builds have never been compiled yet.
- [ ] Google Play policy declarations for exact alarms and full-screen intent.
- [ ] Play Console > App content: "Contains ads" = No, "Advertising ID" = No. The app ships no ad, analytics or tracking SDK; `test/release/no_ads_test.dart` fails the build if one is added, and the manifest strips the advertising ID permission.
- [ ] Upgrade from the previous version keeps all data.
- [ ] Sign-in: email code, wrong code five times, expired code, resend after 60 seconds, Google and Apple, sign out then sign in with a different account on the same phone (the first account's data must not appear or upload).

## Not built, by decision

| Screen | Why |
| --- | --- |
| WhatsApp follow-up | Business API is paid |
| Screen-time nudges, verse before opening an app | Needs Apple and Google approval first; screen explains this |
| Auto-silence at the mosque | Needs special permissions and field testing |
| Live maqraa calls and live streams | Need paid infrastructure, supervision and legal review; screen lists reviewed volunteers only |
| Tajweed and pronunciation scoring | Needs a tested on-device model; the app compares words only and says so |
| Voice gift, sign language, read-the-screen voice mode | Need recorded content or further platform work |
| Adhan recording | Needs a licensed recording; the system notification sound is used for now |

## Web build (installable from the browser)

- [ ] The `web` job publishes the build to the `gh-pages` branch of the separate `rakatain-website` repository (deploy key secret `RAKATAIN_WEBSITE_DEPLOY_KEY`), served at `https://<user>.github.io/rakatain-website/`.
- [ ] Vercel: import the `rakatain-website` repository, production branch `gh-pages`, framework preset "Other", no build command, output directory `.`. Headers come from `vercel.json` in the build.
- [ ] The build works from a domain root or a sub-path: `index.html` sets its base from the page address, so one build serves both Vercel and Pages.
- [ ] Repository secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY` set, or the web build ships without accounts.
- [ ] Web reminders (OneSignal, no backend of ours): create a OneSignal Web app for `https://rakatain-website.vercel.app` with the Custom Code setup, then set repository secrets `ONESIGNAL_APP_ID` and `ONESIGNAL_API_KEY`. Set the same two as Vercel environment variables: `web/api/notices.js` schedules each browser's own reminders (prayer times, habit, comeback nudge) from the plan the app sends. The site build stamps the app id into `index.html`; `.github/workflows/reminders.yml` schedules each day's reminders at 20:00 Cairo, and can send a test reminder from the Actions tab. iPhone receives them only from the home-screen app (iOS 16.4 or later).
- [ ] Supabase Auth > URL Configuration: Site URL is the main web address (Vercel), and both the Vercel and Pages URLs are in Redirect URLs, or sign-in from the web build is rejected.
- [ ] mp3quran catalogue loads in the browser (needs CORS on their API); if blocked, serve the catalogue from our own storage.
- [ ] Known web limits, by design: no scheduled notifications or Fajr alarm, no offline surah downloads, no home screen widget, no compass. Data is stored in the browser's IndexedDB, not in an encrypted file; private spaces are not behind a device lock.
- [ ] iPhone: open the link in Safari, Share > Add to Home Screen. Home-screen web apps keep their data; a site only opened in a Safari tab can have its storage cleared by iOS after a period without use.
