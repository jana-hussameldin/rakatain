import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/platform/services.dart';

/// Everything that differs between the installed app and the web build.
class PlatformSetup {
  const PlatformSetup({
    required this.db,
    required this.notifications,
    required this.alarms,
    required this.location,
    required this.recorder,
    required this.external,
    required this.offline,
    required this.isWeb,
    this.install = const NoInstallService(),
    this.push = const NoPushService(),
    this.voice,
    this.audioCopy,
    this.clearLaunchQuery = _keep,
  });

  final LocalDb db;
  final NotificationService notifications;
  final AlarmService alarms;
  final LocationService location;
  final RecorderService recorder;
  final ExternalService external;
  final OfflineStore offline;
  final bool isWeb;
  final InstallService install;
  final PushService push;

  /// Reads text aloud; null where the shared device voice is used.
  final VoiceService? voice;

  /// The web build's way to hold the next verses in memory, so the player
  /// moves from one to the next without waiting on the network.
  final Future<String?> Function(String url)? audioCopy;

  /// Drops a one-time sign-in code from the page address once it is used, so
  /// a reload does not try to spend it again.
  final void Function() clearLaunchQuery;

  static void _keep() {}
}
