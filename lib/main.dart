import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/app.dart';
import 'package:rakatain/app/app_events.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/sync_service.dart';
import 'package:rakatain/core/platform/notice_inbox.dart';
import 'package:rakatain/core/platform/platform_io.dart'
    if (dart.library.js_interop) 'package:rakatain/core/platform/platform_web.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/shared_services.dart';
import 'package:rakatain/core/platform/supabase_account.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/rafiq/rafiq_screen.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // In a release build a widget that fails to build is left out, instead of
  // a grey block that can stretch over the rest of the page.
  if (kReleaseMode) ErrorWidget.builder = (_) => const SizedBox.shrink();
  final platform = await openPlatform();

  final content = await AppContent.load(rootBundle);
  final db = platform.db;
  final AccountService account = await _connectAccount();
  platform.clearLaunchQuery();
  final alarms = platform.alarms;

  late final ProviderContainer container;
  final store = AppStore(db, onChanged: () => container.read(revisionProvider.notifier).bump());
  final notifications = NoticeInbox(platform.notifications, store);
  final sync = SyncService(store, account);
  container = ProviderContainer(
    overrides: [
      contentProvider.overrideWithValue(content),
      assetBundleProvider.overrideWithValue(rootBundle),
      storeProvider.overrideWithValue(store),
      accountServiceProvider.overrideWithValue(account),
      syncServiceProvider.overrideWithValue(sync),
      notificationServiceProvider.overrideWithValue(notifications),
      alarmServiceProvider.overrideWithValue(alarms),
      isWebProvider.overrideWithValue(platform.isWeb),
      locationServiceProvider.overrideWithValue(platform.location),
      audioServiceProvider.overrideWithValue(DeviceAudioService(warm: platform.audioWarm, probe: platform.mediaProbe)),
      speechServiceProvider.overrideWithValue(DeviceSpeechService()),
      recorderServiceProvider.overrideWithValue(platform.recorder),
      externalServiceProvider.overrideWithValue(platform.external),
      offlineStoreProvider.overrideWithValue(platform.offline),
      installServiceProvider.overrideWithValue(platform.install),
      pushServiceProvider.overrideWithValue(platform.push),
    ],
  );

  // Rafiq's mushaf word index is built in an isolate at launch, so the first
  // local search never builds it while the reader waits.
  unawaited(container.read(localAnswererProvider.future));

  final events = AppEvents(container);
  await notifications.init(events.onNotification);
  await alarms.init(events.onAlarm);
  await _adoptReturningSession(store, account, sync);
  sync.start();
  await store.logEvent('app_open');
  final start = await _startLocation(store, account);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: RakatainApp(startLocation: start),
    ),
  );
  unawaited(events.afterLaunch());
}

/// The session is kept on the device, so a signed-in user never sees the
/// sign-in screens again. Someone who left before finishing setup resumes
/// where it stopped, signed in or not.
Future<String> _startLocation(AppStore store, AccountService account) async {
  if (await store.flag('onboarded')) {
    final active = await store.activeProfile();
    return active?.isChild ?? false ? '/kid' : '/home';
  }
  if ((await store.profiles()).isNotEmpty) return '/permissions';
  return account.status == AccountStatus.signedIn ? '/audience' : '/welcome';
}

/// A Google or Apple sign-in in the browser comes back as a fresh page load,
/// so the screen that started it is gone. The session is recorded here and the
/// account's data pulled before choosing where to start.
Future<void> _adoptReturningSession(AppStore store, AccountService account, SyncService sync) async {
  if (account.status != AccountStatus.signedIn || await store.flag('email_verified')) return;
  final email = account.email;
  if (email != null) await store.setSetting('email', email);
  await store.setFlag('email_verified', true);
  try {
    await sync.run().timeout(const Duration(seconds: 15));
  } on Object {
    // Slow or failed: setup continues and sync retries in the background.
  }
}

Future<AccountService> _connectAccount() async {
  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) return OfflineAccountService();
  try {
    // A stalled connection must not hold the first screen: the app starts
    // without an account for this session and works from the phone.
    return await SupabaseAccountService.connect(
      url: _supabaseUrl,
      anonKey: _supabaseKey,
    ).timeout(const Duration(seconds: 8));
  } on Exception {
    return OfflineAccountService();
  }
}
