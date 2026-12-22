import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/domain/hijri.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';

/// The moments of the day an admin can place a notice at, each tied to the
/// companion notices it may stand in for.
enum CuratedSlot {
  morning(['morning']),
  midday(['dhikr', 'salawat']),
  noon(['surah']),
  evening(['evening']),
  maghrib(['hadith']),
  night(['sleep']),
  lastThird(['night', 'qiyam']);

  const CuratedSlot(this.companionSlots);

  /// The companion slots this moment covers, in the order they are looked for.
  final List<String> companionSlots;

  static CuratedSlot? parse(String? name) => values.where((s) => s.name == name).firstOrNull;

  /// When a notice of this moment goes out on a day the usual one does not.
  DateTime defaultTime(PrayerDay times, DateTime nightThird) => switch (this) {
    morning => times.sunrise.add(const Duration(minutes: 25)),
    midday => times.sunrise.add(const Duration(hours: 3, minutes: 15)),
    noon => times.dhuhr.add(const Duration(minutes: 45)),
    evening => times.asr.add(const Duration(minutes: 25)),
    maghrib => times.maghrib.add(const Duration(minutes: 40)),
    night => times.isha.add(const Duration(minutes: 100)),
    lastThird => nightThird,
  };
}

/// What a curated notice does on its days.
enum CuratedMode {
  /// Goes out as well as the usual notice of its moment.
  add,

  /// Goes out in place of the usual notice of its moment.
  replace,

  /// Holds the usual notice of its moment back.
  skip;

  static CuratedMode parse(String? name) => values.where((m) => m.name == name).firstOrNull ?? add;
}

/// A notice an admin added from the app, as every device plans it.
class CuratedNotice {
  const CuratedNotice({
    required this.id,
    required this.slot,
    required this.mode,
    required this.body,
    this.title,
    this.source,
    this.everyDays = 14,
    this.hijriMonth,
    this.startsOn,
    this.endsOn,
    this.active = true,
  });

  /// Null for a row this version cannot read, which is then left out.
  static CuratedNotice? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final slot = CuratedSlot.parse(j['slot'] as String?);
    if (id is! String || slot == null) return null;
    final mode = CuratedMode.parse(j['mode'] as String?);
    final body = (j['body'] as String? ?? '').trim();
    if (mode != CuratedMode.skip && body.isEmpty) return null;
    return CuratedNotice(
      id: id,
      slot: slot,
      mode: mode,
      body: body,
      title: (j['title'] as String?)?.trim(),
      source: (j['source'] as String?)?.trim(),
      everyDays: ((j['every_days'] as num?)?.toInt() ?? 14).clamp(1, 60),
      hijriMonth: (j['hijri_month'] as num?)?.toInt(),
      startsOn: DateTime.tryParse(j['starts_on'] as String? ?? ''),
      endsOn: DateTime.tryParse(j['ends_on'] as String? ?? ''),
      active: j['active'] as bool? ?? true,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'slot': slot.name,
    'mode': mode.name,
    'body': body,
    'title': title,
    'source': source,
    'every_days': everyDays,
    'hijri_month': hijriMonth,
    'starts_on': startsOn == null ? null : dateText(startsOn!),
    'ends_on': endsOn == null ? null : dateText(endsOn!),
    'active': active,
  };

  static String dateText(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  final String id;
  final CuratedSlot slot;
  final CuratedMode mode;
  final String body;
  final String? title;
  final String? source;

  /// Goes out once every this many days within its window.
  final int everyDays;

  /// Only in this Hijri month, when set.
  final int? hijriMonth;

  /// Only between these dates (inclusive), when set.
  final DateTime? startsOn;
  final DateTime? endsOn;
  final bool active;

  /// Whether [date] falls inside the notice's window.
  bool coversDate(DateTime date) {
    if (!active) return false;
    final day = DateTime(date.year, date.month, date.day);
    if (startsOn != null && day.isBefore(DateTime(startsOn!.year, startsOn!.month, startsOn!.day))) return false;
    if (endsOn != null && day.isAfter(DateTime(endsOn!.year, endsOn!.month, endsOn!.day))) return false;
    if (hijriMonth != null && HijriDate.fromGregorian(day).month != hijriMonth) return false;
    return true;
  }

  /// Whether the notice goes out on [date]: inside its window, and on its
  /// rhythm. Each notice starts its rhythm on a day of its own, taken from its
  /// id, so notices that share a rhythm do not all land on the same day.
  bool dueOn(DateTime date) {
    if (!coversDate(date)) return false;
    final anchor = id.codeUnits.fold<int>(0, (a, c) => (a * 31 + c) % 1000003) % everyDays;
    return (CompanionPlanner.dayNumber(date) + anchor) % everyDays == 0;
  }

  String get text => source == null || source!.isEmpty ? body : '$body\n$source';
}

/// Lays the admin's notices over one day of the companion plan. At each
/// moment of the day at most one notice takes the usual one's place (or holds
/// it back) and at most one comes in addition, so a busy schedule still sends
/// no more than a notice or two at a time. When several are due at the same
/// moment, they take turns day by day.
List<CompanionNotice> applyCurated(
  List<CompanionNotice> plan,
  List<CuratedNotice> curated, {
  required PrayerDay times,
  required DateTime nightThird,
  required String defaultTitle,
}) {
  if (curated.isEmpty) return plan;
  final date = times.date;
  final n = CompanionPlanner.dayNumber(date);
  final out = [...plan];
  for (final slot in CuratedSlot.values) {
    final due = [
      for (final c in curated)
        if (c.slot == slot && c.dueOn(date)) c,
    ];
    if (due.isEmpty) continue;
    final usual = out.indexWhere((p) => slot.companionSlots.contains(p.slot));
    final at = usual >= 0 ? out[usual].at : slot.defaultTime(times, nightThird);

    final instead = [
      for (final c in due)
        if (c.mode != CuratedMode.add) c,
    ];
    if (instead.isNotEmpty) {
      final pick = instead[n % instead.length];
      if (pick.mode == CuratedMode.skip) {
        if (usual >= 0) out.removeAt(usual);
      } else {
        final notice = CompanionNotice(
          at: at,
          slot: 'curated',
          title: pick.title?.isNotEmpty ?? false ? pick.title! : (usual >= 0 ? out[usual].title : defaultTitle),
          body: pick.text,
          route: usual >= 0 ? out[usual].route : '/home',
        );
        if (usual >= 0) {
          out[usual] = notice;
        } else {
          out.add(notice);
        }
      }
    }

    final extra = [
      for (final c in due)
        if (c.mode == CuratedMode.add) c,
    ];
    if (extra.isNotEmpty) {
      final pick = extra[n % extra.length];
      out.add(
        CompanionNotice(
          at: at.add(const Duration(minutes: 7)),
          slot: 'curated',
          title: pick.title?.isNotEmpty ?? false ? pick.title! : defaultTitle,
          body: pick.text,
          route: '/home',
        ),
      );
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}
