import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// One recorded mushaf by a reciter: a riwaya and the surahs it covers.
class Moshaf {
  const Moshaf({required this.id, required this.name, required this.server, required this.surahs});

  final int id;
  final String name;
  final Uri server;
  final Set<int> surahs;

  bool get complete => surahs.length == 114;

  Uri urlFor(int surah) => server.resolve('${surah.toString().padLeft(3, '0')}.mp3');
}

class LibraryReciter {
  const LibraryReciter({required this.id, required this.name, required this.moshafs});

  final int id;
  final String name;
  final List<Moshaf> moshafs;
}

/// Where one verse starts and ends inside a whole-surah recording.
class AyahTiming {
  const AyahTiming(this.ayah, this.start, this.end);

  final int ayah;
  final Duration start;
  final Duration end;
}

/// The verse heard at [position] in a whole-surah recording, or null when
/// the timings were not made for this exact recording: they must end where
/// the recording ends, or a mark would point at the wrong verse.
int? ayahAt(List<AyahTiming> timings, Duration position, Duration? duration) {
  if (timings.isEmpty) return null;
  final total = duration?.inMilliseconds ?? 0;
  final end = timings.last.end.inMilliseconds;
  if (total <= 0 || end <= 0) return null;
  final gap = (total - end).abs();
  if (gap > 4000 && gap / total > 0.01) return null;
  var current = timings.first.ayah;
  for (final t in timings) {
    if (t.start > position) break;
    current = t.ayah;
  }
  return current;
}

/// Full-surah recordings from the mp3quran catalogue, with offline copies.
///
/// Only https URLs on the catalogue's own hosts are accepted, both for the
/// catalogue entries and for downloads, so a tampered response cannot point
/// the player or the downloader anywhere else.
class RecitationLibrary {
  RecitationLibrary({required this.root, http.Client? client}) : _client = client ?? http.Client();

  /// Directory owned by the app where the catalogue and downloads are kept.
  final String root;
  final http.Client _client;

  static final catalogUrl = Uri.https('mp3quran.net', '/api/v3/reciters', {'language': 'ar'});
  static const _maxCatalogBytes = 8 * 1024 * 1024;
  static const _maxSurahBytes = 200 * 1024 * 1024;
  static const _catalogMaxAge = Duration(days: 7);

  List<LibraryReciter>? _reciters;
  final _active = <String, StreamController<double>>{};

  static final _timingReadsUrl = Uri.https('mp3quran.net', '/api/v3/ayat_timing/reads');
  Map<String, int>? _timingReads;
  final _timings = <String, List<AyahTiming>>{};

  /// Timings already fetched for this recording, without waiting.
  List<AyahTiming>? knownTimings(Uri server, int surah) => _timings['${_folderKey(server)}|$surah'];

  /// Verse timings for a recording, for the mushafs mp3quran has timed. Null
  /// when this recording has none, so the player shows the text unmarked.
  Future<List<AyahTiming>?> timings(Uri server, int surah) async {
    final folder = _folderKey(server);
    final cacheKey = '$folder|$surah';
    if (_timings[cacheKey] case final known?) return known;
    try {
      final reads = _timingReads ??= await _fetchTimingReads();
      final read = reads[folder];
      if (read == null) return null;
      final url = Uri.https('mp3quran.net', '/api/v3/ayat_timing', {'surah': '$surah', 'read': '$read'});
      final response = await _client.get(url).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final rows = jsonDecode(utf8.decode(response.bodyBytes));
      if (rows is! List) return null;
      num? number(Object? v) => v is num ? v : num.tryParse('$v');
      final list = <AyahTiming>[
        for (final r in rows)
          if (r is Map)
            if ((number(r['ayah']), number(r['start_time']), number(r['end_time'])) case (
              final ayah?,
              final start?,
              final end?,
            ) when ayah >= 1)
              AyahTiming(ayah.toInt(), Duration(milliseconds: start.round()), Duration(milliseconds: end.round())),
      ]..sort((a, b) => a.start.compareTo(b.start));
      if (list.isEmpty) return null;
      return _timings[cacheKey] = list;
    } on Object {
      return null;
    }
  }

  Future<Map<String, int>> _fetchTimingReads() async {
    final response = await _client.get(_timingReadsUrl).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const {};
    final rows = jsonDecode(utf8.decode(response.bodyBytes));
    if (rows is! List) return const {};
    return {
      for (final r in rows)
        if (r is Map && r['id'] is int && r['folder_url'] is String)
          _folderKey(Uri.parse(r['folder_url'] as String)): r['id'] as int,
    };
  }

  /// The folder of a recording, without scheme, server number or trailing
  /// slash, so the catalogue's server and the timing list's folder compare equal.
  static String _folderKey(Uri uri) => uri.path.replaceAll(RegExp(r'/+$'), '').toLowerCase();

  static bool isTrustedHost(Uri uri) =>
      uri.scheme == 'https' && (uri.host == 'mp3quran.net' || uri.host.endsWith('.mp3quran.net'));

  File get _catalogFile => File('$root/catalog.json');

  /// Cached catalogue first; the network is used when it is missing, stale or
  /// [refresh] is set. A failed refresh falls back to the cached copy.
  Future<List<LibraryReciter>> reciters({bool refresh = false}) async {
    if (_reciters != null && !refresh) return _reciters!;
    // The browser has no writable folder; its HTTP cache keeps the catalogue.
    if (kIsWeb) return _reciters = parseCatalog(await _fetchCatalog());
    final cached = await _readCache();
    final stale = cached == null || DateTime.now().difference(cached.$2) > _catalogMaxAge;
    if (!refresh && !stale) return _reciters = cached.$1;
    try {
      final raw = await _fetchCatalog();
      final parsed = parseCatalog(raw);
      if (parsed.isNotEmpty) {
        await Directory(root).create(recursive: true);
        await _catalogFile.writeAsString(raw, flush: true);
        return _reciters = parsed;
      }
    } on Object {
      if (cached == null) rethrow;
    }
    return _reciters = cached!.$1;
  }

  Future<(List<LibraryReciter>, DateTime)?> _readCache() async {
    final file = _catalogFile;
    if (!await file.exists()) return null;
    try {
      return (parseCatalog(await file.readAsString()), await file.lastModified());
    } on FormatException {
      await file.delete();
      return null;
    }
  }

  Future<String> _fetchCatalog() async {
    final response = await _client
        .get(catalogUrl, headers: const {'accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw StateError('catalog ${response.statusCode}');
    if (response.bodyBytes.length > _maxCatalogBytes) throw StateError('catalog too large');
    return utf8.decode(response.bodyBytes);
  }

  /// Parses the catalogue defensively: entries with a missing field, an
  /// unexpected type or an untrusted server are dropped rather than trusted.
  static List<LibraryReciter> parseCatalog(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map || decoded['reciters'] is! List) throw const FormatException('catalog shape');
    final out = <LibraryReciter>[];
    for (final r in decoded['reciters'] as List) {
      if (r is! Map || r['id'] is! int || r['name'] is! String || r['moshaf'] is! List) continue;
      final moshafs = <Moshaf>[];
      for (final m in r['moshaf'] as List) {
        if (m is! Map || m['id'] is! int || m['name'] is! String || m['server'] is! String) continue;
        final server = Uri.tryParse(m['server'] as String);
        if (server == null || !isTrustedHost(server)) continue;
        final surahs = {
          for (final s in '${m['surah_list'] ?? ''}'.split(','))
            if (int.tryParse(s.trim()) case final n? when n >= 1 && n <= 114) n,
        };
        if (surahs.isEmpty) continue;
        final base = server.path.endsWith('/') ? server : server.replace(path: '${server.path}/');
        moshafs.add(Moshaf(id: m['id'] as int, name: (m['name'] as String).trim(), server: base, surahs: surahs));
      }
      if (moshafs.isNotEmpty) {
        out.add(LibraryReciter(id: r['id'] as int, name: (r['name'] as String).trim(), moshafs: moshafs));
      }
    }
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  String _pathFor(Moshaf moshaf, int surah) => '$root/${moshaf.id}/${surah.toString().padLeft(3, '0')}.mp3';

  /// Offline copies are an app-only feature; the web build always streams.
  static bool get canDownload => !kIsWeb;

  Future<bool> isDownloaded(Moshaf moshaf, int surah) async =>
      canDownload && await File(_pathFor(moshaf, surah)).exists();

  Future<Set<int>> downloaded(Moshaf moshaf) async {
    if (!canDownload) return {};
    final dir = Directory('$root/${moshaf.id}');
    if (!await dir.exists()) return {};
    final found = <int>{};
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.mp3')) continue;
      final n = int.tryParse(f.uri.pathSegments.last.split('.').first);
      if (n != null) found.add(n);
    }
    return found;
  }

  /// Local file when downloaded, otherwise the stream URL.
  Future<String> sourceFor(Moshaf moshaf, int surah) async {
    if (!canDownload) return moshaf.urlFor(surah).toString();
    final file = File(_pathFor(moshaf, surah));
    return await file.exists() ? file.uri.toString() : moshaf.urlFor(surah).toString();
  }

  /// Progress from 0 to 1 while a download for the same file is running.
  Stream<double>? progress(Moshaf moshaf, int surah) => _active[_pathFor(moshaf, surah)]?.stream;

  /// Streams to a temporary file and renames it only when complete, so a
  /// cancelled or failed download never leaves a broken track behind.
  Future<void> download(Moshaf moshaf, int surah) async {
    if (!canDownload) throw UnsupportedError('downloads need the installed app');
    final target = _pathFor(moshaf, surah);
    if (_active.containsKey(target) || await File(target).exists()) return;
    final url = moshaf.urlFor(surah);
    if (!isTrustedHost(url)) throw HttpException('untrusted host', uri: url);
    final progress = _active[target] = StreamController<double>.broadcast();
    final part = File('$target.part');
    try {
      await part.parent.create(recursive: true);
      final response = await _client.send(http.Request('GET', url)).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw HttpException('download ${response.statusCode}', uri: url);
      final type = response.headers['content-type'] ?? '';
      if (!type.startsWith('audio/') && type != 'application/octet-stream') {
        throw HttpException('unexpected type $type', uri: url);
      }
      final total = response.contentLength;
      if (total != null && total > _maxSurahBytes) throw HttpException('file too large', uri: url);
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.stream.timeout(const Duration(seconds: 60))) {
          received += chunk.length;
          if (received > _maxSurahBytes) throw HttpException('file too large', uri: url);
          sink.add(chunk);
          if (total != null && total > 0) progress.add(received / total);
        }
      } finally {
        await sink.close();
      }
      if (received == 0 || (total != null && received != total)) throw HttpException('incomplete', uri: url);
      await part.rename(target);
      progress.add(1);
    } on Object {
      if (await part.exists()) await part.delete();
      rethrow;
    } finally {
      _active.remove(target);
      await progress.close();
    }
  }

  Future<void> remove(Moshaf moshaf, int surah) async {
    if (!canDownload) return;
    final file = File(_pathFor(moshaf, surah));
    if (await file.exists()) await file.delete();
  }
}
