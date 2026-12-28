import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:rakatain/core/db/sql_db.dart';
import 'package:rakatain/core/platform/device_services.dart';
import 'package:rakatain/core/platform/platform_setup.dart';

Future<PlatformSetup> openPlatform() async {
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.rakatain.app.audio',
    androidNotificationChannelName: 'Quran audio',
    androidNotificationOngoing: true,
  );
  // A recitation is spoken audio: a call or another app's sound pauses it,
  // and the player is told so, instead of the screen running on in silence.
  await (await AudioSession.instance).configure(const AudioSessionConfiguration.speech());
  return PlatformSetup(
    db: await SqlDb.open(),
    notifications: DeviceNotificationService(),
    alarms: DeviceAlarmService(),
    location: DeviceLocationService(),
    recorder: DeviceRecorderService(),
    external: DeviceExternalService(),
    offline: DeviceOfflineStore(),
    isWeb: false,
  );
}
