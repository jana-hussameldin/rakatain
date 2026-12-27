import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:rakatain/core/domain/arabic.dart';

/// A live Quran station.
class QuranStation {
  const QuranStation({required this.id, required this.name, required this.url, this.official = false});

  final String id;
  final String name;
  final Uri url;

  /// The Cairo Quran Radio itself, shown first.
  final bool official;

  String get tag => 'radio:$id';
}

/// Live Quran stations: the Cairo Quran Radio, then the reciter stations of
/// the MP3Quran library, whose recordings the app already plays.
///
/// Nothing is hard-coded: the Cairo stream address is looked up in the
/// Radio Browser directory each time and kept only when the station's listed
/// homepage is the radio's official site, and the reciter stations are kept
/// only when their name is that of a reciter in the MP3Quran catalogue, so
/// talks, translations and other programmes never appear in the list.
class QuranRadios {
  QuranRadios({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _cairoHome = 'misrquran.gov.eg';
  static const _cairoName = 'القرآن الكريم من القاهرة';
  static const _directories = [
    'de1.api.radio-browser.info',
    'fi1.api.radio-browser.info',
    'de2.api.radio-browser.info',
  ];
  static final _stationsUrl = Uri.https('mp3quran.net', '/api/v3/radios', {'language': 'ar'});
  static const _timeout = Duration(seconds: 15);

  /// Station names that are not recitation, even when a reciter's name is in them.
  static const _notRecitation = [
    'تفسير',
    'ترجمه',
    'فتاوي',
    'رقيه',
    'سيره',
    'قصص',
    'دروس',
    'محاضرات',
    'اذكار',
    'تكبيرات',
    'ادعيه',
    'ابتهالات',
    'مختصر',
  ];

  List<QuranStation>? _cached;

  Future<List<QuranStation>> stations({required Future<List<String>> Function() reciterNames}) async {
    if (_cached case final cached?) return cached;
    final results = await Future.wait([
      _cairo().catchError((Object _) => null),
      _reciterStations(reciterNames).catchError((Object _) => const <QuranStation>[]),
    ]);
    final cairo = results[0] as QuranStation?;
    final reciters = results[1]! as List<QuranStation>;
    final all = [?cairo, ...reciters];
    if (all.isEmpty) throw StateError('no stations');
    return _cached = all;
  }

  Future<QuranStation?> _cairo() async {
    for (final host in _directories) {
      try {
        final response = await _client
            .get(
              Uri.https(host, '/json/stations/search', {
                'name': _cairoName,
                'countrycode': 'EG',
                'hidebroken': 'true',
                'order': 'votes',
                'reverse': 'true',
                'limit': '20',
              }),
              headers: const {'accept': 'application/json'},
            )
            .timeout(_timeout);
        if (response.statusCode != 200) continue;
        final list = jsonDecode(utf8.decode(response.bodyBytes));
        if (list is! List) continue;
        for (final s in list) {
          if (s is! Map) continue;
          final home = Uri.tryParse('${s['homepage'] ?? ''}');
          final url = Uri.tryParse('${s['url_resolved'] ?? ''}');
          if (home == null || url == null) continue;
          final official = home.host == _cairoHome || home.host.endsWith('.$_cairoHome');
          if (!official || url.scheme != 'https' || !url.host.endsWith('radiojar.com')) continue;
          return QuranStation(id: 'cairo', name: 'إذاعة $_cairoName', url: url, official: true);
        }
        return null;
      } on Object {
        // Try the next mirror of the directory.
      }
    }
    return null;
  }

  Future<List<QuranStation>> _reciterStations(Future<List<String>> Function() reciterNames) async {
    final response = await _client.get(_stationsUrl, headers: const {'accept': 'application/json'}).timeout(_timeout);
    if (response.statusCode != 200) throw StateError('radios ${response.statusCode}');
    final names = [
      for (final n in await reciterNames())
        if (normalizeArabic(n).replaceAll(' ', '').length >= 6) normalizeArabic(n).replaceAll(' ', ''),
    ];
    return parseStations(utf8.decode(response.bodyBytes), names);
  }

  /// Keeps the stations named after a reciter in [reciterNames] (already
  /// normalized, spaces removed) and served from the library's own hosts.
  static List<QuranStation> parseStations(String raw, List<String> reciterNames) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['radios'] is! List) throw const FormatException('radios shape');
    final out = <QuranStation>[];
    final seen = <String>{};
    for (final r in decoded['radios'] as List) {
      if (r is! Map || r['id'] == null || r['name'] is! String || r['url'] is! String) continue;
      final url = Uri.tryParse(r['url'] as String);
      if (url == null || url.scheme != 'https' || !_trusted(url.host)) continue;
      final name = (r['name'] as String).trim();
      final key = normalizeArabic(name).replaceAll(' ', '');
      if (_notRecitation.any((w) => key.contains(normalizeArabic(w)))) continue;
      if (!reciterNames.any(key.contains)) continue;
      if (!seen.add(url.toString())) continue;
      out.add(QuranStation(id: '${r['id']}', name: name, url: url));
    }
    return out;
  }

  static bool _trusted(String host) =>
      host == 'mp3quran.net' ||
      host.endsWith('.mp3quran.net') ||
      host == 'qurango.net' ||
      host.endsWith('.qurango.net');
}
