import 'dart:async';

import 'package:rakatain/core/domain/prayer_schedule.dart';

enum PermissionResult { granted, denied }

class CompassReading {
  const CompassReading(this.heading, this.accuracy);
  final double heading;
  final double? accuracy;
}

abstract interface class LocationService {
  Future<GeoPoint?> current();
  Stream<CompassReading>? compass();

  /// iPhone browsers hide the compass until the reader allows motion access
  /// from a tap; everywhere else this is false.
  bool get compassNeedsPermission;

  /// Asks for that access; call it from a tap. True when the compass can run.
  Future<bool> allowCompass();
}

class AlarmRequest {
  const AlarmRequest({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    this.vibrateOnly = false,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final bool vibrateOnly;
}

abstract interface class AlarmService {
  Future<void> init(void Function(int id) onRing);
  Future<void> schedule(AlarmRequest request);
  Future<void> cancel(int id);
  Future<void> stop(int id);
}

class LocalNotice {
  const LocalNotice({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    this.channel = 'reminders',
    this.payload,
    this.actions = const [],
    this.fullSound = false,
    this.countdownTo,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final String channel;
  final String? payload;
  final List<NoticeAction> actions;
  final bool fullSound;

  /// Set for the silent, pinned notice that counts down to the next prayer
  /// on the lock screen; it removes itself when that moment comes.
  final DateTime? countdownTo;
}

class NoticeAction {
  const NoticeAction(this.id, this.label);
  final String id;
  final String label;
}

/// What lets the Quran work without a connection: the app itself (only the
/// web build needs saving; installs carry it) and verse recordings, keyed by
/// their original address.
abstract interface class OfflineStore {
  bool get appNeedsSaving;

  Future<bool> appSaved();

  Future<void> saveApp({void Function(int done, int total)? onProgress});

  Future<void> removeApp();

  /// Saves the recordings that are missing, reporting how many are done.
  Future<void> saveAudio(List<String> urls, {void Function(int done)? onProgress});

  Future<void> removeAudio(List<String> urls);

  /// A playable address for [url]: local when saved and the platform needs
  /// one, otherwise [url] itself.
  Future<String> resolve(String url);
}

abstract interface class NotificationService {
  Future<void> init(void Function(String? payload, String? action) onSelect);
  Future<PermissionResult> requestPermission();
  Future<void> schedule(LocalNotice notice);

  /// Shows a notice now rather than at a time.
  Future<void> show(LocalNotice notice);
  Future<void> cancel(int id);
  Future<void> cancelRange(int from, int to);

  /// Whether the phone or browser will show reminders at all; null when it
  /// cannot tell.
  Future<bool?> enabled();
}

class AudioQueueItem {
  const AudioQueueItem({required this.url, required this.title, required this.subtitle, this.tag});
  final String url;
  final String title;
  final String subtitle;
  final String? tag;
}

class AudioStatus {
  const AudioStatus({
    this.playing = false,
    this.loading = false,
    this.index,
    this.position = Duration.zero,
    this.duration,
    this.error = false,
    this.tag,
    this.artist,
  });
  final bool playing;
  final bool loading;
  final int? index;
  final Duration position;
  final Duration? duration;
  final bool error;

  /// The [AudioQueueItem.tag] of the item playing now, so screens follow the queue.
  final String? tag;
  final String? artist;
}

abstract interface class AudioService {
  Stream<AudioStatus> get status;
  Future<void> setQueue(List<AudioQueueItem> items, {int start = 0, int repeatEach = 1});
  Future<void> playFile(String path);

  /// A recording bundled with the app, such as a narrated children's tale.
  Future<void> playAsset(String asset, {String? title});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> next();
  Future<void> previous();
  Future<void> setSpeed(double speed);
  void sleepAfter(Duration? duration);
}

/// Whether the web app can be added to the home screen, and how.
enum InstallMode {
  /// Not offered here: the installed app, or a browser that cannot install.
  unavailable,

  /// The browser can show its own install dialog.
  prompt,

  /// iPhone and iPad install from Safari's share sheet by hand.
  shareSheet,

  /// Already running from the home screen.
  installed,
}

abstract interface class InstallService {
  InstallMode get mode;
  Stream<InstallMode> get changes;

  /// Shows the browser's install dialog; true when the user accepted.
  Future<bool> install();
}

class NoInstallService implements InstallService {
  const NoInstallService();
  @override
  InstallMode get mode => InstallMode.unavailable;
  @override
  Stream<InstallMode> get changes => const Stream.empty();
  @override
  Future<bool> install() async => false;
}

/// Push reminders that reach the web app while it is closed.
abstract interface class PushService {
  bool get supported;

  /// Asks permission and subscribes; returns a non-null value once subscribed,
  /// or null when refused or unavailable. [publicKey] is unused by services
  /// that hold their own keys.
  Future<String?> subscribe(String publicKey);

  /// Ends the subscription; returns null when there was nothing to end.
  Future<String?> unsubscribe();

  /// Ties this device to the signed-in account, so a message addressed to
  /// that account reaches it.
  Future<void> identify(String userId);

  /// A second subscription held by our own server as a fallback, as JSON, or
  /// null where there is none.
  Future<String?> backup(String publicKey);

  String get timeZone;
}

class NoPushService implements PushService {
  const NoPushService();
  @override
  bool get supported => false;
  @override
  Future<String?> subscribe(String publicKey) async => null;
  @override
  Future<String?> unsubscribe() async => null;
  @override
  Future<void> identify(String userId) async {}
  @override
  Future<String?> backup(String publicKey) async => null;
  @override
  String get timeZone => '';
}

/// Why a listening session ended without hearing anything.
enum SpeechMiss { none, silence, blocked }

abstract interface class SpeechService {
  Future<bool> available();

  /// Streams what is heard so far. Every session ends with exactly one call
  /// where `done` is true, whether it finished, was stopped, or failed.
  Future<void> listen({
    required void Function(String words, bool done) onResult,
    Duration maxDuration = const Duration(seconds: 45),
  });
  Future<void> stop();

  /// Set when the last session ended with nothing heard.
  SpeechMiss get lastMiss;
}

abstract interface class VoiceService {
  Future<void> speak(String text, {bool slow = false});
  Future<void> stop();
}

abstract interface class RecorderService {
  Future<bool> start(String name);
  Future<String?> stop();
  Future<void> discard(String path);
}

abstract interface class ExternalService {
  Future<void> call(String number);
  Future<bool> open(String url);
  Future<void> share(String text);
  Future<void> shareFile(String path, {String? text});
  Future<bool> authenticate(String reason);
  Future<String> supportPath(String name);
  Future<void> writeBytes(String path, List<int> bytes);
}

/// Account and cloud backend. [AccountStatus.offline] means no project keys are
/// configured, in which case the app runs fully on the device.
enum AccountStatus { offline, signedOut, signedIn }

/// Outcome of sending or checking a one-time email code.
enum CodeResult { accepted, wrong, expired, tooMany, failed }

abstract interface class AccountService {
  AccountStatus get status;
  String? get email;
  String? get userId;
  Stream<AccountStatus> get changes;
  Future<CodeResult> sendEmailCode(String email);
  Future<CodeResult> verifyEmailCode(String email, String code);

  /// Signs in with a password, creating the account on first use. A known
  /// address with a different password comes back as [CodeResult.wrong].
  Future<CodeResult> signInWithPassword(String email, String password);

  /// Emails a link that signs the reader in to choose a new password.
  Future<bool> sendPasswordReset(String email);

  Future<bool> updatePassword(String password);

  /// Fires when the reader arrives from a password reset link.
  Stream<void> get passwordRecovery;

  /// Keeps the reader's name and phone on their account, so they show in the
  /// dashboard and can address them in account emails.
  Future<void> saveContact({required String name, required String phone});

  /// Opens the provider's sign-in page. Returns false when it could not be shown.
  Future<bool> signInWithGoogle();
  Future<bool> signInWithApple();
  Future<void> signOut();
  Future<void> deleteAccount();
  Future<void> upsert(String table, Map<String, Object?> row);
  Future<void> remove(String table, String id);
  Future<List<Map<String, Object?>>> rowsSince(String table, int updatedAfter);
  Future<List<Map<String, dynamic>>> select(
    String table, {
    Map<String, Object?> where = const {},
    String? order,
    int limit = 50,
    String columns = '*',
  });

  /// Calls a server function as the signed-in user. Functions that work for
  /// anyone, such as registering for reminders, pass [public].
  Future<Map<String, dynamic>?> callFunction(String name, Map<String, Object?> body, {bool public = false});

  /// Runs a database function as the signed-in user. Null when it failed or
  /// there is no account.
  Future<Object?> rpc(String name, [Map<String, Object?> params = const {}]);
}
