import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rakatain/core/platform/recitation_library.dart';

void main() {
  test('verse timings are matched to the recording by its folder', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/reads')) {
        return http.Response(
          jsonEncode([
            {'id': 5, 'folder_url': 'https://server8.mp3quran.net/afs/'},
          ]),
          200,
        );
      }
      expect(request.url.queryParameters, {'surah': '1', 'read': '5'});
      return http.Response(
        jsonEncode([
          {'ayah': 0, 'start_time': 0, 'end_time': 900},
          {'ayah': 2, 'start_time': 6100, 'end_time': 11000},
          {'ayah': 1, 'start_time': 900, 'end_time': 6100},
        ]),
        200,
      );
    });
    final library = RecitationLibrary(root: '/tmp/none', client: client);

    final found = await library.timings(Uri.parse('https://server11.mp3quran.net/afs/'), 1);
    expect(found!.map((t) => t.ayah), [1, 2]);
    expect(found.first.start, const Duration(milliseconds: 900));

    expect(await library.timings(Uri.parse('https://server8.mp3quran.net/other/'), 1), isNull);
  });
}
