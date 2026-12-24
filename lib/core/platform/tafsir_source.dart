import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Al-Tafsir al-Wasit by Sheikh Muhammad Sayyid Tantawi, fetched per surah on
/// first use and kept on the device. It is too large to ship in the app.
class WasitTafsir {
  WasitTafsir({required this.root, http.Client? client}) : _client = client ?? http.Client();

  final String root;
  final http.Client _client;

  static const _host = 'raw.githubusercontent.com';
  static const _path = '/spa5k/tafsir_api/main/tafsir/ar-tafsir-al-wasit';
  static const _maxBytes = 6 * 1024 * 1024;

  Future<Map<int, String>> surah(int surah) async {
    if (surah < 1 || surah > 114) throw ArgumentError.value(surah, 'surah');
    if (kIsWeb) return _parse(await _fetch(surah), expectSurah: surah);
    final file = File('$root/$surah.json');
    if (await file.exists()) {
      try {
        return _parse(await file.readAsString());
      } on FormatException {
        await file.delete();
      }
    }
    final raw = await _fetch(surah);
    final parsed = _parse(raw, expectSurah: surah);
    await file.parent.create(recursive: true);
    await file.writeAsString(raw, flush: true);
    return parsed;
  }

  Future<String> _fetch(int surah) async {
    final url = Uri.https(_host, '$_path/$surah.json');
    final response = await _client.get(url).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) throw StateError('tafsir ${response.statusCode}');
    if (response.bodyBytes.length > _maxBytes) throw StateError('tafsir too large');
    return utf8.decode(response.bodyBytes);
  }

  static Map<int, String> _parse(String raw, {int? expectSurah}) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('tafsir shape');
    final out = <int, String>{};
    for (final e in decoded) {
      if (e is! Map || e['ayah'] is! int || e['text'] is! String) continue;
      if (expectSurah != null && e['surah'] != expectSurah) throw const FormatException('wrong surah');
      out[e['ayah'] as int] = (e['text'] as String).trim();
    }
    if (out.isEmpty) throw const FormatException('empty tafsir');
    return out;
  }
}
