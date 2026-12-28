import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/platform/recitation_library.dart';
import 'package:rakatain/core/content/whole_recordings.dart';

Moshaf _m(int id, String name, String server, {Set<int>? surahs}) =>
    Moshaf(id: id, name: name, server: Uri.parse(server), surahs: surahs ?? {for (var i = 1; i <= 114; i++) i});

void main() {
  final listing = [
    LibraryReciter(
      id: 1,
      name: 'أحمد الحذيفي',
      moshafs: [_m(1, 'حفص عن عاصم - مرتل', 'https://server8.mp3quran.net/ahmad_huth/')],
    ),
    LibraryReciter(
      id: 2,
      name: 'علي بن عبدالرحمن الحذيفي',
      moshafs: [
        _m(2, 'قالون عن نافع - مرتل', 'https://server9.mp3quran.net/huthifi_qalon/'),
        _m(3, 'حفص عن عاصم - مرتل', 'https://server9.mp3quran.net/hthfi/'),
      ],
    ),
    LibraryReciter(
      id: 3,
      name: 'محمود خليل الحصري',
      moshafs: [
        _m(4, 'حفص عن عاصم - مجود', 'https://server13.mp3quran.net/husr_mjwd/'),
        _m(5, 'حفص عن عاصم - مرتل', 'https://server13.mp3quran.net/husr_new/', surahs: {1, 2}),
      ],
    ),
  ];

  test('a whole surah plays only from the same reciter', () {
    expect(pickWholeRecording(listing, 'hudhaify', 56)?.id, 3);
    // Not his son, and not another riwaya.
    expect(pickWholeRecording(listing, 'hudhaify', 56)?.name, contains('حفص'));
  });

  test('without his usual folder, only a murattal Hafs mushaf is taken', () {
    expect(pickWholeRecording(listing, 'husary', 2)?.id, 5);
    expect(pickWholeRecording(listing, 'husary', 56), isNull);
  });

  test('a reciter missing from the catalogue plays verse by verse', () {
    expect(pickWholeRecording(listing, 'sudais', 1), isNull);
    expect(pickWholeRecording(listing, 'unknown', 1), isNull);
  });
}
