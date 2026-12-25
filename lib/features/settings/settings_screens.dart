import 'dart:async';

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/core/domain/planning.dart';
import 'package:rakatain/core/ui/battery_card.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/onboarding/sign_in.dart';
import 'package:rakatain/features/prayer/permissions_screen.dart';
import 'package:rakatain/features/prayer/prayer_screens.dart';
import 'package:rakatain/features/settings/install.dart';
import 'package:rakatain/features/settings/web_reminders.dart';

/// Screen 40.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final data = await ref.read(storeProvider).exportAll();
    await ref.read(externalServiceProvider).share(const JsonEncoder.withIndent(' ').convert(data));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final sure = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.deleteAsk, size: 14),
          SizedBox(height: 4.u),
          Body(context.l.deleteBody, size: 10),
          SizedBox(height: 8.u),
          AppButton(context.l.deleteConfirm, onTap: () => Navigator.pop(context, true)),
          AppButton(context.l.cancel, tone: ButtonTone.text, onTap: () => Navigator.pop(context, false)),
        ],
      ),
    );
    if (sure != true) return;
    final account = ref.read(accountServiceProvider);
    try {
      if (account.status == AccountStatus.signedIn) await account.deleteAccount();
    } catch (_) {
      if (context.mounted) showNote(context, context.l.deleteNetwork);
      return;
    }
    await ref.read(notificationServiceProvider).cancelRange(0, 9999);
    await ref.read(storeProvider).wipeEverything();
    if (context.mounted) context.go('/welcome');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = [
      (Ic.users, context.l.profilesKids, () => context.push('/who')),
      (Ic.bell, context.l.notifQuiet, () => context.push('/settings/notifications')),
      if (ref.watch(isWebProvider) && ref.watch(installOfferedProvider))
        (Ic.smartphone, context.l.installSettings, () => startInstall(context, ref)),
      (Ic.download, context.l.settingsOffline, () => context.push('/settings/offline')),
      (Ic.typeOutline, context.l.fontColors, () => context.push('/settings/display')),
      (Ic.clock, context.l.timesMethod, () => context.push('/settings/prayer')),
      (Ic.accessibility, context.l.a11yTitle, () => context.push('/settings/accessibility')),
      (Ic.shieldCheck, context.l.rafiqPrivacy, () => context.push('/rafiq/privacy')),
      (Ic.library, context.l.ourSources, () => context.push('/settings/sources')),
      (Ic.userRound, context.l.accountLabel, () => context.push('/settings/account')),
      (Ic.messageCircle, context.l.settingsMessages, () => context.push('/messages')),
      if (ref.watch(isAdminProvider).valueOrNull ?? false)
        (Ic.send, context.l.settingsBroadcast, () => context.push('/admin/broadcast')),
      if (ref.watch(isAdminProvider).valueOrNull ?? false)
        (Ic.gauge, context.l.adminDashTitle, () => context.push('/admin/stats')),
      if (ref.watch(isAdminProvider).valueOrNull ?? false)
        (Ic.bellRing, context.l.curatedTitle, () => context.push('/admin/notices')),
    ];
    return AppScreen(
      title: context.l.settingsTitle,
      children: [
        for (final (icon, title, onTap) in rows)
          AppCard(
            onTap: onTap,
            child: Row(
              children: [
                Icon(icon, size: 14.u, color: context.tone.pine),
                SizedBox(width: 8.u),
                Expanded(child: Heading(title, size: 10.5)),
                Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
              ],
            ),
          ),
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.privacyLabel), Body(context.l.privacyBody, size: 9.8)],
          ),
        ),
        AppButton(context.l.exportData, tone: ButtonTone.soft, onTap: () => _export(context, ref)),
        AppButton(context.l.deleteAccount, tone: ButtonTone.text, onTap: () => _delete(context, ref)),
      ],
    );
  }
}

final _notifPrefsProvider = storeQuery(
  (s, _) async => (
    on: {for (final e in NoticePrefs.defaults.entries) e.key: await s.flag(e.key, fallback: e.value)},
    adhan: await s.flag('adhan_enabled', fallback: true),
    night: await s.flag('night_third', fallback: true),
    duaInNotice: await s.flag('dua_in_notice', fallback: true),
    level: int.tryParse(await s.setting('followup_level') ?? '') ?? 3,
  ),
);

class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(_notifPrefsProvider).valueOrNull;
    if (p == null) return const LoadingScreen();
    final store = ref.read(storeProvider);
    final reminders = ref.read(remindersProvider);
    final web = ref.watch(isWebProvider);

    /// Flips one reminder kind and replans everything, so a choice takes
    /// effect at once whichever planner it belongs to.
    Widget toggle(String key, String label, {String? sub}) => OptionTile(
      label,
      sub: sub,
      multi: true,
      selected: p.on[key] ?? false,
      onTap: () async {
        final l = context.l;
        await store.setFlag(key, !(p.on[key] ?? false));
        await reminders.replanAll(ref.read(scheduleProvider), l);
        if (web && await store.setting('web_push') == '1') {
          unawaited(registerBackupPush(ref.read(pushServiceProvider), ref.read(accountServiceProvider), store));
        }
      },
    );

    return AppScreen(
      title: context.l.notifQuiet,
      rafiq: false,
      trailing: BarIcon(Ic.plus, label: context.l.customAdd, onTap: () => addCustomReminder(context, ref)),
      children: [
        const BatteryCard(),
        if (ref.watch(webRemindersAvailableProvider))
          OptionTile(
            context.l.pushToggle,
            sub: context.l.pushBody,
            multi: true,
            selected: ref.watch(webRemindersOnProvider).valueOrNull ?? false,
            onTap: () => setWebReminders(context, ref, on: !(ref.read(webRemindersOnProvider).valueOrNull ?? false)),
          )
        else if (web)
          InfoCard(color: context.tone.amberLight, child: Body(context.l.webNoNotifications, size: 10)),
        OptionTile(
          context.l.adhanNotice,
          multi: true,
          selected: p.adhan,
          onTap: () async {
            final l = context.l;
            await store.setFlag('adhan_enabled', !p.adhan);
            await reminders.replanAll(ref.read(scheduleProvider), l);
          },
        ),
        SectionLabel(context.l.noticeEssentials),
        Muted(context.l.noticeEssentialsSub, size: 9.2),
        toggle('notice_before', context.l.noticeBefore, sub: context.l.noticeBeforeSub),
        toggle('notice_dua_iqama', context.l.noticeDuaIqama, sub: context.l.noticeDuaIqamaSub),
        toggle('dhikr_2h', context.l.dhikrEvery2h, sub: context.l.dhikrEvery2hSub),
        SectionLabel(context.l.noticeExtras),
        Muted(context.l.noticeExtrasSub, size: 9.2),
        SectionLabel(context.l.noticeGroupPrayer),
        toggle('notice_adhan', context.l.noticeAdhanOnly),
        toggle('notice_after', context.l.noticeAfterPrayer),
        toggle('notice_pending', context.l.noticePending, sub: context.l.noticePendingSub),
        if (!web) toggle('prayer_countdown', context.l.countdownSetting, sub: context.l.countdownSettingSub),
        if (p.on['notice_adhan'] ?? false)
          OptionTile(
            context.l.settingsDuaInNotice,
            sub: context.l.settingsDuaInNoticeSub,
            multi: true,
            selected: p.duaInNotice,
            onTap: () async {
              final l = context.l;
              await store.setFlag('dua_in_notice', !p.duaInNotice);
              await reminders.replanAll(ref.read(scheduleProvider), l);
            },
          ),
        _LinkTile(context.l.excusedOpen, '/excused'),
        SectionLabel(context.l.noticeGroupQuran),
        toggle('short_read', context.l.shortReadNotice, sub: context.l.shortReadNoticeSub),
        toggle('short_hifz', context.l.shortHifzNotice, sub: context.l.shortHifzNoticeSub),
        toggle('wird_hourly', context.l.wirdHourly, sub: context.l.wirdHourlySub),
        toggle('daily_verse', context.l.verseDaily),
        _LinkTile(context.l.hifzHourlyOpen, '/hifz'),
        SectionLabel(context.l.noticeGroupDaily),
        toggle('daily_name', context.l.nameDaily),
        toggle('habit_notice', context.l.habitNotice),
        toggle('missed_nudge', context.l.settingsMissedNudge, sub: context.l.settingsMissedNudgeSub),
        toggle('companion', context.l.settingsCompanion, sub: context.l.settingsCompanionSub),
        if (p.on['companion'] ?? false) ...[
          AppCard(
            onTap: () => context.push('/settings/notice-mix'),
            child: Row(
              children: [
                FeatureArt(Ic.slidersHorizontal, size: 12),
                SizedBox(width: 8.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(context.l.noticeMixTitle, size: 10.5),
                      Muted(context.l.noticeMixEntrySub, size: 9),
                    ],
                  ),
                ),
                Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
              ],
            ),
          ),
          OptionTile(
            context.l.settingsNightThird,
            sub: context.l.settingsNightThirdSub,
            multi: true,
            selected: p.night,
            onTap: () async {
              await store.setFlag('night_third', !p.night);
              await reminders.planCompanion(ref.read(scheduleProvider));
            },
          ),
          OptionTile(
            context.l.settingsDuaInNotice,
            sub: context.l.settingsDuaInNoticeSub,
            multi: true,
            selected: p.duaInNotice,
            onTap: () async {
              final l = context.l;
              await store.setFlag('dua_in_notice', !p.duaInNotice);
              await reminders.replanAll(ref.read(scheduleProvider), l);
            },
          ),
        ],
        SectionLabel(context.l.noticeGroupAlarms),
        if (!web) _LinkTile(context.l.alarmTitle, '/alarm/setup'),
        if (!web) _LinkTile(context.l.qiyamOpen, '/qiyam/plan'),
        _LinkTile(context.l.qadaOpen, '/qada'),
        const _CustomReminders(),
        AppButton(
          context.l.customAdd,
          icon: Ic.plus,
          tone: ButtonTone.soft,
          onTap: () => addCustomReminder(context, ref),
        ),
        SectionLabel(context.l.permFollowup),
        for (final (level, label) in [
          (1, context.l.levelCalmFull),
          (3, context.l.levelMidFull),
          (5, context.l.levelNearFull),
        ])
          OptionTile(label, selected: p.level == level, onTap: () => store.setSetting('followup_level', '$level')),
      ],
    );
  }
}

/// A row that opens the screen where a reminder with its own plan is set.
class _LinkTile extends StatelessWidget {
  const _LinkTile(this.label, this.route);

  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: () => context.push(route),
    child: Row(
      children: [
        Expanded(child: Body(label, size: 10.5)),
        Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
      ],
    ),
  );
}

final _customProvider = storeQuery((s, _) async => CustomReminder.decode(await s.setting(CustomReminder.key)));

Future<void> _saveCustom(WidgetRef ref, AppLocalizations l, List<CustomReminder> list) async {
  await ref.read(storeProvider).setSetting(CustomReminder.key, list.isEmpty ? null : CustomReminder.encode(list));
  await ref.read(remindersProvider).planCustom(l);
}

/// A sheet to write a reminder, pick its time, and say whether it repeats.
Future<void> addCustomReminder(BuildContext context, WidgetRef ref) async {
  final l = context.l;
  final current = ref.read(_customProvider).valueOrNull ?? const <CustomReminder>[];
  if (current.length >= CustomReminder.limit) {
    showNote(context, l.customFull);
    return;
  }
  final text = TextEditingController();
  var time = TimeOfDay.now();
  var repeat = 'daily';
  final store = ref.read(storeProvider);
  final added = await showAppSheet<CustomReminder>(
    context,
    (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(sheet.l.customWhat, size: 13),
          SizedBox(height: 4.u),
          TextField(
            controller: text,
            maxLength: 120,
            autofocus: true,
            decoration: InputDecoration(hintText: sheet.l.customHint),
          ),
          SectionLabel(sheet.l.customTime),
          AppButton(
            time.format(sheet),
            icon: Ic.bell,
            tone: ButtonTone.soft,
            onTap: () async {
              final picked = await showTimePicker(context: sheet, initialTime: time);
              if (picked != null) setSheet(() => time = picked);
            },
          ),
          SizedBox(height: 6.u),
          Wrap(
            spacing: 4.u,
            runSpacing: 5.u,
            children: [
              for (final (key, label) in [
                ('daily', sheet.l.customDaily),
                ('today', sheet.l.customToday),
                ('tomorrow', sheet.l.customTomorrow),
              ])
                Pill(label, selected: repeat == key, onTap: () => setSheet(() => repeat = key)),
            ],
          ),
          SizedBox(height: 8.u),
          AppButton(
            sheet.l.save,
            onTap: () {
              final what = text.text.trim();
              if (what.isEmpty) return;
              final now = store.now;
              final date = switch (repeat) {
                'today' => dateKey(now),
                'tomorrow' => dateKey(now.add(const Duration(days: 1))),
                _ => null,
              };
              Navigator.pop(sheet, CustomReminder(text: what, minutes: time.hour * 60 + time.minute, date: date));
            },
          ),
        ],
      ),
    ),
  );
  text.dispose();
  if (added == null) return;
  await _saveCustom(ref, l, [...current, added]);
}

class _CustomReminders extends ConsumerWidget {
  const _CustomReminders();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(_customProvider).valueOrNull ?? const <CustomReminder>[];
    final today = dateKey(ref.read(storeProvider).now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(context.l.customTitle),
        if (list.isEmpty)
          Pressable(onTap: () => addCustomReminder(context, ref), child: Muted(context.l.customEmpty, size: 9.8))
        else
          for (final (i, r) in list.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: 5.u),
              child: AppCard(
                child: Row(
                  children: [
                    FeatureArt(Ic.bell, size: 10),
                    SizedBox(width: 7.u),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(r.text, size: 10.5),
                          Muted(
                            '${TimeOfDay(hour: r.minutes ~/ 60, minute: r.minutes % 60).format(context)} · '
                            '${r.date == null ? context.l.customDaily : (r.date == today ? context.l.customToday : context.l.customOnce)}',
                            size: 9,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.l.customDeleted,
                      icon: Icon(Ic.trash, size: 13.u, color: context.tone.muted),
                      onPressed: () async {
                        final l = context.l;
                        await _saveCustom(ref, l, [...list]..removeAt(i));
                        if (context.mounted) showNote(context, l.customDeleted);
                      },
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

final _displayProvider = storeQuery(
  (s, _) async => (
    theme: await s.setting('theme') ?? 'light',
    scale: double.tryParse(await s.setting('font_scale') ?? '') ?? 1.0,
    lite: await s.setting('lite') == '1',
  ),
);

class DisplaySettingsScreen extends ConsumerWidget {
  const DisplaySettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(_displayProvider).valueOrNull;
    final store = ref.read(storeProvider);
    if (d == null) return const LoadingScreen();
    return AppScreen(
      title: context.l.fontColors,
      rafiq: false,
      children: [
        SectionLabel(context.l.modeLabel),
        for (final (v, l) in [
          ('light', context.l.modeLight),
          ('dark', context.l.modeDark),
          ('system', context.l.modeSystem),
        ])
          OptionTile(l, selected: d.theme == v, onTap: () => store.setSetting('theme', v)),
        SectionLabel(context.l.fontLabel),
        for (final (v, l) in [(1.0, context.l.fontNormal), (1.15, context.l.fontLarge), (1.3, context.l.fontHuge)])
          OptionTile(l, selected: d.scale == v, onTap: () => store.setSetting('font_scale', '$v')),
        SectionLabel(context.l.liteLabel),
        OptionTile(context.l.liteOn, selected: d.lite, onTap: () => store.setSetting('lite', d.lite ? null : '1')),
        Muted(context.l.liteNote, size: 9.4),
      ],
    );
  }
}

/// Manual minute offsets keep the app honest against the local official times.
class PrayerSettingsScreen extends ConsumerWidget {
  const PrayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = ref.watch(placeProvider).valueOrNull;
    final store = ref.read(storeProvider);
    return AppScreen(
      title: context.l.timesMethod,
      rafiq: false,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyValueRow(context.l.cityLabel, place?.city ?? context.l.yourLocation),
              SizedBox(height: 4.u),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      context.l.useLocation,
                      tone: ButtonTone.soft,
                      onTap: () async {
                        final p = await ref.read(locationServiceProvider).current();
                        if (p != null) {
                          await savePlace(ref, p, null);
                        } else if (context.mounted) {
                          showNote(context, context.l.locationDenied);
                        }
                      },
                    ),
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: AppButton(
                      context.l.permPickCity,
                      tone: ButtonTone.outline,
                      onTap: () => pickCity(context, ref),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SectionLabel(context.l.methodLabel),
        for (final m in CalcMethod.values)
          OptionTile(
            methodName(context, m),
            selected: place?.method == m,
            onTap: () async {
              final l = context.l;
              await store.setSetting('calc_method', m.name);
              await ref.read(remindersProvider).replanAll(ref.read(scheduleProvider), l);
            },
          ),
      ],
    );
  }
}

class AccessibilityScreen extends ConsumerWidget {
  const AccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vibrate = ref.watch(_vibrateProvider).valueOrNull ?? false;
    final scale = ref.watch(_displayProvider).valueOrNull?.scale ?? 1;
    final store = ref.read(storeProvider);
    return AppScreen(
      title: context.l.a11yTitle,
      rafiq: false,
      children: [
        OptionTile(
          context.l.a11yHuge,
          sub: context.l.a11yHugeSub,
          multi: true,
          selected: scale >= 1.3,
          onTap: () => store.setSetting('font_scale', scale >= 1.3 ? '1.0' : '1.3'),
        ),
        OptionTile(
          context.l.a11yVibrate,
          sub: context.l.a11yVibrateSub,
          multi: true,
          selected: vibrate,
          onTap: () => store.setFlag('vibrate_only', !vibrate),
        ),
        Muted(context.l.a11yReader),
      ],
    );
  }
}

final _vibrateProvider = storeQuery((s, _) => s.flag('vibrate_only'));

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final trust = [
      context.l.trustQuran,
      context.l.trustHadith,
      context.l.trustSharh,
      context.l.trustTafsir,
      context.l.trustStories,
      context.l.trustKids,
      context.l.trustRafiq,
    ];
    final rows = [
      (context.l.srcQuranLabel, context.l.srcQuranValue),
      (context.l.srcTafsirLabel, context.l.srcTafsirValue),
      (context.l.srcHadithLabel, context.l.srcHadithValue),
      (context.l.srcSharhLabel, context.l.srcSharhValue),
      (context.l.srcTimesLabel, context.l.srcTimesValue),
    ];
    return AppScreen(
      title: context.l.ourSources,
      rafiq: false,
      children: [
        for (final (a, b) in rows)
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Heading(a), Muted(b, size: 10)]),
          ),
        SectionLabel(context.l.trustTitle),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final line in trust)
                Padding(
                  padding: EdgeInsets.only(bottom: 6.u),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Ic.shieldCheck, size: 12.u, color: context.tone.pineText),
                      SizedBox(width: 6.u),
                      Expanded(child: Body(line, size: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SourceLink(label: 'HadeethEnc.com', url: 'https://hadeethenc.com/ar'),
        SourceLink(label: 'sunnah.com', url: 'https://sunnah.com'),
        Muted(context.l.trustReport, center: true),
      ],
    );
  }
}

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountServiceProvider);
    final email = ref.watch(_emailProvider).valueOrNull;
    return AppScreen(
      title: context.l.accountLabel,
      rafiq: false,
      children: [
        if (account.status == AccountStatus.offline) InfoCard(child: Body(context.l.offlineMode, size: 10)),
        KeyValueRow(context.l.emailLabel, email ?? context.l.noneWord),
        if (account.status == AccountStatus.signedOut)
          EmailPasswordForm(
            initialEmail: email,
            onVerified: (verifiedEmail) async {
              final store = ref.read(storeProvider);
              await store.setSetting('email', verifiedEmail);
              await store.setFlag('email_verified', true);
              if (context.mounted) showNote(context, context.l.verified);
            },
          ),
        if (account.status == AccountStatus.signedOut) const SocialSignIn(),
        if (account.status == AccountStatus.signedIn) const _EmailPreference(),
        if (account.status == AccountStatus.signedIn)
          AppButton(
            context.l.signOut,
            tone: ButtonTone.outline,
            onTap: () async {
              // Upload pending changes first: a different account signing in next resets local data.
              await ref.read(syncServiceProvider).run().timeout(const Duration(seconds: 10), onTimeout: () {});
              await account.signOut();
              if (context.mounted) context.go('/signup');
            },
          ),
      ],
    );
  }
}

final _emailProvider = storeQuery((s, _) => s.setting('email'));

/// Whether broadcast emails reach this account. Stored on the server so the
/// sender respects it; the switch reflects the server's answer, not a guess.
class _EmailPreference extends ConsumerStatefulWidget {
  const _EmailPreference();

  @override
  ConsumerState<_EmailPreference> createState() => _EmailPreferenceState();
}

class _EmailPreferenceState extends ConsumerState<_EmailPreference> {
  bool? _receive;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _call(null);
  }

  Future<void> _call(bool? receive) async {
    setState(() => _busy = true);
    Map<String, dynamic>? res;
    try {
      res = await ref.read(accountServiceProvider).callFunction('broadcast', {
        'action': 'email_pref',
        'receive': ?receive,
      });
    } on Exception {
      res = null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res?['receive'] is bool) _receive = res!['receive'] as bool;
    });
  }

  @override
  Widget build(BuildContext context) {
    final receive = _receive;
    return OptionTile(
      context.l.emailPrefTitle,
      sub: context.l.emailPrefSub,
      multi: true,
      selected: receive ?? false,
      onTap: receive == null || _busy ? null : () => _call(!receive),
    );
  }
}
