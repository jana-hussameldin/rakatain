import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/broadcast/broadcast_screens.dart';

/// Everything the admin dashboard shows, read in one call. The database
/// refuses anyone who is not an admin.
class AdminStats {
  const AdminStats(this._raw);

  final Map<String, dynamic> _raw;

  int count(String key) => (_raw[key] as num?)?.toInt() ?? 0;

  Map<String, int> group(String key) => {
    for (final e in ((_raw[key] as Map?) ?? const {}).entries) '${e.key}': (e.value as num?)?.toInt() ?? 0,
  };

  List<({DateTime day, int active, int joined})> get days => [
    for (final d in (_raw['days'] as List?) ?? const [])
      if (d is Map && d['day'] is String)
        (
          day: DateTime.parse(d['day'] as String),
          active: (d['active'] as num?)?.toInt() ?? 0,
          joined: (d['joined'] as num?)?.toInt() ?? 0,
        ),
  ];

  List<Map<String, dynamic>> get broadcasts => [
    for (final b in (_raw['broadcasts'] as List?) ?? const [])
      if (b is Map<String, dynamic>) b,
  ];
}

final adminStatsProvider = FutureProvider.autoDispose<AdminStats?>((ref) async {
  final raw = await ref.watch(accountServiceProvider).rpc('admin_stats');
  return raw is Map<String, dynamic> ? AdminStats(raw) : null;
});

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final stats = ref.watch(adminStatsProvider);
    return AppScreen(
      title: l.adminDashTitle,
      trailing: BarIcon(Ic.plus, label: l.settingsBroadcast, onTap: () => context.push('/admin/broadcast')),
      children: switch (stats) {
        AsyncData(value: final s?) => _sections(context, ref, s),
        AsyncData() || AsyncError() => [
          EmptyNote(l.adminDashError, icon: Ic.gauge),
          Center(
            child: Pill(l.retry, icon: Ic.rotateCw, onTap: () => ref.invalidate(adminStatsProvider)),
          ),
        ],
        _ => [const VerseLoader()],
      },
    );
  }

  List<Widget> _sections(BuildContext context, WidgetRef ref, AdminStats s) {
    final l = context.l;
    final platforms = s.group('platforms');
    final features = s.group('features');
    return [
      SectionLabel(l.adminDashUsers),
      _TileGrid([
        (l.adminDashAccounts, s.count('accounts')),
        (l.adminDashNew7, s.count('new_7')),
        (l.adminDashActiveToday, s.count('active_1')),
        (l.adminDashActive7, s.count('active_7')),
        (l.adminDashActive30, s.count('active_30')),
        (l.adminDashOpens30, s.count('opens_30')),
      ]),
      SectionLabel(l.adminDashDaily),
      AppCard(child: _DailyBars(s.days)),
      SectionLabel(l.adminDashNotices),
      _TileGrid([
        (l.adminDashPushOn, s.count('push_on')),
        (l.adminDashPushOff, s.count('push_off')),
        (l.adminDashBroadcasts, s.count('broadcasts_total')),
        (l.adminDashDevices, s.count('push_devices')),
      ]),
      if (platforms.isNotEmpty) ...[
        SectionLabel(l.adminDashPlatforms),
        AppCard(
          child: Wrap(
            spacing: 6.u,
            runSpacing: 6.u,
            alignment: WrapAlignment.center,
            children: [
              for (final e in platforms.entries) Pill('${_platformName(context, e.key)} · ${toArabicDigits(e.value)}'),
            ],
          ),
        ),
      ],
      SectionLabel(l.adminDashFeatures),
      AppCard(
        child: Column(
          children: [
            for (final (key, name) in [
              ('prayers', l.adminDashFeaturePrayers),
              ('reading', l.adminDashFeatureReading),
              ('adhkar', l.adminDashFeatureAdhkar),
              ('habits', l.adminDashFeatureHabits),
              ('hifz', l.adminDashFeatureHifz),
              ('notes', l.adminDashFeatureNotes),
            ])
              Padding(
                padding: EdgeInsets.symmetric(vertical: 3.u),
                child: Row(
                  children: [
                    Expanded(child: Body(name)),
                    Heading(toArabicDigits(features[key] ?? 0), size: 11),
                  ],
                ),
              ),
          ],
        ),
      ),
      SectionLabel(l.adminDashHistory),
      if (s.broadcasts.isEmpty)
        EmptyNote(l.messagesEmpty, icon: Ic.messageCircle)
      else
        for (final b in s.broadcasts) _SentRow(b),
      Muted(l.adminDashNote, center: true, size: 8.6),
    ];
  }

  static String _platformName(BuildContext context, String key) => switch (key) {
    'web' => context.l.adminDashWeb,
    'android' => 'Android',
    'iOS' || 'ios' => 'iPhone',
    _ => key,
  };
}

class _TileGrid extends StatelessWidget {
  const _TileGrid(this.tiles);

  final List<(String, int)> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = (box.maxWidth - 6.u) / 2;
      return Wrap(
        spacing: 6.u,
        runSpacing: 6.u,
        children: [
          for (final (label, value) in tiles)
            SizedBox(
              width: width,
              child: AppCard(
                child: Column(
                  children: [
                    Text(
                      toArabicDigits(value),
                      style: TextStyle(fontSize: 20.u, fontWeight: FontWeight.w700, color: context.tone.pine),
                    ),
                    Muted(label, center: true, size: 8.6),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _DailyBars extends StatelessWidget {
  const _DailyBars(this.days);

  final List<({DateTime day, int active, int joined})> days;

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return Muted(context.l.adminDashNoData, center: true);
    final top = days.fold<int>(1, (m, d) => d.active > m ? d.active : m);
    return Column(
      children: [
        SizedBox(
          height: 90.u,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in days)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 1.5.u),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (d.active > 0) Muted(toArabicDigits(d.active), size: 7),
                        Container(
                          height: (70 * d.active / top).u + 2.u,
                          decoration: BoxDecoration(
                            color: d.active > 0 ? context.tone.sage : context.tone.line,
                            borderRadius: BorderRadius.circular(3.u),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: 4.u),
        Row(
          children: [
            Muted(toArabicDigits('${days.first.day.day}/${days.first.day.month}'), size: 7.5),
            const Spacer(),
            Muted(context.l.adminDashBarsHint, size: 7.5),
            const Spacer(),
            Muted(toArabicDigits('${days.last.day.day}/${days.last.day.month}'), size: 7.5),
          ],
        ),
      ],
    );
  }
}

class _SentRow extends StatelessWidget {
  const _SentRow(this.row);

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final dua = row['kind'] == 'dua';
    final at = DateTime.tryParse('${row['created_at']}')?.toLocal();
    final to = row['to_email'] as String?;
    final status = '${row['push_status'] ?? ''}';
    final push = switch (row['push_status']) {
      _ when status.startsWith('backup:') => l.adminDashPushBackup(toArabicDigits(status.substring(7))),
      'sent' => l.adminDashPushSent,
      'failed' => l.adminDashPushFailed,
      'not_configured' => l.adminDashPushMissing,
      _ => l.adminDashPushUnknown,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(dua ? Ic.heartHandshake : Ic.messageCircle, size: 9),
              SizedBox(width: 6.u),
              Expanded(
                child: Heading(
                  (row['title'] as String?) ?? (dua ? l.broadcastDuaTitle : l.broadcastMessageTitle),
                  size: 10,
                ),
              ),
              if (at != null) Muted(dayLabel(context, at), size: 8.2),
            ],
          ),
          SizedBox(height: 4.u),
          Text(
            '${row['body'] ?? ''}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.u, height: 1.6, color: context.tone.ink),
          ),
          SizedBox(height: 5.u),
          Wrap(
            spacing: 5.u,
            runSpacing: 4.u,
            children: [
              Pill(to == null ? l.adminDashToAll : l.adminDashToOne(to), icon: Ic.users, size: 8.2),
              Pill(push, icon: Ic.bell, size: 8.2),
            ],
          ),
        ],
      ),
    );
  }
}
