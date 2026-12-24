# Adding push notifications later (not implemented)

Push is **not** in this build. There is no Firebase project, and adding
`firebase_messaging` without `google-services.json` fails the Android build at
the `com.google.gms.google-services` plugin step, so nothing here depends on it.

Everything that has to arrive on time today is scheduled on the device
(prayer times, adhan, Fajr, daily verse, reminders). Push is only worth adding
for things the device cannot know: a broadcast from Jana, a community message,
a circle update. Prayer times must stay local: a pushed adhan depends on a
network, a server clock and a token, and it is late by definition.

## Ordered steps

1. **Create the Firebase project.** Name it `rakatain`, and do not enable
   Analytics or Crashlytics yet (each one adds data-safety declarations).
2. **Register the Android app.** Package name must be exactly
   `com.rakatain.app`. Add the SHA-1 and SHA-256 of the release keystore (the
   one `android/key.properties` points at) if Google sign-in is to keep working;
   Firebase uses them for the OAuth client.
3. **Download `google-services.json`** into `android/app/`. It is not secret in
   the "can be used to send messages" sense (sending needs the service account),
   but the repository is public: keep the file out of git and inject it from a
   CI secret instead. Add it to `.gitignore` and to the release workflow.
4. **Wire the Gradle plugin.** In `android/settings.gradle.kts` add
   `id("com.google.gms.google-services") version "4.4.2" apply false`, and in
   `android/app/build.gradle.kts` apply it in the `plugins` block after the
   Flutter plugin. The plugin fails the build loudly when the JSON is missing,
   which is the intended behaviour: a build without it cannot receive push.
5. **Add the packages.** `firebase_core` and `firebase_messaging` in
   `pubspec.yaml`. Nothing else is needed; `flutter_local_notifications` is
   already there and is what draws the notification.
6. **Initialise in `main`**, after `WidgetsFlutterBinding.ensureInitialized()`
   and before `runApp`, wrapped so a missing config leaves the app working:
   `await Firebase.initializeApp();`. Keep it inside a `try`/`catch` so the web
   build and a key-less build still start.
7. **Ask for permission at the right moment.** `POST_NOTIFICATIONS` is already
   declared and is already requested on the permissions screen. Do not ask a
   second time on launch.
8. **Handle the token.** `FirebaseMessaging.instance.getToken()` plus
   `onTokenRefresh`, stored per signed-in user (a `push_tokens` table with
   `user_id`, `token`, `platform`, `updated_at`). Delete the row on sign-out and
   on account deletion, and remove stale tokens when FCM answers
   `UNREGISTERED`.
9. **Background handler.** A top-level function annotated
   `@pragma('vm:entry-point')` registered with
   `FirebaseMessaging.onBackgroundMessage`. It must be pure: no widget, no
   Riverpod container. It only shows a notification through
   `flutter_local_notifications` on the existing channels (`adhan`, `daily`,
   `reminders`), so taps land in the same `onDidReceiveNotificationResponse`
   path the app already has.
10. **Send from Supabase.** A Postgres function or edge function holds the
    service account JSON as a Supabase secret and calls FCM HTTP v1
    (`https://fcm.googleapis.com/v1/projects/<project>/messages:send`) with an
    OAuth token from the service account. Never put the service account in the
    app. Reuse the existing `broadcasts` table so a message is one row and the
    in-app inbox stays the source of truth.
11. **iOS.** Upload an APNs auth key (.p8) to Firebase, enable the Push
    Notifications capability in Xcode (adds `aps-environment`), and add
    `UIBackgroundModes` → `remote-notification` only if silent pushes are
    actually used. This needs Xcode and a paid Apple developer account; it
    cannot be done from this repository alone.
12. **Test the four states** before shipping: foreground, background, killed,
    and Doze (phone idle overnight). Killed-state delivery on Xiaomi, Oppo and
    Samsung is the one that fails most: the battery guidance already in the app
    covers it.

## Data-safety declarations this will require

Filling in Google Play's Data safety form after push is added:

- **Device or other IDs** — collected. The FCM registration token. Not shared
  with third parties for advertising, not used for tracking. Purpose: app
  functionality (delivering notifications). Encrypted in transit.
- **Data deletion** — the token is deleted when the account is deleted and when
  the user signs out. The existing in-app account deletion path must be extended
  to delete `push_tokens` rows; declare "users can request data deletion".
- **Data is encrypted in transit** — yes (FCM uses TLS).
- **No advertising or tracking** — the manifest already strips
  `com.google.android.gms.permission.AD_ID`; keep that removal, and do not add
  Firebase Analytics or Crashlytics without revisiting this form.
- **Privacy policy** — add one line naming Firebase Cloud Messaging as the
  delivery service and saying the token is a device identifier, not a phone
  number or email.
- **Play Console → App content** — nothing new is required for FCM itself. Push
  does not need `USE_EXACT_ALARM`, which is why this build removed it.

## What must not change

- Prayer times, the adhan and Fajr stay device-scheduled. Push is a second
  channel for server-originated messages only.
- No `USE_EXACT_ALARM` in the merged manifest. The widget needs no exact alarm
  (`setAndAllowWhileIdle` plus the widget's own chronometer), and the adhan uses
  `SCHEDULE_EXACT_ALARM` with the consent screen already on the permissions
  page.
