import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rakatain/core/content/quran_data.dart';

/// One prayer as the widget receives it: a name to draw and the instant it
/// happens. The clock time is formatted on the device at render time, so a
/// timezone or daylight-saving change cannot leave a stale time on screen.
class WidgetPrayer {
  const WidgetPrayer(this.name, this.at);
  final String name;
  final DateTime at;
}

/// Pushes what the home screen widget shows. Android only for now: the iOS
/// widget needs a WidgetKit extension target added in Xcode.
class HomeWidgetBridge {
  const HomeWidgetBridge();

  static const _channel = MethodChannel('rakatain/widget');

  /// Bumped whenever the payload shape changes, so a widget installed by an
  /// older build is re-rendered rather than read as if it were current.
  static const payloadVersion = 2;

  static Future<void> Function(String route)? _onRoute;

  /// The route the widget asked for when it launched a cold start, or null.
  /// Whether the launcher can place the widget when the app asks.
  static Future<bool> canPin() => _call<bool>('canPin', null, false);

  /// Asks the launcher to place the widget; the system shows its own preview
  /// and confirmation. False when it cannot.
  static Future<bool> pin({bool small = false}) => _call<bool>('pin', small ? 'small' : 'large', false);

  /// How many of the app's widgets are on the home screen.
  static Future<int> placed() => _call<int>('placed', null, 0);

  static Future<T> _call<T>(String method, Object? args, T fallback) async {
    if (kIsWeb || !Platform.isAndroid) return fallback;
    try {
      return await _channel.invokeMethod<T>(method, args) ?? fallback;
    } on PlatformException {
      return fallback;
    } on MissingPluginException {
      return fallback;
    }
  }

  static String? initialRoute() {
    if (kIsWeb || !Platform.isAndroid) return null;
    final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    return route.isEmpty || route == '/' ? null : route;
  }

  /// Routes the widget asks for while the app is already running. The activity
  /// is singleTop, so a tap arrives as a new intent instead of a new engine.
  static void listenRoutes(Future<void> Function(String route) onRoute) {
    if (kIsWeb || !Platform.isAndroid) return;
    _onRoute = onRoute;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'open') return null;
      final route = call.arguments as String?;
      final handler = _onRoute;
      if (route == null || route.isEmpty || handler == null) return null;
      await handler(route);
      return null;
    });
  }

  static void stopListening() {
    if (kIsWeb || !Platform.isAndroid) return;
    _onRoute = null;
    _channel.setMethodCallHandler(null);
  }

  Future<void> update({
    required String locationLabel,
    required String calcMethod,
    required List<WidgetPrayer> prayers,
    required String verse,
    required String reference,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final data = jsonEncode({
      'version': payloadVersion,
      'locationLabel': locationLabel,
      'calcMethod': calcMethod,
      'prayers': [
        for (final p in prayers) {'name': p.name, 'at': p.at.millisecondsSinceEpoch},
      ],
      'verse': forSystemFont(verse),
      'ref': reference,
    });
    try {
      await _channel.invokeMethod<bool>('update', data);
    } on PlatformException {
      // A missing widget host is not an error worth surfacing.
    } on MissingPluginException {
      // Engines started without the activity, such as background isolates.
    }
  }
}
