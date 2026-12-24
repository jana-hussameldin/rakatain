import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';

/// One place in the app, described the way people ask for it.
class GuideEntry {
  GuideEntry.fromJson(Json j)
    : route = j['route'] as String,
      title = j['title'] as String,
      where = j['where'] as String,
      about = j['about'] as String,
      keywords = (j['keywords'] as List).cast<String>(),
      _folded = [
        for (final k in [j['title'] as String, ...(j['keywords'] as List).cast<String>()]) skeleton(k),
      ];

  final String route;
  final String title;
  final String where;
  final String about;
  final List<String> keywords;
  final List<String> _folded;

  /// Longest keyword found in the text, so "khatma for the deceased" beats
  /// plain "khatma".
  int score(String foldedText) {
    var best = 0;
    for (final k in _folded) {
      if (k.length > best && foldedText.contains(k)) best = k.length;
    }
    return best;
  }
}

class AppGuide {
  AppGuide(this.entries);

  static Future<AppGuide> load(AssetBundle bundle) async {
    final raw = jsonDecode(await bundle.loadString('assets/content/guide.json')) as List;
    return AppGuide([for (final e in raw.cast<Json>()) GuideEntry.fromJson(e)]);
  }

  final List<GuideEntry> entries;

  List<GuideEntry> search(String query, {int limit = 8}) {
    final q = skeleton(query);
    if (q.length < 2) return const [];
    final ranked = [for (final e in entries) (e, e.score(q))].where((e) => e.$2 > 0).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    if (ranked.length < limit) {
      for (final e in entries) {
        if (ranked.length >= limit) break;
        if (ranked.any((r) => r.$1 == e)) continue;
        if (skeleton(e.title).contains(q) || skeleton(e.about).contains(q)) ranked.add((e, 0));
      }
    }
    return [for (final r in ranked.take(limit)) r.$1];
  }

  GuideEntry? best(String text) {
    final hits = search(text, limit: 1);
    return hits.isEmpty ? null : hits.first;
  }

  /// The screen a sentence names in full, as whole words ("افتحلي خلق
  /// الأسبوع"), so a name made of common words is not read as something else.
  GuideEntry? named(String text) {
    final folded = ' ${skeleton(text)} ';
    GuideEntry? found;
    var length = 0;
    for (final e in entries) {
      for (final k in e._folded) {
        if (k.length >= 4 && k.length > length && folded.contains(' $k ')) {
          found = e;
          length = k.length;
        }
      }
    }
    return found;
  }

  List<Map<String, String>> get map => [
    for (final e in entries) {'route': e.route, 'title': e.title, 'about': e.about},
  ];
}
