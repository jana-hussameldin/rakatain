import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/l10n/gen/app_localizations.dart';

/// The verses from [from] to [to], or only the first when the passage is too
/// long to quote whole in a post.
String _passage(QuranData quran, int surah, int from, int to, {bool tail = false}) {
  final all = [for (var a = from; a <= to; a++) quran.ayah(surah, a)];
  if (all.join(' ').split(' ').length <= 28) return all.join(' ');
  return tail ? '... ${all.last}' : '${all.first} ...';
}

/// "بين البداية والختام" as a post: how the surah opens, how it closes (or the
/// verse at its heart), then the reflection, told as one flowing piece.
String surahTouchShare(AppLocalizations l, QuranData quran, int surah, Json touch) {
  final info = quran.surah(surah);
  final open = (touch['open'] as List).cast<int>();
  final close = (touch['close'] as List).cast<int>();
  final lines = [l.surahShareOpen(info.name, _passage(quran, surah, open[0], open[1]))];
  if (close[0] > open[1]) {
    final text = _passage(quran, surah, close[0], close[1], tail: true);
    lines.add(close[1] == info.count ? l.surahShareClose(text) : l.surahShareHeart(text));
  }
  return '${lines.join('\n')}\n\n${touch['text']}\n\n${l.shareSign}';
}

/// A told story as a post: who they were, the chapters in order as one
/// narrative, and what to keep from it.
String storyShare(AppLocalizations l, Json c, {required bool female}) {
  const budget = 1100;
  final parts = <String>['${c['name']}: ${c['line']}'];
  if (c['about'] case final String about) parts.add(about);
  var used = parts.join().length;
  var cut = false;
  for (final s in (c['stations'] as List).cast<Json>()) {
    final text = s['text'] as String;
    if (used + text.length > budget) {
      cut = true;
      break;
    }
    parts.add(text);
    used += text.length;
  }
  if (cut) parts.add(l.storyShareMore);
  parts.add(knowThat(l, c['lesson'] as String, female: female));
  return '${parts.join('\n\n')}\n\n${l.shareSign}';
}

/// "خليك عارف إن ..." or "خليكي عارفة إن ...", to whoever is reading.
String knowThat(AppLocalizations l, String lesson, {required bool female}) =>
    female ? l.knowThatF(lesson) : l.knowThatM(lesson);
