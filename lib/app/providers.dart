import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/data/sync_service.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/core/platform/services.dart';

/// Wired in `main`, so tests and alternative shells can substitute any of them.
final contentProvider = Provider<AppContent>((ref) => throw UnimplementedError());
final storeProvider = Provider<AppStore>((ref) => throw UnimplementedError());

/// True in the browser build, where alarms, scheduled notifications,
/// downloads and widgets are not available.
final isWebProvider = Provider<bool>((ref) => false);
final locationServiceProvider = Provider<LocationService>((ref) => throw UnimplementedError());
final alarmServiceProvider = Provider<AlarmService>((ref) => throw UnimplementedError());
final notificationServiceProvider = Provider<NotificationService>((ref) => throw UnimplementedError());
final audioServiceProvider = Provider<AudioService>((ref) => throw UnimplementedError());
final speechServiceProvider = Provider<SpeechService>((ref) => throw UnimplementedError());
final voiceServiceProvider = Provider<VoiceService>((ref) => throw UnimplementedError());
final recorderServiceProvider = Provider<RecorderService>((ref) => throw UnimplementedError());
final externalServiceProvider = Provider<ExternalService>((ref) => throw UnimplementedError());
final offlineStoreProvider = Provider<OfflineStore>((ref) => throw UnimplementedError());
final accountServiceProvider = Provider<AccountService>((ref) => throw UnimplementedError());
final installServiceProvider = Provider<InstallService>((ref) => const NoInstallService());
final pushServiceProvider = Provider<PushService>((ref) => const NoPushService());

/// Current install state, updated when the browser offers or completes one.
final installModeProvider = StreamProvider<InstallMode>((ref) async* {
  final service = ref.watch(installServiceProvider);
  yield service.mode;
  yield* service.changes;
});
final syncServiceProvider = Provider<SyncService>((ref) => throw UnimplementedError());

/// Bumped by the store after every write; data providers below depend on it.
class Revision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final revisionProvider = NotifierProvider<Revision, int>(Revision.new);

FutureProvider<T> storeQuery<T>(Future<T> Function(AppStore store, Ref ref) read) => FutureProvider<T>((ref) {
  ref.watch(revisionProvider);
  return read(ref.read(storeProvider), ref);
});

final activeProfileProvider = storeQuery((s, _) => s.activeProfile());
final adultProfileProvider = storeQuery((s, _) => s.adultProfile());
final profilesProvider = storeQuery((s, _) => s.profiles());
final readPositionProvider = storeQuery((s, _) => s.readPosition());
final khatmaProvider = storeQuery((s, _) => s.khatma());
final hifzProvider = storeQuery((s, _) => s.hifzItems());
final dueReviewsProvider = storeQuery((s, _) => s.dueReviews());
final activeHabitProvider = storeQuery((s, _) => s.activeHabit());
final bookmarksProvider = storeQuery((s, _) => s.bookmarks());
final notesProvider = storeQuery((s, _) => s.notes());

class SavedPlace {
  const SavedPlace(this.point, this.city, this.method);
  final GeoPoint point;
  final String? city;
  final CalcMethod method;
}

const cairo = GeoPoint(30.0444, 31.2357);

final placeProvider = FutureProvider<SavedPlace?>((ref) async {
  ref.watch(revisionProvider);
  final raw = await ref.read(storeProvider).setting('place');
  final method =
      CalcMethod.values.asNameMap()[await ref.read(storeProvider).setting('calc_method')] ??
      CalcMethod.egyptian;
  if (raw == null) return SavedPlace(cairo, null, method);
  final j = jsonDecode(raw) as Map<String, dynamic>;
  return SavedPlace(GeoPoint(j['lat'] as double, j['lng'] as double), j['city'] as String?, method);
});

final scheduleProvider = Provider<PrayerSchedule>((ref) {
  final place = ref.watch(placeProvider).valueOrNull;
  return PrayerSchedule(place?.point ?? cairo, method: place?.method ?? CalcMethod.egyptian);
});

final remindersProvider = Provider<Reminders>(
  (ref) => Reminders(
    store: ref.watch(storeProvider),
    content: ref.watch(contentProvider),
    notifications: ref.watch(notificationServiceProvider),
    alarms: ref.watch(alarmServiceProvider),
  ),
);

/// Ticks once a minute so countdowns and "next step" stay current.
final minuteProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(seconds: 30), (_) => DateTime.now());
});
