import 'package:adhan/adhan.dart' as adhan;

enum Prayer { fajr, dhuhr, asr, maghrib, isha }

enum CalcMethod { egyptian, ummAlQura, muslimWorldLeague, karachi, northAmerica, dubai, kuwait, qatar }

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class PrayerDay {
  const PrayerDay({
    required this.date,
    required this.fajr,
    required this.sunrise,
    required this.dhuhr,
    required this.asr,
    required this.maghrib,
    required this.isha,
  });

  final DateTime date;
  final DateTime fajr;
  final DateTime sunrise;
  final DateTime dhuhr;
  final DateTime asr;
  final DateTime maghrib;
  final DateTime isha;

  DateTime timeOf(Prayer prayer) => switch (prayer) {
    Prayer.fajr => fajr,
    Prayer.dhuhr => dhuhr,
    Prayer.asr => asr,
    Prayer.maghrib => maghrib,
    Prayer.isha => isha,
  };

  /// The end of the window each prayer can be logged as on time.
  DateTime endOf(Prayer prayer, DateTime nextFajr) => switch (prayer) {
    Prayer.fajr => sunrise,
    Prayer.dhuhr => asr,
    Prayer.asr => maghrib,
    Prayer.maghrib => isha,
    Prayer.isha => nextFajr,
  };
}

class NextPrayer {
  const NextPrayer(this.prayer, this.at);
  final Prayer prayer;
  final DateTime at;
}

class PrayerSchedule {
  const PrayerSchedule(this.location, {this.method = CalcMethod.egyptian, this.minuteOffsets = const {}});

  final GeoPoint location;
  final CalcMethod method;
  final Map<Prayer, int> minuteOffsets;

  PrayerDay day(DateTime date) {
    final times = adhan.PrayerTimes(
      adhan.Coordinates(location.latitude, location.longitude),
      adhan.DateComponents(date.year, date.month, date.day),
      _params(),
    );
    DateTime at(DateTime t, Prayer? p) => t.toLocal().add(Duration(minutes: p == null ? 0 : (minuteOffsets[p] ?? 0)));
    return PrayerDay(
      date: DateTime(date.year, date.month, date.day),
      fajr: at(times.fajr, Prayer.fajr),
      sunrise: at(times.sunrise, null),
      dhuhr: at(times.dhuhr, Prayer.dhuhr),
      asr: at(times.asr, Prayer.asr),
      maghrib: at(times.maghrib, Prayer.maghrib),
      isha: at(times.isha, Prayer.isha),
    );
  }

  NextPrayer next(DateTime now) {
    final today = day(now);
    for (final prayer in Prayer.values) {
      final time = today.timeOf(prayer);
      if (time.isAfter(now)) return NextPrayer(prayer, time);
    }
    return NextPrayer(Prayer.fajr, day(now.add(const Duration(days: 1))).fajr);
  }

  /// Start of the last third of the night that begins after [date]'s maghrib.
  DateTime lastThirdStart(DateTime date) {
    final maghrib = day(date).maghrib;
    final fajr = day(date.add(const Duration(days: 1))).fajr;
    return fajr.subtract(fajr.difference(maghrib) ~/ 3);
  }

  double qiblaBearing() => adhan.Qibla(adhan.Coordinates(location.latitude, location.longitude)).direction;

  adhan.CalculationParameters _params() {
    final m = switch (method) {
      CalcMethod.egyptian => adhan.CalculationMethod.egyptian,
      CalcMethod.ummAlQura => adhan.CalculationMethod.umm_al_qura,
      CalcMethod.muslimWorldLeague => adhan.CalculationMethod.muslim_world_league,
      CalcMethod.karachi => adhan.CalculationMethod.karachi,
      CalcMethod.northAmerica => adhan.CalculationMethod.north_america,
      CalcMethod.dubai => adhan.CalculationMethod.dubai,
      CalcMethod.kuwait => adhan.CalculationMethod.kuwait,
      CalcMethod.qatar => adhan.CalculationMethod.qatar,
    };
    return m.getParameters();
  }
}
