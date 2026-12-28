import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/recitation_library.dart';

/// The same reciters' whole-surah recordings in the MP3Quran library: the
/// part of the reciter's full name the catalogue must carry (full enough
/// that a son or namesake never matches), and the folder his
/// murattal Hafs recording is usually kept in. A whole surah plays from one
/// file, as smoothly as in the recitations library, instead of verse by verse.
const _wholeRecordings = {
  'minshawi': ('محمدصديقالمنشاوي', 'minsh'),
  'husary': ('خليلالحصري', 'husr'),
  'abdulbasit': ('عبدالباسطعبدالصمد', 'basit'),
  'alafasy': ('مشاريالعفاسي', 'afs'),
  'sudais': ('عبدالرحمنالسديس', 'sds'),
  'shuraim': ('سعودالشريم', 'shur'),
  'hudhaify': ('عبدالرحمنالحذيفي', 'hthfi'),
  'ajamy': ('العجمي', 'ajm'),
  'ayyub': ('محمدايوب', 'ayyub'),
  'jibreel': ('محمدجبريل', 'jbrl'),
};

bool hasWholeRecording(String reciterId) => _wholeRecordings.containsKey(reciterId);

/// The whole-surah recording of [surah] by the app reciter [reciterId] in the
/// library catalogue, or null when none is certainly his.
Moshaf? pickWholeRecording(List<LibraryReciter> listing, String reciterId, int surah) {
  final known = _wholeRecordings[reciterId];
  if (known == null) return null;
  final (word, folder) = known;
  String squash(String s) => normalizeArabic(s).replaceAll(' ', '');
  final his = [
    for (final r in listing)
      if (squash(r.name).contains(squash(word)))
        for (final m in r.moshafs)
          if (m.surahs.contains(surah)) m,
  ];
  for (final m in his) {
    final segments = m.server.pathSegments.where((s) => s.isNotEmpty);
    if (segments.isNotEmpty && segments.last == folder) return m;
  }
  for (final m in his) {
    final name = squash(m.name);
    if (name.contains('حفص') && name.contains('مرتل')) return m;
  }
  return null;
}
