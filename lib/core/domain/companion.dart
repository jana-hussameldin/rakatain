import 'dart:math';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

/// One gentle reminder in the day's companion plan.
class CompanionNotice {
  const CompanionNotice({
    required this.at,
    required this.slot,
    required this.title,
    required this.body,
    required this.route,
  });

  final DateTime at;
  final String slot;
  final String title;
  final String body;
  final String route;
}

/// A sound hadith as it is shown in a reminder.
class CompanionHadith {
  const CompanionHadith(this.text, this.source);
  final String text;
  final String source;
}

/// Lays out the reminders of one day around its prayer times, roughly three
/// hours apart, with extra moments on Fridays and in the last third of the
/// night. Every wording is picked by the day, and each slot walks lists of
/// different lengths, so the same sentence comes back only after weeks and the
/// same pairing of title, wording and content after months.
class CompanionPlanner {
  CompanionPlanner({
    required Map<String, dynamic> content,
    required this.hadith,
    required this.hadithOfDay,
    required this.surahName,
    required this.surahWords,
    this.ayahText,
    this.surahFacts,
  }) : _slots = content['slots'] as Map<String, dynamic>,
       _dhikr = (content['dhikr'] as List).cast<Map<String, dynamic>>(),
       _surahs = (content['surahs'] as List).cast<int>(),
       _hijri = content['hijri'] as Map<String, dynamic>,
       _occasions = ((content['occasions'] as List?) ?? const []).cast<Map<String, dynamic>>(),
       _wird = content['wird'] as Map<String, dynamic>,
       _mix = (content['mix'] as Map<String, dynamic>?) ?? const {};

  final Map<String, dynamic> _slots;
  final Map<String, dynamic> _hijri;
  final List<Map<String, dynamic>> _occasions;
  final Map<String, dynamic> _wird;
  final Map<String, dynamic> _mix;

  /// The sound dhikrs the day walks through, with their virtue and source.
  List<Map<String, dynamic>> get dhikrs => _dhikr;

  /// A title for a reminder the reader chose the content of, picked by [n].
  String mixTitle(String kind, int n, {String surah = ''}) {
    final titles = ((_mix[kind] as List?) ?? const ['']).cast<String>();
    return titles[n % titles.length].replaceAll('{surah}', surah);
  }

  final List<Map<String, dynamic>> _dhikr;
  final List<int> _surahs;

  /// Looks up a hadith by id; null when it is missing or not sound.
  final CompanionHadith? Function(String id) hadith;

  /// The sound hadith for the evening slot on a given day number.
  final CompanionHadith Function(int day) hadithOfDay;

  final String Function(int surah) surahName;
  final int Function(int surah) surahWords;

  /// The exact text of a verse, for the comeback nudges that quote one.
  final String Function(int surah, int ayah)? ayahText;

  /// What a surah is about, how many letters it holds and the sound hadith on
  /// its virtue, if any: the reasons given for opening it.
  final SurahFacts? Function(int surah)? surahFacts;

  static const baqara = 2;
  static const kahf = 18;
  static const mulk = 67;

  /// Reading pace used for the minutes shown with a surah suggestion.
  static const wordsPerMinute = 70;

  static int dayNumber(DateTime date) => DateTime(date.year, date.month, date.day).difference(DateTime(2026)).inDays;

  static int minutesFor(int words) => (words / wordsPerMinute).ceil().clamp(2, 60);

  /// The reminders for [times.date]. [duas] are the reader's own open duas;
  /// one of them is quoted at moments when a dua is most hoped to be answered.
  List<CompanionNotice> day(
    PrayerDay times, {
    required DateTime nightThird,
    List<String> duas = const [],
    bool night = true,
  }) {
    final date = times.date;
    final n = dayNumber(date);
    final friday = date.weekday == DateTime.friday;
    final dua = duas.isEmpty ? null : duas[n % duas.length];
    final out = <CompanionNotice>[];

    void add(String slot, DateTime at, String body, String route, {int salt = 0, String? suffix}) {
      final titles = (_slots[slot]['titles'] as List).cast<String>();
      final title = _pick(titles, n + salt);
      out.add(
        CompanionNotice(
          at: _fixed.contains(slot) ? at : at.add(Duration(minutes: _drift(n, slot))),
          slot: slot,
          title: suffix == null ? title : '$title · $suffix',
          body: body,
          route: route,
        ),
      );
    }

    String body(String slot, {int salt = 0}) => _pick((_slots[slot]['bodies'] as List).cast<String>(), n + salt);

    final hijri = HijriDate.fromGregorian(date);
    final today = '${toArabicDigits(hijri.day)} ${_hijriMonth(hijri.month)}';
    final season = _sacredLine(hijri);
    add(
      'morning',
      times.sunrise.add(const Duration(minutes: 25)),
      season == null ? body('morning') : '${body('morning')}\n$season',
      '/adhkar/morning',
      suffix: today,
    );

    final mid = times.sunrise.add(const Duration(hours: 3, minutes: 15));
    if (friday) {
      final salawat = hadith(_slots['salawat']['hadith'] as String);
      add('salawat', mid, _withSource(body('salawat'), salawat), '/tasbih');
    } else {
      final dhikr = _dhikr[n % _dhikr.length];
      final line = body('dhikr', salt: n ~/ _dhikr.length).replaceAll('{dhikr}', dhikr['text'] as String);
      final virtue = (_slots['dhikr']['virtue'] as String)
          .replaceAll('{virtue}', dhikr['virtue'] as String)
          .replaceAll('{src}', dhikr['src'] as String);
      add('dhikr', mid, '$line\n$virtue', '/tasbih');
    }

    final noon = times.dhuhr.add(const Duration(minutes: 45));
    if (friday) {
      final virtue = hadith('kahfFriday');
      final line = (_slots['surah']['kahf'] as String)
          .replaceAll('{virtue}', virtue?.text ?? '')
          .replaceAll('{src}', virtue?.source ?? '');
      add('surah', noon, line, '/mushaf?surah=$kahf&visit=1');
    } else {
      final surah = _surahs[n % _surahs.length];
      final line = body(
        'surah',
        salt: n ~/ _surahs.length,
      ).replaceAll('{surah}', surahName(surah)).replaceAll('{minutes}', toArabicDigits(minutesFor(surahWords(surah))));
      add('surah', noon, _withFacts(line, surah), '/mushaf?surah=$surah&visit=1');
    }

    if (!friday) {
      // A daily word on sending blessings on the Prophet ﷺ, between noon and asr.
      final blessing = hadith(_slots['salawatDaily']['hadith'] as String);
      final line = body('salawatDaily');
      add(
        'salawatDaily',
        times.asr.subtract(const Duration(minutes: 55)),
        line.contains('{src}') ? line.replaceAll('{src}', blessing?.source ?? '') : line,
        '/adhkar/salawat',
      );
    }

    add('evening', times.asr.add(const Duration(minutes: 25)), body('evening'), '/adhkar/evening');

    if (friday) {
      final hourStart = _later(
        times.maghrib.subtract(const Duration(hours: 1)),
        times.asr.add(const Duration(minutes: 40)),
      );
      final hour = hadith(_slots['jumuaHour']['hadith'] as String);
      add('jumuaHour', hourStart, _withDua(_withSource(body('jumuaHour'), hour), 'jumuaHour', dua), '/my-duas');
      add(
        'jumuaLast',
        times.maghrib.subtract(const Duration(minutes: 12)),
        _withDua(body('jumuaLast'), 'jumuaLast', dua),
        '/my-duas',
      );
    }

    final evening = hadithOfDay(n);
    add('hadith', times.maghrib.add(const Duration(minutes: 40)), _withSource(evening.text, evening), '/home');

    final sleepAt = _earlier(
      times.isha.add(const Duration(minutes: 100)),
      DateTime(date.year, date.month, date.day, 23),
    );
    final mulkAt = _later(times.isha.add(const Duration(minutes: 30)), sleepAt.subtract(const Duration(minutes: 40)));
    final mulkVirtue = hadith(_pick((_slots['mulk']['hadith'] as List).cast<String>(), n));
    add('mulk', mulkAt, _withSource(_quoted(body('mulk'), mulkVirtue), mulkVirtue), '/mushaf?surah=$mulk&visit=1');
    final fast = _fastingLine(date.add(const Duration(days: 1)));
    add('sleep', sleepAt, fast == null ? body('sleep') : '${body('sleep')}\n$fast', '/adhkar/sleep');

    // The night before Friday: standing in prayer and al-Baqarah, with its last
    // two verses offered to anyone for whom the whole surah is too much.
    if (night && date.weekday == DateTime.thursday) {
      final ease = hadith(_slots['qiyam']['hadith'] as String);
      add(
        'qiyam',
        nightThird,
        _withDua(_withSource(_quoted(body('qiyam'), ease), ease), 'qiyam', dua),
        '/mushaf?surah=$baqara&visit=1',
      );
    } else if (night) {
      // Lines that speak of the Lord's descent carry the hadith they rest on.
      final line = body('night');
      final cited = line.contains('ربنا') || line.contains('أرجى') ? _withSource(line, hadith('nuzul')) : line;
      add('night', nightThird, _withDua(cited, 'night', dua), '/my-duas');
    }

    out.addAll(_occasionNotices(times));
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// The seasons of the Hijri year: the new crescent, the white days,
  /// Ramadan and its last ten, the two Eids, Arafah, Ashura and the rest, each
  /// with its sound source. A notice for a day comes the evening before it, as
  /// the Hijri day begins at sunset; the rest come in the morning.
  List<CompanionNotice> _occasionNotices(PrayerDay times) {
    final date = times.date;
    final today = HijriDate.fromGregorian(date);
    final tomorrow = HijriDate.fromGregorian(date.add(const Duration(days: 1)));
    return [
      for (final o in _occasions)
        if (_occasionOn(o, o['eve'] == true ? tomorrow : today))
          CompanionNotice(
            at: o['eve'] == true
                ? times.maghrib.add(const Duration(minutes: 20))
                : times.sunrise.add(const Duration(minutes: 70)),
            slot: 'occasion',
            title: _fillOccasion(o['title'] as String, o['eve'] == true ? tomorrow : today),
            body: _fillOccasion(o['body'] as String, o['eve'] == true ? tomorrow : today),
            route: o['route'] as String,
          ),
    ];
  }

  bool _occasionOn(Map<String, dynamic> o, HijriDate h) {
    final month = o['hm'] as int?;
    if (month != null && month != h.month) return false;
    if (((o['skip'] as List?) ?? const []).contains(h.month)) return false;
    return (o['hd'] as List).contains(h.day);
  }

  String _fillOccasion(String text, HijriDate h) =>
      text.replaceAll('{month}', _hijriMonth(h.month)).replaceAll('{day}', toArabicDigits(h.day));

  /// A title for a notice the admin added without one of its own.
  String curatedTitle(int day) {
    final titles = ((_slots['curated'] as Map<String, dynamic>?)?['titles'] as List?)?.cast<String>() ?? const [];
    return titles.isEmpty ? '' : _pick(titles, day);
  }

  /// The body of the adhan notice: a reminder that dua between the adhan and
  /// the iqama is answered, carrying the reader's own dua when there is one.
  String adhanBody(DateTime date, int prayer, List<String> duas) {
    final n = dayNumber(date) * 5 + prayer;
    final adhan = _slots['adhan'] as Map<String, dynamic>;
    final line = duas.isEmpty
        ? _pick((adhan['plain'] as List).cast<String>(), n)
        : _pick((adhan['withDua'] as List).cast<String>(), n).replaceAll('{dua}', duas[n % duas.length]);
    // "Not turned back" is the hadith's promise, so it is cited where it is made.
    final bare = line.replaceAll(RegExp('[\u064B-\u0652]'), '');
    return bare.contains('لا يرد') ? '$line\n${adhan['src']}' : line;
  }

  /// Title and body of the notice after a prayer: the dhikr the Prophet ﷺ
  /// said once he had finished, each with its source.
  (String, String) afterPrayer(DateTime date, int prayer, String prayerName) {
    final slot = _slots['afterPrayer'] as Map<String, dynamic>;
    final n = dayNumber(date) * 5 + prayer;
    return (
      _pick((slot['titles'] as List).cast<String>(), n).replaceAll('{prayer}', prayerName),
      _pick((slot['bodies'] as List).cast<String>(), n),
    );
  }

  /// Five minutes before the adhan: get up and make wudu.
  (String, String) wudu(DateTime date, int prayer, String prayerName) {
    final slot = _slots['wudu'] as Map<String, dynamic>;
    final n = dayNumber(date) * 5 + prayer;
    return (
      _pick((slot['titles'] as List).cast<String>(), n).replaceAll('{prayer}', prayerName),
      _pick((slot['bodies'] as List).cast<String>(), n),
    );
  }

  /// Half an hour before a prayer's time runs out, while it is still unlogged.
  /// [nextName] is null for Fajr, whose time ends at sunrise.
  (String, String) pending(DateTime date, String prayerName, String? nextName) {
    final slot = _slots['pending'] as Map<String, dynamic>;
    final end = nextName == null
        ? slot['sunrise'] as String
        : (slot['adhan'] as String).replaceAll('{prayer}', nextName);
    final n = dayNumber(date);
    return (
      _pick((slot['titles'] as List).cast<String>(), n).replaceAll('{prev}', prayerName),
      _pick((slot['bodies'] as List).cast<String>(), n).replaceAll('{prev}', prayerName).replaceAll('{end}', end),
    );
  }

  /// A line of the daily-portion reminders with its placeholders filled.
  String wird(String key, Map<String, String> values) {
    var line = (_wird[key] as String);
    values.forEach((k, v) => line = line.replaceAll('{$k}', v));
    return line;
  }

  String _withFacts(String line, int surah) {
    final facts = surahFacts?.call(surah);
    if (facts == null) return line;
    final slot = _slots['surah'] as Map<String, dynamic>;
    final virtue = facts.virtue == null ? null : hadith(facts.virtue!);
    // Letters are rounded down to the hundred, so the promise never overstates.
    final letters = facts.letters ~/ 100 * 100;
    return [
      line,
      if (facts.theme != null) (slot['theme'] as String).replaceAll('{theme}', facts.theme!),
      if (virtue != null) '«${virtue.text}» (${virtue.source})',
      if (letters > 0) (slot['letters'] as String).replaceAll('{letters}', toArabicDigits(letters)),
    ].join('\n');
  }

  String _hijriMonth(int month) => ((_hijri['months'] as List)[month - 1]) as String;

  /// A few mornings of each sacred month recall the verse naming them.
  String? _sacredLine(HijriDate hijri) {
    final sacred = _hijri['sacred'] as Map<String, dynamic>;
    final verse = ayahText;
    if (verse == null ||
        !(sacred['months'] as List).contains(hijri.month) ||
        !(sacred['days'] as List).contains(hijri.day)) {
      return null;
    }
    final words = verse(sacred['s'] as int, sacred['a'] as int).split(' ');
    return (sacred['line'] as String)
        .replaceAll('{month}', _hijriMonth(hijri.month))
        .replaceAll('{verse}', words.sublist(sacred['from'] as int, sacred['to'] as int).join(' '));
  }

  /// The night before a Monday or Thursday recalls the Sunnah of fasting it.
  /// The white days have a notice of their own among the occasions. Nothing is
  /// suggested for Ramadan, whose fast is already due, nor for the days on
  /// which fasting is forbidden: the two Eids and the days of Tashreeq.
  String? _fastingLine(DateTime tomorrow) {
    final hijri = HijriDate.fromGregorian(tomorrow);
    final eid = (hijri.month == 10 && hijri.day == 1) || (hijri.month == 12 && hijri.day >= 10 && hijri.day <= 13);
    if (hijri.month == 9 || eid) return null;
    final monThu = _hijri['monThu'] as Map<String, dynamic>;
    final weekday = (monThu['days'] as Map<String, dynamic>)['${tomorrow.weekday}'] as String?;
    return weekday == null ? null : (monThu['line'] as String).replaceAll('{weekday}', weekday);
  }

  /// Title and body of the nudge sent after the app has been left for a while.
  /// Nudges alternate between a verse and a sound hadith, and [n] walks both
  /// lists, so the same line comes back only after hundreds of nudges.
  (String, String, String) comeback(int n) {
    final slot = _slots['comeback'] as Map<String, dynamic>;
    final title = _pick((slot['titles'] as List).cast<String>(), n);
    final verse = ayahText;
    if (verse != null && n.isEven) {
      final refs = (slot['verses'] as List).cast<List<dynamic>>();
      final ref = refs[(n ~/ 2) % refs.length];
      final (surah, ayah) = (ref[0] as int, ref[1] as int);
      final lead = _pick((slot['verseLeads'] as List).cast<String>(), n ~/ 2);
      return (
        title,
        '$lead\n﴿${verse(surah, ayah)}﴾ (${surahName(surah)} ${toArabicDigits(ayah)})',
        '/mushaf?surah=$surah&ayah=$ayah',
      );
    }
    final list = (slot['sayings'] as List).cast<Map<String, dynamic>>();
    final h = list[(verse == null ? n : n ~/ 2) % list.length];
    return (title, '${slot['hadithLead']} «${h['text']}» (${h['src']})', '/sunnah');
  }

  String _withDua(String line, String slot, String? dua) {
    if (dua == null) return line;
    return '$line\n${(_slots[slot]['withDua'] as String).replaceAll('{dua}', dua)}';
  }

  static String _quoted(String line, CompanionHadith? h) => h == null ? line : '$line\n«${h.text}»';

  static String _withSource(String line, CompanionHadith? source) =>
      source == null ? line : '$line\n(${source.source})';

  /// Slots whose time carries meaning (the last hour of Friday, the night's
  /// last third) keep it exactly; the rest move a little from day to day.
  static const _fixed = {'jumuaHour', 'jumuaLast', 'night', 'qiyam'};

  /// Up to a quarter of an hour either way, different each day and for each slot.
  static int _drift(int day, String slot) {
    final seed = slot.codeUnits.fold(day * 31, (a, c) => (a * 17 + c) & 0x7fffffff);
    return Random(seed).nextInt(31) - 15;
  }

  /// Walks a list in a fresh shuffled order each round, so the same line does
  /// not come back on fixed days and two lists of the same length do not move
  /// in step. A round never starts with the line the previous one ended on.
  static String _pick(List<String> list, int n) {
    if (list.length < 3) return list[n % list.length];
    List<int> order(int round) {
      final seed = list.first.codeUnits.fold(round * 7919 + list.length, (a, c) => (a * 31 + c) & 0x7fffffff);
      return List.generate(list.length, (i) => i)..shuffle(Random(seed));
    }

    final round = n ~/ list.length;
    final current = order(round);
    if (round > 0 && current.first == order(round - 1).last) {
      final first = current.removeAt(0);
      current.insert(1, first);
    }
    return list[current[n % list.length]];
  }

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}

/// Why a surah is worth opening today.
class SurahFacts {
  const SurahFacts({required this.letters, this.theme, this.virtue});
  final int letters;
  final String? theme;

  /// Id of a hadith on the surah's virtue; shown only when it is sound.
  final String? virtue;
}
