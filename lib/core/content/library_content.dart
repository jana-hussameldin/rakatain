import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rakatain/core/content/quran_data.dart';

/// A verse reference. Text is never stored here; it is read from the mushaf.
/// [from] and [until] mark a word slice short enough for a bio.
class VerseRef {
  const VerseRef({required this.surah, required this.ayah, this.to, this.from, this.until, this.note});

  factory VerseRef.fromJson(Json j) => VerseRef(
    surah: j['s'] as int,
    ayah: j['a'] as int,
    to: j['b'] as int?,
    from: j['i'] as int?,
    until: j['j'] as int?,
    note: j['note'] as String?,
  );

  final int surah;
  final int ayah;
  final int? to;
  final int? from;
  final int? until;
  final String? note;

  bool get hasSlice => from != null;
  String get id => '$surah:$ayah${to == null ? '' : '-$to'}';
}

class VerseTopic {
  VerseTopic.fromJson(Json j)
    : key = j['key'] as String,
      title = j['title'] as String,
      icon = j['icon'] as String,
      keywords = (j['keywords'] as List).cast<String>(),
      verses = [for (final v in (j['verses'] as List).cast<Json>()) VerseRef.fromJson(v)];

  final String key;
  final String title;
  final String icon;
  final List<String> keywords;
  final List<VerseRef> verses;
}

enum PersonGroup { companions, righteous }

class Person {
  Person.fromJson(Json j)
    : key = j['key'] as String,
      group = PersonGroup.values.byName(j['cat'] as String),
      name = j['name'] as String,
      tag = j['tag'] as String,
      story = j['story'] as String,
      lesson = j['lesson'] as String,
      quran = [
        for (final r in (j['quran'] as List).cast<List<dynamic>>())
          VerseRef(surah: r[0] as int, ayah: r[1] as int, to: r[2] == r[1] ? null : r[2] as int),
      ],
      hadith = (j['hadith'] as List).cast<String>(),
      source = j['source'] as String?;

  final String key;
  final PersonGroup group;
  final String name;
  final String tag;
  final String story;
  final String lesson;
  final List<VerseRef> quran;
  final List<String> hadith;
  final String? source;
}

class Strength {
  Strength.fromJson(Json j)
    : key = j['key'] as String,
      title = j['title'] as String,
      line = j['line'] as String,
      hadith = j['hadith'] as String?,
      verse = j['s'] == null ? null : VerseRef.fromJson(j);

  final String key;
  final String title;
  final String line;
  final String? hadith;
  final VerseRef? verse;
}

/// Reading content that is not needed at startup, loaded on first use.
class LibraryContent {
  LibraryContent._(this.topics, this.people, this.strengths, this.weakHadith);

  static Future<LibraryContent> load(AssetBundle bundle) async {
    final j = jsonDecode(await bundle.loadString('assets/content/library.json', cache: false)) as Json;
    List<Json> list(String k) => (j[k] as List).cast<Json>();
    return LibraryContent._(
      [for (final t in list('topics')) VerseTopic.fromJson(t)],
      [for (final p in list('people')) Person.fromJson(p)],
      [for (final s in list('strengths')) Strength.fromJson(s)],
      (j['weak'] as List).cast<String>(),
    );
  }

  final List<VerseTopic> topics;
  final List<Person> people;
  final List<Strength> strengths;
  final List<String> weakHadith;

  VerseTopic topic(String key) => topics.firstWhere((t) => t.key == key);
  Person person(String key) => people.firstWhere((p) => p.key == key);

  /// Topics whose title or keywords contain the query, best match first.
  List<VerseTopic> match(String query) {
    final q = query.trim();
    if (q.isEmpty) return topics;
    int score(VerseTopic t) {
      if (t.title.contains(q)) return 3;
      if (t.keywords.any((k) => k.contains(q) || q.contains(k))) return 2;
      return 0;
    }

    final ranked = [for (final t in topics) (t, score(t))].where((e) => e.$2 > 0).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final e in ranked) e.$1];
  }

  /// One verse per day, stable for the whole day and the same on every device.
  (VerseTopic, VerseRef) verseOfDay(DateTime date) {
    final all = [
      for (final t in topics)
        for (final v in t.verses) (t, v),
    ];
    return all[DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(2026)).inDays % all.length];
  }
}
