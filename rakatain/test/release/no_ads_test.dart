import 'package:flutter_test/flutter_test.dart';

import '../support/repo.dart';

/// The app is free of ads and tracking by promise to its users. Any package
/// that serves ads or reports usage to a third party fails this check.
void main() {
  const banned = [
    'google_mobile_ads',
    'firebase_analytics',
    'firebase_crashlytics',
    'facebook_audience_network',
    'flutter_facebook',
    'applovin',
    'unity_ads',
    'ironsource',
    'appodeal',
    'startapp',
    'mixpanel',
    'amplitude',
    'appsflyer',
    'adjust_sdk',
    'onesignal',
  ];

  test('no advertising or tracking packages', () {
    final pubspec = readText('pubspec.yaml');
    for (final name in banned) {
      expect(pubspec.contains(name), isFalse, reason: name);
    }
  });

  test('the manifest strips the advertising ID', () {
    final manifest = readText('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('com.google.android.gms.permission.AD_ID" tools:node="remove"'));
  });
}
