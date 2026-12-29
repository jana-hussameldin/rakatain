import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:rakatain/core/domain/prayer_schedule.dart';

/// A mosque or prayer room near the reader, from OpenStreetMap.
class NearbyMosque {
  const NearbyMosque({required this.name, required this.point, required this.meters, this.women = false});

  final String? name;
  final GeoPoint point;
  final double meters;

  /// Tagged as having a place for women, or as a women's prayer room.
  final bool women;
}

/// Great-circle distance in metres.
double metersBetween(GeoPoint a, GeoPoint b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLng = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// Reads an Overpass answer into mosques sorted by distance from [from].
List<NearbyMosque> parseMosques(Map<String, dynamic> json, GeoPoint from) {
  final out = <NearbyMosque>[];
  final seen = <String>{};
  for (final e in (json['elements'] as List? ?? const []).cast<Map<String, dynamic>>()) {
    final center = e['center'] as Map<String, dynamic>?;
    final lat = (e['lat'] ?? center?['lat']) as num?;
    final lng = (e['lon'] ?? center?['lon']) as num?;
    if (lat == null || lng == null) continue;
    final key = '${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}';
    if (!seen.add(key)) continue;
    final tags = (e['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
    final name = (tags['name:ar'] ?? tags['name']) as String?;
    final point = GeoPoint(lat.toDouble(), lng.toDouble());
    out.add(
      NearbyMosque(
        name: name?.trim().isEmpty ?? true ? null : name!.trim(),
        point: point,
        meters: metersBetween(from, point),
        women: tags['female'] == 'yes' || tags['women'] == 'yes' || tags['gender'] == 'female',
      ),
    );
  }
  out.sort((a, b) => a.meters.compareTo(b.meters));
  return out;
}

/// Public Overpass servers. Any one of them is often busy or down, so all
/// are asked at once and the first good answer is used.
const _overpass = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.private.coffee/api/interpreter',
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
];

/// The mosques within [radius] metres, nearest first. Null when the lookup
/// could not be made, so the screen can tell "none here" from "no network".
Future<List<NearbyMosque>?> nearbyMosques(GeoPoint at, {int radius = 4000, http.Client? client}) async {
  final around = 'around:$radius,${at.latitude},${at.longitude}';
  final query =
      '[out:json][timeout:15];'
      'nwr["amenity"="place_of_worship"]["religion"="muslim"]($around);'
      'out center 80;';
  final c = client ?? http.Client();
  final answer = Completer<List<NearbyMosque>?>();
  var pending = _overpass.length;
  void failed() {
    if (--pending == 0 && !answer.isCompleted) answer.complete(null);
  }

  for (final host in _overpass) {
    // A plain GET keeps the browser from sending a pre-flight request first.
    c.get(Uri.parse(host).replace(queryParameters: {'data': query})).timeout(const Duration(seconds: 18)).then((res) {
      if (answer.isCompleted) return;
      if (res.statusCode != 200) return failed();
      try {
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        if (json is! Map<String, dynamic> || json['elements'] is! List) return failed();
        answer.complete(parseMosques(json, at));
      } on Object {
        failed();
      }
    }, onError: (Object _) => failed());
  }
  try {
    return await answer.future;
  } finally {
    if (client == null) c.close();
  }
}
