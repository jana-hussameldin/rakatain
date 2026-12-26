import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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
  return PlatformSetup(
    db: await SqlDb.open(),
    notifications: DeviceNotificationService(),
    alarms: DeviceAlarmService(),
    location: DeviceLocationService(),
    recorder: DeviceRecorderService(),
    external: DeviceExternalService(),
    offline: DeviceOfflineStore(),
    isWeb: false,
    audioCopy: _verseCopy,
  );
}

/// The next verses of a recitation, fetched to a temporary file while the
/// current one plays, so the player moves on without stopping to load.
Future<String?> _verseCopy(String url) async {
  final address = Uri.tryParse(url);
  if (address == null || !address.isScheme('https') && !address.isScheme('http')) return null;
  try {
    final folder = Directory(p.join((await getTemporaryDirectory()).path, 'verse_audio'));
    final file = File(p.join(folder.path, '${url.hashCode.toUnsigned(32)}${p.extension(address.path)}'));
    if (await file.exists() && await file.length() > 0) return file.uri.toString();
    await folder.create(recursive: true);
    final response = await http.get(address).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
    final part = File('${file.path}.part');
    await part.writeAsBytes(response.bodyBytes, flush: true);
    await part.rename(file.path);
    return file.uri.toString();
  } on Object {
    return null;
  }
}
