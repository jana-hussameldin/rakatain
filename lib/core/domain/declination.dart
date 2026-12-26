import 'dart:math';

/// Magnetic declination from the World Magnetic Model 2025 (NOAA NCEI and
/// BGS), valid 2025.0 to 2030.0: the angle from true north to the direction a
/// compass points, east positive. A phone compass reads magnetic north, so the
/// qibla screen adds this to its heading to turn it into a true heading.
double magneticDeclination(double latitude, double longitude, DateTime when, {double heightKm = 0}) {
  const a = 6378.137;
  const f = 1 / 298.257223563;
  const e2 = f * (2 - f);
  const n = 12;
  final phi = latitude * pi / 180;
  final lambda = longitude * pi / 180;
  final rc = a / sqrt(1 - e2 * pow(sin(phi), 2));
  final p = (rc + heightKm) * cos(phi);
  final z = (rc * (1 - e2) + heightKm) * sin(phi);
  final r = sqrt(p * p + z * z);
  final phiC = asin(z / r);
  final theta = pi / 2 - phiC;
  final ct = cos(theta);
  final st = sin(theta);
  // Schmidt semi-normalised associated Legendre functions and their
  // derivatives with respect to colatitude.
  final pnm = List.generate(n + 1, (_) => List<double>.filled(n + 1, 0));
  final dpnm = List.generate(n + 1, (_) => List<double>.filled(n + 1, 0));
  pnm[0][0] = 1;
  for (var i = 1; i <= n; i++) {
    for (var m = 0; m <= i; m++) {
      if (i == m) {
        pnm[i][i] = i == 1 ? st : sqrt((2 * i - 1) / (2 * i)) * st * pnm[i - 1][i - 1];
      } else {
        final before = i - 2 >= m ? pnm[i - 2][m] : 0.0;
        pnm[i][m] = ((2 * i - 1) * ct * pnm[i - 1][m] - sqrt(pow(i - 1, 2) - m * m) * before) / sqrt(i * i - m * m);
      }
    }
  }
  for (var i = 1; i <= n; i++) {
    for (var m = 0; m <= i; m++) {
      final before = i - 1 >= m ? pnm[i - 1][m] : 0.0;
      dpnm[i][m] = (i * ct * pnm[i][m] - sqrt(i * i - m * m) * before) / st;
    }
  }
  final years = _decimalYear(when) - 2025.0;
  final ratio = 6371.2 / r;
  var x = 0.0;
  var y = 0.0;
  var zc = 0.0;
  for (final c in _wmm2025) {
    final i = c[0].toInt();
    final m = c[1].toInt();
    final g = c[2] + years * c[4];
    final h = c[3] + years * c[5];
    final k = pow(ratio, i + 2).toDouble();
    final cm = cos(m * lambda);
    final sm = sin(m * lambda);
    x += k * (g * cm + h * sm) * dpnm[i][m];
    y += k * m * (g * sm - h * cm) * pnm[i][m];
    zc -= (i + 1) * k * (g * cm + h * sm) * pnm[i][m];
  }
  y /= cos(phiC);
  final turn = phiC - phi;
  final north = x * cos(turn) - zc * sin(turn);
  return atan2(y, north) * 180 / pi;
}

double _decimalYear(DateTime when) {
  final start = DateTime.utc(when.year);
  final end = DateTime.utc(when.year + 1);
  return when.year + when.toUtc().difference(start).inSeconds / end.difference(start).inSeconds;
}

/// n, m, g, h (nT) and their yearly change, epoch 2025.0.
const _wmm2025 = <List<double>>[
  [1, 0, -29351.8, 0.0, 12.0, 0.0],
  [1, 1, -1410.8, 4545.4, 9.7, -21.5],
  [2, 0, -2556.6, 0.0, -11.6, 0.0],
  [2, 1, 2951.1, -3133.6, -5.2, -27.7],
  [2, 2, 1649.3, -815.1, -8.0, -12.1],
  [3, 0, 1361.0, 0.0, -1.3, 0.0],
  [3, 1, -2404.1, -56.6, -4.2, 4.0],
  [3, 2, 1243.8, 237.5, 0.4, -0.3],
  [3, 3, 453.6, -549.5, -15.6, -4.1],
  [4, 0, 895.0, 0.0, -1.6, 0.0],
  [4, 1, 799.5, 278.6, -2.4, -1.1],
  [4, 2, 55.7, -133.9, -6.0, 4.1],
  [4, 3, -281.1, 212.0, 5.6, 1.6],
  [4, 4, 12.1, -375.6, -7.0, -4.4],
  [5, 0, -233.2, 0.0, 0.6, 0.0],
  [5, 1, 368.9, 45.4, 1.4, -0.5],
  [5, 2, 187.2, 220.2, 0.0, 2.2],
  [5, 3, -138.7, -122.9, 0.6, 0.4],
  [5, 4, -142.0, 43.0, 2.2, 1.7],
  [5, 5, 20.9, 106.1, 0.9, 1.9],
  [6, 0, 64.4, 0.0, -0.2, 0.0],
  [6, 1, 63.8, -18.4, -0.4, 0.3],
  [6, 2, 76.9, 16.8, 0.9, -1.6],
  [6, 3, -115.7, 48.8, 1.2, -0.4],
  [6, 4, -40.9, -59.8, -0.9, 0.9],
  [6, 5, 14.9, 10.9, 0.3, 0.7],
  [6, 6, -60.7, 72.7, 0.9, 0.9],
  [7, 0, 79.5, 0.0, -0.0, 0.0],
  [7, 1, -77.0, -48.9, -0.1, 0.6],
  [7, 2, -8.8, -14.4, -0.1, 0.5],
  [7, 3, 59.3, -1.0, 0.5, -0.8],
  [7, 4, 15.8, 23.4, -0.1, 0.0],
  [7, 5, 2.5, -7.4, -0.8, -1.0],
  [7, 6, -11.1, -25.1, -0.8, 0.6],
  [7, 7, 14.2, -2.3, 0.8, -0.2],
  [8, 0, 23.2, 0.0, -0.1, 0.0],
  [8, 1, 10.8, 7.1, 0.2, -0.2],
  [8, 2, -17.5, -12.6, 0.0, 0.5],
  [8, 3, 2.0, 11.4, 0.5, -0.4],
  [8, 4, -21.7, -9.7, -0.1, 0.4],
  [8, 5, 16.9, 12.7, 0.3, -0.5],
  [8, 6, 15.0, 0.7, 0.2, -0.6],
  [8, 7, -16.8, -5.2, -0.0, 0.3],
  [8, 8, 0.9, 3.9, 0.2, 0.2],
  [9, 0, 4.6, 0.0, -0.0, 0.0],
  [9, 1, 7.8, -24.8, -0.1, -0.3],
  [9, 2, 3.0, 12.2, 0.1, 0.3],
  [9, 3, -0.2, 8.3, 0.3, -0.3],
  [9, 4, -2.5, -3.3, -0.3, 0.3],
  [9, 5, -13.1, -5.2, 0.0, 0.2],
  [9, 6, 2.4, 7.2, 0.3, -0.1],
  [9, 7, 8.6, -0.6, -0.1, -0.2],
  [9, 8, -8.7, 0.8, 0.1, 0.4],
  [9, 9, -12.9, 10.0, -0.1, 0.1],
  [10, 0, -1.3, 0.0, 0.1, 0.0],
  [10, 1, -6.4, 3.3, 0.0, 0.0],
  [10, 2, 0.2, 0.0, 0.1, -0.0],
  [10, 3, 2.0, 2.4, 0.1, -0.2],
  [10, 4, -1.0, 5.3, -0.0, 0.1],
  [10, 5, -0.6, -9.1, -0.3, -0.1],
  [10, 6, -0.9, 0.4, 0.0, 0.1],
  [10, 7, 1.5, -4.2, -0.1, 0.0],
  [10, 8, 0.9, -3.8, -0.1, -0.1],
  [10, 9, -2.7, 0.9, -0.0, 0.2],
  [10, 10, -3.9, -9.1, -0.0, -0.0],
  [11, 0, 2.9, 0.0, 0.0, 0.0],
  [11, 1, -1.5, 0.0, -0.0, -0.0],
  [11, 2, -2.5, 2.9, 0.0, 0.1],
  [11, 3, 2.4, -0.6, 0.0, -0.0],
  [11, 4, -0.6, 0.2, 0.0, 0.1],
  [11, 5, -0.1, 0.5, -0.1, -0.0],
  [11, 6, -0.6, -0.3, 0.0, -0.0],
  [11, 7, -0.1, -1.2, -0.0, 0.1],
  [11, 8, 1.1, -1.7, -0.1, -0.0],
  [11, 9, -1.0, -2.9, -0.1, 0.0],
  [11, 10, -0.2, -1.8, -0.1, 0.0],
  [11, 11, 2.6, -2.3, -0.1, 0.0],
  [12, 0, -2.0, 0.0, 0.0, 0.0],
  [12, 1, -0.2, -1.3, 0.0, -0.0],
  [12, 2, 0.3, 0.7, -0.0, 0.0],
  [12, 3, 1.2, 1.0, -0.0, -0.1],
  [12, 4, -1.3, -1.4, -0.0, 0.1],
  [12, 5, 0.6, -0.0, -0.0, -0.0],
  [12, 6, 0.6, 0.6, 0.1, -0.0],
  [12, 7, 0.5, -0.1, -0.0, -0.0],
  [12, 8, -0.1, 0.8, 0.0, 0.0],
  [12, 9, -0.4, 0.1, 0.0, -0.0],
  [12, 10, -0.2, -1.0, -0.1, -0.0],
  [12, 11, -1.3, 0.1, -0.0, 0.0],
  [12, 12, -0.7, 0.2, -0.1, -0.1],
];
