import 'package:rakatain/core/db/web_db.dart';
import 'package:rakatain/core/platform/platform_setup.dart';
import 'package:rakatain/core/platform/web_services.dart';

Future<PlatformSetup> openPlatform() async => PlatformSetup(
  db: await WebDb.open(),
  notifications: WebNotificationService(),
  alarms: WebAlarmService(),
  location: WebLocationService(),
  recorder: WebRecorderService(),
  external: WebExternalService(),
  offline: WebOfflineStore(),
  isWeb: true,
  install: WebInstallService(),
  push: WebPushService(),
  audioWarm: webAudioWarm,
  mediaProbe: webMediaReading,
  clearLaunchQuery: clearLaunchQuery,
);
