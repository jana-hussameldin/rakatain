import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:rakatain/core/content/quran_data.dart';

export 'package:rakatain/core/content/quran_data.dart';

class HadithEntry {
  HadithEntry(this.id, this.text, this.sources, this.grade) : isDua = text.contains('\u064E');
  final String id;
  final String text;
  final List<String> sources;
  final String? grade;
  final bool isDua;
}

class Evidence {
  const Evidence({this.hadith, this.surah, this.ayah, this.from = 0, this.until});

  factory Evidence.fromJson(Json j) => Evidence(
    hadith: j['hadith'] as String?,
    surah: j['s'] as int?,
    ayah: j['a'] as int?,
    from: (j['i'] as int?) ?? 0,
    until: j['j'] as int?,
  );

  final String? hadith;
  final int? surah;
  final int? ayah;
  final int from;
  final int? until;
}

/// A question whose every answer has its own reply. A verse or hadith is
/// attached to an answer only when it speaks to that answer.
class FlowQuestion {
  FlowQuestion(this.text, this.options, this.multi, this.replies, this.evidence);
  final String text;
  final List<String> options;
  final bool multi;

  /// Each answer may carry several replies and proofs; a reader who goes
  /// through the questions again meets the next one instead of a repeat.
  final Map<String, List<String>> replies;
  final Map<String, List<Evidence>> evidence;

  String? replyFor(String option, int turn) => _pick(replies[option], turn);
  Evidence? evidenceFor(String option, int turn) => _pick(evidence[option], turn);

  static T? _pick<T>(List<T>? items, int turn) => items == null || items.isEmpty ? null : items[turn % items.length];
}

List<T> _oneOrMany<T>(Object? value, T Function(Object?) read) =>
    value is List ? [for (final v in value) read(v)] : [read(value)];

class QuestionPart {
  QuestionPart(this.key, this.label, this.questions);
  final String key;
  final String label;
  final List<FlowQuestion> questions;
}

class Dhikr {
  Dhikr.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      text = j['text'] as String?,
      count = j['count'] as int,
      sources = (j['src'] as List).cast<String>(),
      surah = (j['quran'] as Json?)?['s'] as int?,
      from = (j['quran'] as Json?)?['a'] as int?,
      to = (j['quran'] as Json?)?['b'] as int?,
      virtue = j['virtue'] as String?;

  final String id;
  final String title;
  final String? text;
  final int count;
  final List<String> sources;
  final int? surah;
  final int? from;
  final int? to;
  final String? virtue;
}

/// Everything read-only the app ships with, parsed once at startup.
class AppContent {
  AppContent({
    required this.quran,
    required this.hadith,
    required this.parts,
    required this.intake,
    required this.adhkar,
    required this.duas,
    required this.collections,
    required this.nawafil,
    required this.names,
    required this.tajweed,
    required this.fiqh,
    required this.quiz,
    required this.stories,
    required this.seerah,
    required this.seasons,
    required this.kid,
    required this.messages,
    required this.rafiqLexicon,
  });

  final QuranData quran;
  final Map<String, HadithEntry> hadith;
  final Map<String, QuestionPart> parts;
  final Json intake;
  final Map<String, List<Dhikr>> adhkar;
  final List<Json> duas;
  final List<Json> collections;
  final List<Json> nawafil;
  final List<Json> names;
  final List<Json> tajweed;
  final List<Json> fiqh;
  final List<Json> quiz;
  final List<Json> stories;
  final List<Json> seerah;
  final List<Json> seasons;
  final Json kid;
  final Json messages;
  final Json rafiqLexicon;

  static Future<AppContent> load(AssetBundle bundle) async {
    // Decoding runs off the UI isolate so the first frame is not held up by the
    // mushaf, which is the largest file by far.
    Future<dynamic> read(String name) async {
      final raw = await bundle.loadString('assets/content/$name.json', cache: false);
      return raw.length > 100000 ? compute(jsonDecode, raw) : jsonDecode(raw);
    }

    List<Json> list(dynamic v) => (v as List).cast<Json>();
    final results = await Future.wait([
      for (final n in [
        'quran',
        'hadith',
        'questions',
        'intake',
        'adhkar',
        'duas',
        'collections',
        'nawafil',
        'names',
        'tajweed',
        'fiqh',
        'quiz',
        'stories',
        'seerah',
        'seasons',
        'kid',
        'messages',
        'rafiq',
      ])
        read(n),
    ]);
    final hadith = (results[1] as Json).map(
      (k, v) =>
          MapEntry(k, HadithEntry(k, v['text'] as String, (v['src'] as List).cast<String>(), v['grade'] as String?)),
    );
    final parts = <String, QuestionPart>{};
    for (final p in list(results[2])) {
      parts[p['key'] as String] = QuestionPart(p['key'] as String, p['short'] as String, [
        for (final q in list(p['questions']))
          FlowQuestion(
            q['q'] as String,
            (q['options'] as List).cast<String>(),
            q['multi'] as bool,
            (q['replies'] as Json).map((k, v) => MapEntry(k, _oneOrMany(v, (x) => x! as String))),
            (q['evidence'] as Json).map((k, v) => MapEntry(k, _oneOrMany(v, (x) => Evidence.fromJson(x! as Json)))),
          ),
      ]);
    }
    final adhkar = (results[4] as Json).map((k, v) => MapEntry(k, [for (final z in list(v)) Dhikr.fromJson(z)]));
    return AppContent(
      quran: QuranData.fromJson(results[0] as Json),
      hadith: hadith,
      parts: parts,
      intake: results[3] as Json,
      adhkar: adhkar,
      duas: list(results[5]),
      collections: list(results[6]),
      nawafil: list(results[7]),
      names: list(results[8]),
      tajweed: list(results[9]),
      fiqh: list(results[10]),
      quiz: list(results[11]),
      stories: list(results[12]),
      seerah: list(results[13]),
      seasons: list(results[14]),
      kid: results[15] as Json,
      messages: results[16] as Json,
      rafiqLexicon: results[17] as Json,
    );
  }

  static Future<Map<int, String>> loadTafsir(AssetBundle bundle, int surah) async {
    final raw = jsonDecode(await bundle.loadString('assets/content/tafsir/$surah.json', cache: false)) as Json;
    return raw.map((k, v) => MapEntry(int.parse(k), v as String));
  }
}
