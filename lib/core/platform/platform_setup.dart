import 'package:rakatain/core/db/local_db.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/shared_services.dart';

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
    this.audioWarm,
    this.mediaProbe,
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

  /// Fetches an upcoming verse ahead of the player on the web, where the
  /// player itself does not load the next one in advance.
  final Future<void> Function(String url)? audioWarm;

  /// The browser's own audio element, read to follow its real position and
  /// to notice a pause from outside the app.
  final MediaReading? Function()? mediaProbe;

  /// Drops a one-time sign-in code from the page address once it is used, so
  /// a reload does not try to spend it again.
  final void Function() clearLaunchQuery;

  static void _keep() {}
}
