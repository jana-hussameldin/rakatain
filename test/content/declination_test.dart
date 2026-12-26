import 'package:flutter_test/flutter_test.dart';
import 'package:rakatain/core/domain/declination.dart';

void main() {
  test('declination matches the official WMM2025 test values', () {
    final start = DateTime.utc(2025);
    final mid2027 = DateTime.utc(2027, 7, 2, 12);
    expect(magneticDeclination(80, 0, start), closeTo(1.28, 0.01));
    expect(magneticDeclination(0, 120, start), closeTo(-0.16, 0.01));
    expect(magneticDeclination(-80, -120, start), closeTo(68.78, 0.01));
    expect(magneticDeclination(80, 0, mid2027), closeTo(2.59, 0.01));
  });

  test('declination is about 4.8 degrees east in Cairo at the end of 2026', () {
    expect(magneticDeclination(30.04, 31.24, DateTime.utc(2026, 12, 24)), closeTo(4.78, 0.02));
  });
}
