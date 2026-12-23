import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/nearby_mosques.dart';

void main() {
  const home = GeoPoint(30.0444, 31.2357);

  test('mosques are read from nodes and ways, deduplicated and sorted by distance', () {
    final list = parseMosques({
      'elements': [
        {
          'type': 'way',
          'center': {'lat': 30.0544, 'lon': 31.2357},
          'tags': {'name': 'Far'},
        },
        {
          'type': 'node',
          'lat': 30.0454,
          'lon': 31.2357,
          'tags': {'name:ar': 'مسجد النور', 'name': 'Nour'},
        },
        {
          'type': 'node',
          'lat': 30.0454,
          'lon': 31.2357,
          'tags': {'name': 'Duplicate'},
        },
        {
          'type': 'node',
          'lat': 30.0460,
          'lon': 31.2357,
          'tags': {'female': 'yes'},
        },
        {
          'type': 'way',
          'tags': {'name': 'No position'},
        },
      ],
    }, home);
    expect(list.map((m) => m.name).toList(), ['مسجد النور', null, 'Far']);
    expect(list[0].meters, closeTo(111, 3));
    expect(list[1].women, isTrue);
    expect(list[2].meters, closeTo(1112, 10));
  });

  test('an empty answer is an empty list', () {
    expect(parseMosques({}, home), isEmpty);
  });
}
