/// A stretch of one surah read in a rak'ah.
class QiyamPart {
  const QiyamPart(this.surah, this.from, this.to);

  final int surah;
  final int from;
  final int to;

  int get length => to - from + 1;
}

/// What to recite tonight: a run of surahs read in order, shared out over the
/// rak'ahs so each holds about the same number of verses.
class QiyamPlan {
  const QiyamPlan(this.rakaat);

  final List<List<QiyamPart>> rakaat;

  int get verses => rakaat.fold(0, (sum, r) => sum + r.fold(0, (s, p) => s + p.length));

  QiyamPart get first => rakaat.first.first;

  /// Every surah read tonight, once each, in order.
  List<int> get surahs => [
    for (final r in rakaat)
      for (final p in r) p.surah,
  ].fold(<int>[], (list, s) => list.isNotEmpty && list.last == s ? list : (list..add(s)));
}

/// Builds tonight's plan from the verse count of every surah (index 0 is
/// al-Fatiha, which is read in every rak'ah and so never counted).
///
/// The run of surahs is picked among every run that reaches [verses] without
/// going far past it, a different one each [night], so the same choice gives
/// a new reading each night. Runs nearer the end of the mushaf come first:
/// they are the ones most people know by heart.
QiyamPlan planQiyam({required List<int> counts, required int rakaat, required int verses, required int night}) {
  assert(rakaat > 0 && verses > 0 && counts.length == 114);
  // Every rak'ah holds at least one verse.
  verses = verses < rakaat ? rakaat : verses;
  final runs = <(int, int)>[];
  for (var start = 114; start >= 2; start--) {
    var sum = 0;
    for (var end = start; end <= 114; end++) {
      sum += counts[end - 1];
      if (sum >= verses) {
        if (sum <= verses * 1.3 + 4) runs.add((start, end));
        break;
      }
    }
  }
  // A target longer than any run that ends in time is read from one long run
  // that starts where it must.
  if (runs.isEmpty) {
    var sum = 0;
    var start = 114;
    while (start > 2 && sum < verses) {
      sum += counts[start - 1];
      start--;
    }
    runs.add((start + 1, 114));
  }
  final (start, end) = runs[night % runs.length];

  final all = <(int, int)>[
    for (var s = start; s <= end; s++)
      for (var a = 1; a <= counts[s - 1]; a++) (s, a),
  ];
  final n = rakaat.clamp(1, all.length);
  // Each cut falls where a surah starts when one is near, so a short surah is
  // read whole in one rak'ah rather than split between two.
  final per = all.length / n;
  final reach = (per * 0.4).floor();
  final cuts = <int>[0];
  for (var r = 1; r < n; r++) {
    final ideal = (per * r).round();
    var cut = ideal;
    for (var d = 0; d <= reach; d++) {
      final before = ideal - d;
      final after = ideal + d;
      if (before > cuts.last && all[before].$2 == 1) {
        cut = before;
        break;
      }
      if (after < all.length - (n - r - 1) && all[after].$2 == 1) {
        cut = after;
        break;
      }
    }
    cuts.add(cut.clamp(cuts.last + 1, all.length - (n - r)));
  }
  cuts.add(all.length);
  final perRakah = [for (var r = 0; r < n; r++) all.sublist(cuts[r], cuts[r + 1])];
  return QiyamPlan([for (final verses in perRakah) _parts(verses)]);
}

List<QiyamPart> _parts(List<(int, int)> verses) {
  final parts = <QiyamPart>[];
  for (final (s, a) in verses) {
    if (parts.isNotEmpty && parts.last.surah == s && parts.last.to == a - 1) {
      parts[parts.length - 1] = QiyamPart(s, parts.last.from, a);
    } else {
      parts.add(QiyamPart(s, a, a));
    }
  }
  return parts;
}

/// Where the reader stands with qiyam, from the nights they marked as prayed
/// and the days they opened the qiyam page.
enum QiyamMood {
  /// Never marked a night yet.
  start,

  /// Prayed last night.
  prayedLastNight,

  /// Came to the page yesterday but did not mark the night.
  meantToYesterday,

  /// Prayed in the last week, but not last night.
  slipped,

  /// Has prayed before, but not for over a week.
  away,
}

/// The night a moment belongs to: the hours after midnight count with the
/// evening before, so a prayer at 3 a.m. belongs to the previous date.
DateTime nightOf(DateTime at) {
  final shifted = at.subtract(const Duration(hours: 12));
  return DateTime(shifted.year, shifted.month, shifted.day);
}

class QiyamStanding {
  const QiyamStanding(this.mood, {this.streak = 0, this.daysSince, this.lastRakaat});

  final QiyamMood mood;

  /// Nights prayed in a row, ending last night.
  final int streak;
  final int? daysSince;
  final int? lastRakaat;

  /// [prayed] are the moments a night was marked, with its rak'ahs; [visits]
  /// the moments the page was opened.
  factory QiyamStanding.of({
    required DateTime now,
    required List<(DateTime, int)> prayed,
    required List<DateTime> visits,
  }) {
    final tonight = nightOf(now);
    final lastNight = tonight.subtract(const Duration(days: 1));
    final nights = {for (final (at, _) in prayed) nightOf(at)};
    if (nights.isEmpty) {
      final cameYesterday = visits.any((v) => nightOf(v) == lastNight);
      return QiyamStanding(cameYesterday ? QiyamMood.meantToYesterday : QiyamMood.start);
    }
    final latest = prayed.reduce((a, b) => a.$1.isAfter(b.$1) ? a : b);
    final lastNightPrayed = nights.contains(lastNight) || nights.contains(tonight);
    if (lastNightPrayed) {
      var streak = 0;
      var night = nights.contains(tonight) ? tonight : lastNight;
      while (nights.contains(night)) {
        streak++;
        night = night.subtract(const Duration(days: 1));
      }
      return QiyamStanding(QiyamMood.prayedLastNight, streak: streak, lastRakaat: latest.$2);
    }
    final since = tonight.difference(nightOf(latest.$1)).inDays;
    if (visits.any((v) => nightOf(v) == lastNight)) {
      return QiyamStanding(QiyamMood.meantToYesterday, daysSince: since, lastRakaat: latest.$2);
    }
    return QiyamStanding(since <= 7 ? QiyamMood.slipped : QiyamMood.away, daysSince: since, lastRakaat: latest.$2);
  }

  /// The rak'ahs to suggest tonight: a step up after a good night, a gentle
  /// start after a missed one.
  int get suggestedRakaat => switch (mood) {
    QiyamMood.prayedLastNight => (lastRakaat ?? 2) >= 8 ? 11 : ((lastRakaat ?? 2) >= 4 ? 8 : 4),
    QiyamMood.slipped => 2,
    _ => 2,
  };

  int get suggestedVerses => switch (mood) {
    QiyamMood.prayedLastNight => streak >= 3 ? 100 : 10,
    _ => 10,
  };
}
