import 'package:rakatain/core/domain/arabic.dart';

enum RafiqIntentType {
  openSurah,
  openPage,
  adhkar,
  prayerTimes,
  qibla,
  logPrayer,
  dua,
  whatNow,
  weekReport,
  explain,
  testMe,
  lighten,
  distress,
  needsHuman,
  identity,
  weakHadith,
  namesHelp,
  unknown,
}

class RafiqIntent {
  const RafiqIntent(this.type, {this.surah, this.page, this.prayerIndex, this.adhkarKey});
  final RafiqIntentType type;
  final int? surah;
  final int? page;
  final int? prayerIndex;
  final String? adhkarKey;
}

/// Understands the fixed commands locally from a word list shipped with the
/// content. No text leaves the device for these, and a safety match always wins
/// over a feature match.
class RafiqMatcher {
  RafiqMatcher(List<String> surahNames, this._lexicon)
    : _surahs = {
        for (var i = 0; i < surahNames.length; i++)
          normalizeArabic(surahNames[i]).replaceFirst(_article, ''): i + 1,
      };

  final Map<String, int> _surahs;
  final Map<String, dynamic> _lexicon;

  static final _article = RegExp('^\u0627\u0644');

  List<String> _words(String key) => (_lexicon[key] as List).cast<String>();
  String _word(String key) => _lexicon[key] as String;
  bool _any(String text, String key) => _words(key).any(text.contains);

  RafiqIntent match(String raw) {
    var text = normalizeArabic(raw);
    if (text.startsWith(_word('wake'))) text = text.substring(_word('wake').length).trim();
    for (final fold in (_lexicon['folds'] as List).cast<List<dynamic>>()) {
      text = text.replaceAll(fold[0] as String, fold[1] as String);
    }
    if (text.isEmpty) return const RafiqIntent(RafiqIntentType.unknown);
    if (_any(text, 'distress')) return const RafiqIntent(RafiqIntentType.distress);
    if (_any(text, 'identity') && _any(text, 'you')) return const RafiqIntent(RafiqIntentType.identity);
    if (_any(text, 'weak') || (text.contains(_word('sound')) && text.contains(_word('hadith'))))
      return const RafiqIntent(RafiqIntentType.weakHadith);
    final tokens = text.split(' ');
    if (_words('ruling').any(tokens.contains)) return const RafiqIntent(RafiqIntentType.needsHuman);
    if (_lexicon['afterPrayer'] != null && _any(text, 'afterPrayer')) {
      return const RafiqIntent(RafiqIntentType.adhkar, adhkarKey: 'prayer');
    }
    if (_words('names').every(text.contains)) return const RafiqIntent(RafiqIntentType.namesHelp);
    if (text.contains(_word('qibla'))) return const RafiqIntent(RafiqIntentType.qibla);
    if (_any(text, 'test')) return const RafiqIntent(RafiqIntentType.testMe);
    if (_any(text, 'lighten')) return const RafiqIntent(RafiqIntentType.lighten);
    if (text.contains(_word('week'))) return const RafiqIntent(RafiqIntentType.weekReport);
    if (_any(text, 'whatNow')) return const RafiqIntent(RafiqIntentType.whatNow);
    if (_any(text, 'explain')) return const RafiqIntent(RafiqIntentType.explain);
    if (_any(text, 'log')) {
      final prayers = _words('prayers');
      for (var i = 0; i < prayers.length; i++) {
        if (text.contains(prayers[i])) return RafiqIntent(RafiqIntentType.logPrayer, prayerIndex: i);
      }
    }
    if (_any(text, 'times')) return const RafiqIntent(RafiqIntentType.prayerTimes);
    if (_any(text, 'adhkar')) {
      final key =
          text.contains(_word('evening')) ? 'evening' : (text.contains(_word('sleep')) ? 'sleep' : 'morning');
      return RafiqIntent(RafiqIntentType.adhkar, adhkarKey: key);
    }
    if (_any(text, 'dua')) return const RafiqIntent(RafiqIntentType.dua);
    // "A verse about patience" asks for a subject, even if a surah shares the word.
    if (_lexicon['about'] != null && tokens.contains(_word('about'))) return const RafiqIntent(RafiqIntentType.unknown);
    final page = RegExp('${_word('page')} (\\d+)').firstMatch(text);
    if (page != null) return RafiqIntent(RafiqIntentType.openPage, page: int.parse(page.group(1)!));
    final surah = _findSurah(text);
    if (surah != null) return RafiqIntent(RafiqIntentType.openSurah, surah: surah);
    return const RafiqIntent(RafiqIntentType.unknown);
  }

  /// The surah a sentence names after the word سورة, whatever else it says:
  /// "معلومات عن سورة الفجر" names الفجر.
  int? surahIn(String raw) {
    final text = normalizeArabic(raw);
    final keyword = _word('surah');
    final at = text.indexOf(keyword);
    if (at < 0) return null;
    final name = text.substring(at + keyword.length).trim().replaceFirst(_article, '');
    int? best;
    var length = 0;
    for (final entry in _surahs.entries) {
      if ((name == entry.key || name.startsWith('${entry.key} ')) && entry.key.length > length) {
        best = entry.value;
        length = entry.key.length;
      }
    }
    return best;
  }

  int? _findSurah(String text) {
    final keyword = _word('surah');
    final at = text.indexOf(keyword);
    if (at >= 0) {
      final name = text.substring(at + keyword.length).trim().replaceFirst(_article, '');
      final exact = _surahs[name];
      if (exact != null) return exact;
      for (final entry in _surahs.entries) {
        if (name.startsWith(entry.key)) return entry.value;
      }
    }
    if (_any(text, 'open')) {
      for (final word in text.split(' ')) {
        final hit = _surahs[word.replaceFirst(_article, '')];
        if (hit != null) return hit;
      }
    }
    return null;
  }
}

/// Strips identifiers before a question may leave the device.
String scrubPersonalData(String text) {
  return text
      .replaceAll(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+'), '[email]')
      .replaceAll(
        RegExp(r'(?:\+?\d[\d\s-]{6,}\d)|(?:[\u0660-\u0669][\u0660-\u0669\s-]{6,}[\u0660-\u0669])'),
        '[number]',
      )
      .replaceAll(RegExp(r'https?://\S+'), '[link]');
}
