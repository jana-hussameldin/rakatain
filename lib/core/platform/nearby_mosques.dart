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

/// The mosques within [radius] metres, nearest first. Null when the lookup
/// could not be made, so the screen can tell "none here" from "no network".
Future<List<NearbyMosque>?> nearbyMosques(GeoPoint at, {int radius = 4000, http.Client? client}) async {
  final query =
      '[out:json][timeout:20];'
      '(node["amenity"="place_of_worship"]["religion"="muslim"](around:$radius,${at.latitude},${at.longitude});'
      'way["amenity"="place_of_worship"]["religion"="muslim"](around:$radius,${at.latitude},${at.longitude}););'
      'out center 80;';
  const hosts = ['https://overpass-api.de/api/interpreter', 'https://overpass.kumi.systems/api/interpreter'];
  final c = client ?? http.Client();
  try {
    for (final host in hosts) {
      try {
        final res = await c.post(Uri.parse(host), body: {'data': query}).timeout(const Duration(seconds: 20));
        if (res.statusCode != 200) continue;
        return parseMosques(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>, at);
      } on Object {
        continue;
      }
    }
    return null;
  } finally {
    if (client == null) c.close();
  }
}
