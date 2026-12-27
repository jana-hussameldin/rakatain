import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/app/router.dart';
import 'package:rakatain/app/routes.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/data/curated_notices_store.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/features/settings/web_reminders.dart';
import 'package:rakatain/l10n/gen/app_localizations.dart';

/// Routes taps on notifications and ringing alarms into the app, and keeps the
/// rolling reminder windows topped up on each launch.
class AppEvents {
  AppEvents(this._container);

  final ProviderContainer _container;
  AppLifecycleListener? _lifecycle;
  AppLifecycleListener? _adhanWatch;
  Timer? _keepAhead;
  Timer? _adhanTimer;
  AudioPlayer? _adhanPlayer;

  GoRouter? get _router {
    final start = _container.read(startLocationProvider);
    return start == null ? null : _container.read(routerProvider(start));
  }

  void _go(String location) {
    final router = _router;
    if (router != null) {
      // A tab is opened in place; any other screen goes on top of home, so its
      // back arrow and the phone's back gesture return into the app.
      final path = Uri.parse(location).path;
      if (tabRoutes.any((t) => t.path == path)) {
        router.go(location);
      } else {
        router
          ..go('/home')
          ..push(location);
      }
    } else {
      _container.read(pendingLocationProvider.notifier).state = location;
    }
  }

  void onAlarm(int id) {
    if (id == NoticeIds.qiyamAlarm) {
      _go('/qiyam/ring?id=$id');
    } else if (id >= NoticeIds.fajrAlarm && id < NoticeIds.fajrAlarm + 20) {
      _go('/alarm/ring?id=$id&attempt=${id - NoticeIds.fajrAlarm}');
    }
  }

  void onNotification(String? payload, String? action) {
    unawaited(_handleNotification(payload, action));
  }

  Future<void> _handleNotification(String? payload, String? action) async {
    final store = _container.read(storeProvider);
    if (action != null && action.startsWith('prayed:')) {
      final profile = await store.activeProfile();
      final prayer = int.parse(action.split(':')[1]);
      if (profile != null) await store.logPrayer(profile.id, store.now, prayer, PrayerState.onTime);
      await _container.read(remindersProvider).prayerLogged(store.now, prayer);
      return;
    }
    if (action == 'later') return;
    if (action != null && action.contains(':')) {
      final parts = action.split(':');
      final surah = int.parse(parts[1]);
      final ayah = int.parse(parts[2]);
      switch (parts[0]) {
        case 'learned':
          await store.learnAyah(surah, ayah);
          return;
        case 'listen':
          await store.logEvent('ayah_listen', ref: '$surah:$ayah');
          _go('/ayah/$surah/$ayah');
          return;
        case 'repeat':
          _go('/ayah/$surah/$ayah/repeat');
          return;
        case 'explain':
          _go('/ayah/$surah/$ayah/explain');
          return;
      }
    }
    if (payload != null) _go(payload);
  }

  StreamSubscription<void>? _recovery;

  Future<void> afterLaunch() async {
    _recovery ??= _container.read(accountServiceProvider).passwordRecovery.listen((_) => _go('/reset-password'));
    final store = _container.read(storeProvider);
    if (!await store.flag('onboarded')) return;
    await _container.read(placeProvider.future);
    try {
      await refreshCuratedNotices(_container.read(accountServiceProvider), store).timeout(const Duration(seconds: 8));
    } on Object {
      // The last fetched notices are planned until the next launch.
    }
    final l = lookupAppLocalizations(const Locale('ar'));
    await _container.read(remindersProvider).replanAll(_container.read(scheduleProvider), l);
    await _announceBroadcast(store, l);
    _watchPresence();
    _armAdhan();
    _adhanWatch ??= AppLifecycleListener(onShow: _armAdhan);
    await _shareContact(store);
  }

  /// The comeback nudge waits two hours after the reader leaves. The app
  /// plans it as it goes to the background; a browser may pause the page
  /// before anything leaves it, so the web build instead keeps the nudge two
  /// hours ahead of the moment while the page stays open.
  void _watchPresence() {
    final reminders = _container.read(remindersProvider);
    if (kIsWeb) {
      void keepAhead() {
        unawaited(reminders.planComeback());
        _keepAhead?.cancel();
        _keepAhead = Timer.periodic(const Duration(minutes: 30), (_) => unawaited(reminders.planComeback()));
      }

      keepAhead();
      _lifecycle ??= AppLifecycleListener(onShow: keepAhead, onHide: () => _keepAhead?.cancel());
    } else {
      _lifecycle ??= AppLifecycleListener(
        onHide: () => unawaited(reminders.planComeback()),
        onShow: () => unawaited(reminders.cancelComeback()),
      );
    }
  }

  static const _adhanAsset = 'assets/audio/adhan.mp3';

  /// A late wake-up after the app was in the background must not call the
  /// adhan minutes after its time.
  static const _adhanGrace = Duration(minutes: 2);

  /// While the app is open, the adhan is heard at its time. A closed app relies
  /// on the notification, whose sound the system chooses.
  void _armAdhan() {
    _adhanTimer?.cancel();
    final now = _container.read(storeProvider).now;
    final schedule = _container.read(scheduleProvider);
    final upcoming = [
      for (final date in [now, now.add(const Duration(days: 1))])
        for (final prayer in Prayer.values) schedule.day(date).timeOf(prayer),
    ].where((t) => t.isAfter(now)).toList()..sort();
    if (upcoming.isEmpty) return;
    final at = upcoming.first;
    _adhanTimer = Timer(at.difference(now), () async {
      if (_container.read(storeProvider).now.difference(at) < _adhanGrace) await _playAdhan();
      _armAdhan();
    });
  }

  Future<void> _playAdhan() async {
    final store = _container.read(storeProvider);
    if (!await store.flag('adhan_enabled', fallback: true) || !await store.flag('adhan_audio', fallback: true)) return;
    if (await store.setting('excused_since') != null && await store.flag('excused_quiet')) return;
    try {
      final player = _adhanPlayer ??= AudioPlayer();
      await player.setAsset(_adhanAsset);
      await player.play();
    } on Object {
      // No recording bundled yet, or the browser blocked playback.
    }
  }

  /// Accounts made before the name and phone were asked for get them here.
  Future<void> _shareContact(AppStore store) async {
    final account = _container.read(accountServiceProvider);
    final id = account.userId;
    if (account.status == AccountStatus.signedIn && id != null) {
      unawaited(_container.read(pushServiceProvider).identify(id));
      unawaited(_markActive(store, account));
    }
    final name = (await store.adultProfile())?.name;
    if (account.status != AccountStatus.signedIn || name == null || name.isEmpty) return;
    await account.saveContact(name: name, phone: await store.setting('phone') ?? '');
  }

  /// Counts this launch for the admin dashboard, with whether notifications
  /// are on here.
  Future<void> _markActive(AppStore store, AccountService account) async {
    final web = _container.read(isWebProvider);
    final push = web ? await store.setting('web_push') == '1' : await store.setting('native_notices') == '1';
    final platform = web ? 'web' : defaultTargetPlatform.name;
    await account.rpc('mark_active', {'p_platform': platform, 'p_push': push});
    if (web && push) await registerBackupPush(_container.read(pushServiceProvider), account, store);
  }

  /// A dua sent to everyone shows once as a notification on the next launch;
  /// the home card keeps it visible until it is dismissed. A browser already
  /// had it pushed when it was sent, so the web build does not notify again.
  Future<void> _announceBroadcast(AppStore store, AppLocalizations l) async {
    if (_container.read(isWebProvider)) return;
    try {
      final newest = (await _container.read(broadcastsProvider.future)).firstOrNull;
      if (newest == null || await store.setting('broadcast_notified') == newest.id) return;
      final seen = await store.setting('broadcast_seen');
      if (seen != null && !newest.createdAt.isAfter(DateTime.parse(seen))) return;
      await store.setSetting('broadcast_notified', newest.id);
      await _container
          .read(notificationServiceProvider)
          .schedule(
            LocalNotice(
              id: NoticeIds.broadcast,
              at: DateTime.now().add(const Duration(seconds: 3)),
              title: newest.title ?? (newest.isDua ? l.broadcastDuaTitle : l.broadcastMessageTitle),
              body: newest.body,
              payload: '/messages',
            ),
          );
    } on Exception {
      // No connection or no backend: the inbox shows it next time.
    }
  }
}
