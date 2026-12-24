# Widget and notification changes

Scope: the home-screen widget and notification reliability. Nothing under
`lib/features/rafiq/`, `web/` or `supabase/functions/rafiq` was touched.

Every file below is included in `widget-changes.zip` at its path relative to the
project root. **No file needs to be deleted.** No package was added, and
`pubspec.yaml` is unchanged.

## Files

### Android: widget

**`android/app/src/main/kotlin/com/rakatain/app/PrayerWidgetProvider.kt`** (rewritten)

- `WidgetData` parses the new payload: `version`, `locationLabel`,
  `calcMethod`, `prayers[{name, at}]` and the verse. A payload with an older
  `version` is ignored rather than read as if current.
- Times are formatted here, at render, with `java.time` in
  `ZoneId.systemDefault()` (`clockText`). That is the fix for the wrong clock
  time after a timezone or daylight-saving change: the app no longer sends
  formatted text.
- `next(now)` picks the first prayer after now from fourteen days of data, so
  the widget cannot run out of entries after 48 hours.
- `RemoteViews.setChronometer` + `setChronometerCountDown` on
  `R.id.widget_countdown`, base `SystemClock.elapsedRealtime() + (prayerEpoch - now)`.
  Ticks with no wakeups and no CPU. `minSdk` is 24, so the API-24 method is
  always available.
- `BasePrayerWidget` is shared by both sizes; `PrayerWidgetProvider` is the 4x2,
  `PrayerWidgetSmallProvider` is the 2x2.
- `WidgetAlarms` arms one `AlarmManager.setAndAllowWhileIdle(RTC_WAKEUP, prayer + 2s)`
  alarm, cancels it when no widget is placed, and is re-armed by every render.
  No exact-alarm permission is involved.
- Tap: `PendingIntent` to `MainActivity` with `putExtra("route", "/prayer/log")`,
  which Flutter reads as the initial route.
- The push path (`BasePrayerWidget.save`) now redraws every widget of both sizes
  and re-arms the boundary alarm.
- Kept: the verse of the day, but only in the 4x2 layout.

**`android/app/src/main/kotlin/com/rakatain/app/WidgetReceivers.kt`** (new)

- `WidgetAlarmReceiver`: the prayer boundary. Redraws, which re-arms for the
  following prayer.
- `WidgetSystemReceiver`: `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET`,
  `TIMEZONE_CHANGED`, `DATE_CHANGED`, `QUICKBOOT_POWERON`. All redraw and
  re-arm. A timezone change is what makes the pre-formatted-time bug visible;
  the redraw now reformats the same instants in the new zone.

**`android/app/src/main/kotlin/com/rakatain/app/WidgetConfigureActivity.kt`** (new)

- The configure step for `widgetFeatures="reconfigurable"`. It accepts the
  placement (`RESULT_OK` with `EXTRA_APPWIDGET_ID`) and opens `/widgets`, which
  is where the card is explained and refreshed. With
  `configuration_optional`, launchers on Android 12+ may skip it.

**`android/app/src/main/kotlin/com/rakatain/app/MainActivity.kt`** (rewritten)

- `rakatain/widget`: payload cap raised from 16 KB to 64 KB (fourteen days with
  Arabic names is a few KB), calls `BasePrayerWidget.save`.
- `onNewIntent` forwards `route` to Dart on `rakatain/widget` as `open`, so a tap
  on a running app goes to the prayer screen instead of staying put. Cold start
  needs nothing extra: Flutter reads the same `route` extra.
- New `rakatain/system` channel: `exactAlarms`, `batteryRestricted`, `maker`,
  `openBatterySettings`. `openBatterySettings` tries the Xiaomi, Oppo/Realme and
  Samsung battery/autostart screens, then Android's battery-optimisation list,
  then the app's system settings page.

**`android/app/src/main/res/layout/prayer_widget.xml`** (rewritten) — 4x2: place
label, next prayer, its clock time, countdown chronometer, the five times of the
day, verse and reference.

**`android/app/src/main/res/layout/prayer_widget_small.xml`** (new) — 2x2: place
label, next prayer, its clock time, countdown chronometer.

**`android/app/src/main/res/xml/prayer_widget_info.xml`** (changed) — 4x2:
`targetCellWidth/Height 4/2`, `previewLayout`, `description`, `configure`,
`widgetFeatures="reconfigurable|configuration_optional"`, `updatePeriodMillis`
kept at 30 minutes as the last layer.

**`android/app/src/main/res/xml/prayer_widget_info_small.xml`** (new) — the same
for 2x2.

**`android/app/src/main/res/values/strings.xml`** (changed) — names and
descriptions for both sizes.

### Android: manifest

**`android/app/src/main/AndroidManifest.xml`** (changed)

- **Removed** `<uses-permission android:name="android.permission.USE_EXACT_ALARM"/>`.
  Play grants `USE_EXACT_ALARM` only to alarm-clock and calendar apps; a Quran
  companion does not qualify, and a submission carrying it can be rejected or
  pulled. Nothing in the app needs it now: the widget's countdown ticks inside
  the widget and its boundary alarm uses `setAndAllowWhileIdle`.
- **Added** `<uses-permission android:name="android.permission.USE_EXACT_ALARM" tools:node="remove"/>`
  so a plugin that ships its own declaration cannot merge it back in.
- **Changed** `SCHEDULE_EXACT_ALARM` from `android:maxSdkVersion="32"` to a plain
  declaration. With the cap, Android 13+ had no exact-alarm permission at all:
  the consent screen she already shows could not grant anything, and the app
  only appeared to work because `USE_EXACT_ALARM` was there.
- **Added** the two widget receivers with their `appwidget.provider` metadata,
  the configure activity, `WidgetAlarmReceiver` and `WidgetSystemReceiver`.
- Unchanged: `USE_FULL_SCREEN_INTENT` (the Fajr alarm still uses it through the
  `alarm` package), the notification boot receiver, and the rest.

### Dart

**`lib/core/platform/home_widget.dart`** (rewritten)

- `WidgetPrayer(name, at)` replaces `(name, time, at)`; the payload is
  `{version: 2, locationLabel, calcMethod, prayers: [{name, at}], verse, ref}`.
- `HomeWidgetBridge.payloadVersion` must match `WidgetData.VERSION` in Kotlin.
- `initialRoute()` reads `platformDispatcher.defaultRouteName`; `listenRoutes()`
  receives the warm-start route on the same channel.

**`lib/features/tools/widget_screen.dart`** (rewritten)

- Pushes fourteen days instead of two, plus the place label and the calculation
  method. Signature includes the label and method, so a changed place or method
  re-pushes.
- The fourteen days are cached per day/place/method: this runs on every home
  screen rebuild and each day is an astronomical calculation.
- The preview card now shows the countdown and the place, matching the widget.

**`lib/features/home/home_screen.dart`** (changed)

- Wires the widget's route: `HomeWidgetBridge.initialRoute()` on launch and
  `listenRoutes` for a tap while running, both opened with `openRoute`, so the
  app lands on `/prayer/log`. Guarded so it fires once per route.

**`lib/core/platform/device_services.dart`** (changed)

- `schedule()` drops times already past (the plugin throws on them) and falls
  back to `AndroidScheduleMode.inexactAllowWhileIdle` if the exact attempt
  throws, instead of failing.
- `requestPermission()` treats notification permission and exact-alarm
  permission as two separate grants: a refused or missing exact-alarm screen no
  longer affects the reported notification result.
- The adhan notification is now `AndroidNotificationCategory.alarm`; before,
  `LocalNotice.fullSound` was set on every adhan and never read.
- `exactAlarmsAllowed()`; `batteryGuidance()` and `openBatterySettings()`
  delegate to `battery_guidance.dart` (below).
- The alarm service ignores an alarm time already past.

**`lib/core/platform/reminders.dart`** (changed)

- `replanAll` runs each planning step in its own `try`/`catch`. One failure used
  to abort every group after it, which is how a single refused exact alarm could
  leave most reminders unplanned.
- `planFajrAlarm` clears leftover notification ids and, when the alarm clock
  path fails, schedules a loud adhan notification at the same minute instead of
  losing the Fajr wake-up.
- `planQiyam` has the same fallback.

**`lib/core/platform/battery_guidance.dart`** (new) — `BatteryGuidance`, the
`batteryAdviceFor` copy for Xiaomi/Redmi/Poco, Oppo/Realme/OnePlus and Samsung,
and `readBatteryGuidance()` / `openBatterySettings()` over the `rakatain/system`
channel. No `dart:io` import, because the settings screen that shows it is also
built for the web.

**`lib/core/ui/battery_card.dart`** (new) — `BatteryCard`, the amber card with
the maker's instructions and an "open battery settings" button. Draws nothing
when the phone does not need it or the question cannot be asked. Exposes
`batteryGuidanceProvider`.

**`lib/features/settings/settings_screens.dart`** (changed) — `BatteryCard` at
the top of the notification settings screen, above the reminder toggles.

**`lib/features/prayer/permissions_screen.dart`** (changed) — `BatteryCard` right
after the notifications card, shown only once notifications are granted.

**`lib/l10n/app_ar.arb`** (changed) — three keys: `batteryTitle`,
`batteryBody`, `batteryOpen`. `lib/l10n/gen/` is generated at build time and is
not in the repository, so `flutter gen-l10n` (or any build) picks them up.

### Docs

**`docs/FCM-PLAN.md`** (new) — the ordered steps to add Firebase Cloud
Messaging later, and the Play data-safety declarations it requires. Not
implemented.

## What was actually broken, and what was only untested

Broken, with the failure it caused:

1. **`USE_EXACT_ALARM` in the manifest.** Not a runtime bug: a Play submission
   that a reviewer can reject or pull. Fixed.
2. **`SCHEDULE_EXACT_ALARM` capped at SDK 32.** On Android 13+ the app held no
   exact-alarm permission, so the consent screen on the permissions page granted
   nothing. Exact scheduling worked only because `USE_EXACT_ALARM` was granted
   at install. Fixed.
3. **A single throw aborted the whole reminder plan.** `replanAll` had no error
   handling, and `zonedSchedule` throws when exact alarms are refused or when the
   time is already past. Everything planned after the failing group (qiyam, the
   daily name and verse, qada, habits, the missed-day nudge, the companion, the
   wird, custom reminders) silently went unscheduled. This is the most likely
   cause of "the notifications are broken" in the field, and it is exactly what
   removing `USE_EXACT_ALARM` would have triggered if it had been removed alone.
4. **`fullSound` was dead.** Every adhan notice set it; nothing read it, so the
   adhan was a normal-priority reminder rather than an alarm-category one.
5. **Fajr had no fallback.** The five Fajr attempts went only through the
   `alarm` package, which needs the exact-alarm grant; with the grant refused
   there was no wake-up at all, silently.
6. **The widget went blank after 48 hours**, because it was pushed two days of
   data and searched for the first future entry.
7. **The widget showed the wrong clock time after a timezone or DST change**,
   because the time was formatted at push time.
8. **The widget's "next prayer" could lag by up to 30 minutes**, because
   `updatePeriodMillis` was the only refresh and Doze stretches it further.
9. **Tapping the widget opened whatever screen was last used**, because the
   `PendingIntent` carried no route.
10. **There was no countdown at all**, which is the thing she actually asked
    for.

Not broken, only untested — and said plainly:

- **The boot receiver.** `ScheduledNotificationBootReceiver` was already
  declared for `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED`, and the plugin
  restores its own schedules. I could not run a reboot on a device, so this is
  reasoned from the manifest and the plugin's behaviour, not observed.
- **The exact-alarm consent screen.** It existed and was called; nothing had
  verified that the grant came back, and nothing used the answer. Now the answer
  is not needed for correctness, because scheduling falls back.
- **Doze delivery.** Exact alarms under Doze were never observed either way.

## Left undone, and why

- **iOS widget.** A WidgetKit extension needs a new target in `Runner.xcodeproj`
  (a `pbxproj` edit), an app group, and the SwiftUI/provider files. That cannot
  be produced correctly without Xcode, and a half-edited `pbxproj` would break
  her build, so `ios/` is untouched. The widget screen already tells iPhone
  readers the widget is coming.
- **The battery card is wired but unobserved.** It shows on the notification
  settings screen and after notifications are granted during onboarding. Whether
  the maker's settings screen actually opens on a given Xiaomi, Oppo or Samsung
  build is not something I could test here; when it fails the card's own text
  names the path by hand and a note repeats it.
- **Re-planning prayer notifications after a timezone change while the app stays
  closed.** The widget redraws immediately, but the adhan notifications were
  planned at absolute instants for the old zone and are only recomputed on the
  next launch. Fixing it needs a Dart entry point from a receiver, which means a
  background-execution package (`workmanager`) — a dependency I did not add
  without her say-so.
- **Nothing was compiled.** There is no Flutter SDK or Android toolchain here.
  The Dart and Kotlin were written and reviewed by hand; every XML file was
  parsed, and brace balance was checked. Expect a lint pass, not a build.
