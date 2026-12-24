import 'package:flutter/services.dart';

/// Why a reminder can go quiet on some phones, and where to fix it.
///
/// Xiaomi, Oppo (and Realme and OnePlus, which share the firmware) and Samsung
/// stop background apps more aggressively than Android asks them to. That is
/// the usual reason an adhan or a daily reminder arrives late or not at all,
/// and the setting is never on Android's own battery screen.
///
/// This file deliberately has no `dart:io` import: the settings screen that
/// shows it is also built for the web, where the channel simply answers
/// nothing.
class BatteryGuidance {
  const BatteryGuidance(this.maker, this.title, this.body, this.action);
  final String maker;
  final String title;
  final String body;
  final String action;
}

const _channel = MethodChannel('rakatain/system');

/// The maker's name as the platform reports it, lowercased for matching.
Future<String> _maker() async {
  try {
    return (await _channel.invokeMethod<String>('maker') ?? '').toLowerCase();
  } on PlatformException {
    return '';
  } on MissingPluginException {
    return '';
  }
}

/// True while the app is not on the phone's battery-saver exemption list.
Future<bool> _restricted() async {
  try {
    return await _channel.invokeMethod<bool>('batteryRestricted') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Advice for a phone that is holding background work back, or null when there
/// is nothing to warn about (or nothing this build can ask).
Future<BatteryGuidance?> readBatteryGuidance() async {
  if (!await _restricted()) return null;
  return batteryAdviceFor(await _maker());
}

/// Opens the maker's own battery screen for this app; false when no screen
/// could be opened.
Future<bool> openBatterySettings() async {
  try {
    return await _channel.invokeMethod<bool>('openBatterySettings') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// The advice itself, kept apart from the channel so it can be shown or tested
/// without a device.
BatteryGuidance batteryAdviceFor(String maker) {
  final m = maker.toLowerCase();
  if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
    return const BatteryGuidance(
      'xiaomi',
      'خلّي ركعتين تشتغل في الخلفية',
      'على شاومي: افتح إعدادات الجهاز ← التطبيقات ← ركعتين ← التوفير في الطاقة، واختار «بلا قيود»، '
          'وبعدها فعّل «بدء تلقائي» من شاشة الأمان.',
      'افتح إعدادات البطارية',
    );
  }
  if (m.contains('oppo') || m.contains('realme') || m.contains('oneplus')) {
    return const BatteryGuidance(
      'oppo',
      'خلّي ركعتين تشتغل في الخلفية',
      'على أوبو: افتح إعدادات الجهاز ← البطارية ← تحسين استهلاك الطاقة ← ركعتين، واسمح له '
          'بالتشغيل التلقائي في الخلفية.',
      'افتح إعدادات البطارية',
    );
  }
  if (m.contains('samsung')) {
    return const BatteryGuidance(
      'samsung',
      'خلّي ركعتين تشتغل في الخلفية',
      'على سامسونج: افتح الإعدادات ← العناية بالبطارية ← حدود استخدام الخلفية، وخلّي ركعتين '
          'في قائمة «التطبيقات التي لا تنام».',
      'افتح إعدادات البطارية',
    );
  }
  return const BatteryGuidance(
    'android',
    'خلّي ركعتين تشتغل في الخلفية',
    'افتح إعدادات الجهاز ← التطبيقات ← ركعتين ← البطارية، واسمح بالعمل في الخلفية.',
    'افتح إعدادات البطارية',
  );
}
