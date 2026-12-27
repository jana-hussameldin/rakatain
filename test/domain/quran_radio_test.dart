import 'package:rakatain/core/platform/quran_radio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const raw = '''
{"radios":[
  {"id":1,"name":"إذاعة مشاري العفاسي","url":"https://backup.qurango.net/radio/mishary_alafasi"},
  {"id":2,"name":"تفسير الشيخ مشاري العفاسي","url":"https://backup.qurango.net/radio/tafseer"},
  {"id":3,"name":"إذاعة مشاري العفاسي","url":"http://backup.qurango.net/radio/plain"},
  {"id":4,"name":"إذاعة محمود خليل الحصري","url":"https://example.com/radio/husary"},
  {"id":5,"name":"إذاعة محمود خليل الحصري","url":"https://backup.qurango.net/radio/mahmoud_khalil_alhussary"},
  {"id":6,"name":"إذاعة الرقية الشرعية","url":"https://backup.qurango.net/radio/roqiah"}
]}''';

  test('keeps only reciter stations on the library hosts over https', () {
    final stations = QuranRadios.parseStations(raw, ['مشاريالعفاسي', 'محمودخليلالحصري']);
    expect(stations.map((s) => s.id).toList(), ['1', '5']);
    expect(stations.every((s) => s.tag.startsWith('radio:')), isTrue);
  });
}
