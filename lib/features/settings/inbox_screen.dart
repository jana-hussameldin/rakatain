import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/notice_inbox.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/settings/web_reminders.dart';

const _seenKey = 'inbox_seen';

NoticeInbox? _inbox(Ref ref) => switch (ref.watch(notificationServiceProvider)) {
  final NoticeInbox inbox => inbox,
  _ => null,
};

final inboxDeliveredProvider = FutureProvider.autoDispose<List<InboxNotice>>((ref) async {
  ref.watch(revisionProvider);
  ref.watch(minuteProvider);
  return await _inbox(ref)?.delivered() ?? const [];
});

/// Whether the phone or browser shows reminders; null when it cannot tell.
final noticesEnabledProvider = FutureProvider.autoDispose<bool?>((ref) async {
  ref.watch(revisionProvider);
  return ref.read(notificationServiceProvider).enabled();
});

/// Reminders that came since the reader last opened the notifications page.
final inboxUnreadProvider = FutureProvider.autoDispose<List<InboxNotice>>((ref) async {
  final all = await ref.watch(inboxDeliveredProvider.future);
  final seen = int.tryParse(await ref.read(storeProvider).setting(_seenKey) ?? '') ?? 0;
  return [
    for (final n in all)
      if (n.at.millisecondsSinceEpoch > seen) n,
  ];
});

String _dayLabel(BuildContext context, DateTime at) {
  final now = DateTime.now();
  final day = DateTime(at.year, at.month, at.day);
  final diff = DateTime(now.year, now.month, now.day).difference(day).inDays;
  return switch (diff) {
    0 => context.l.inboxToday,
    1 => context.l.inboxYesterday,
    -1 => context.l.inboxTomorrow,
    _ => '${weekdayName(context, at)} ${toArabicDigits(at.day)}/${toArabicDigits(at.month)}',
  };
}

/// Every reminder the app sent, by day and time, and the ones still to come.
/// Nothing is lost when the phone hid a notification or never had permission.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(storeProvider).setSetting(_seenKey, '${DateTime.now().millisecondsSinceEpoch}'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final enabled = ref.watch(noticesEnabledProvider).valueOrNull;
    final items = ref.watch(inboxDeliveredProvider).valueOrNull;
    final now = DateTime.now();
    final today = (items ?? const <InboxNotice>[])
        .where((n) => n.at.year == now.year && n.at.month == now.month && n.at.day == now.day)
        .length;
    final rows = <Widget>[];
    String? lastDay;
    for (final n in items ?? const <InboxNotice>[]) {
      final day = _dayLabel(context, n.at);
      if (day != lastDay) {
        rows.add(SectionLabel(day));
        lastDay = day;
      }
      rows.add(_NoticeRow(n));
    }
    return AppScreen(
      title: l.inboxTitle,
      children: [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 12.u, vertical: 11.u),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.u),
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [context.tone.pine, Color.lerp(context.tone.pine, const Color(0xFF0B1424), 0.35)!],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38.u,
                height: 38.u,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x33FFFFFF), shape: BoxShape.circle),
                child: Icon(Ic.bellRing, size: 18.u, color: AppColors.kidSun),
              ),
              SizedBox(width: 9.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.inboxTodayCount(toArabicDigits(today)),
                      style: TextStyle(fontSize: 12.5.u, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                    SizedBox(height: 2.u),
                    Text(
                      l.inboxHeaderSub,
                      style: TextStyle(fontSize: 9.u, height: 1.5, color: const Color(0xE6FFFFFF)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (enabled == false) const NoticesOffCard(),
        AppCard(
          onTap: () => context.push('/settings/notice-mix'),
          child: Row(
            children: [
              FeatureArt(Ic.slidersHorizontal, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(l.noticeMixTitle, size: 10.5), Muted(l.noticeMixEntrySub, size: 9)],
                ),
              ),
              Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
            ],
          ),
        ),
        if (items == null)
          const Center(child: CircularProgressIndicator())
        else if (items.isEmpty)
          Muted(l.inboxEmpty, size: 10, center: true)
        else
          ...rows,
      ],
    );
  }
}

/// A colour for each kind of reminder, from where it leads.
Color _accentOf(BuildContext context, String? route) {
  final r = route ?? '';
  if (r.startsWith('/adhkar') || r.startsWith('/tasbih')) return context.tone.amber;
  if (r.startsWith('/mushaf') || r.startsWith('/explain/ayah') || r.startsWith('/khatma')) return context.tone.pine;
  if (r.startsWith('/explain/hadith') || r.startsWith('/sunnah')) return context.tone.clay;
  if (r.startsWith('/worship') || r.startsWith('/qiyam')) return AppColors.kidSky;
  return context.tone.sage;
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow(this.n);

  final InboxNotice n;

  @override
  Widget build(BuildContext context) {
    final accent = _accentOf(context, n.route);
    return AppCard(
      onTap: n.route == null ? null : () => context.push(n.route!),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46.u,
            padding: EdgeInsets.symmetric(vertical: 5.u),
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10.u)),
            child: Column(
              children: [
                Text(
                  toArabicDigits(clock(n.at)),
                  style: TextStyle(fontSize: 11.u, fontWeight: FontWeight.w700, color: accent),
                ),
                Muted(clockPeriod(context, n.at), size: 8.5),
              ],
            ),
          ),
          SizedBox(width: 8.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(n.title, size: 10.5),
                SizedBox(height: 3.u),
                Text(n.body, style: TextStyle(fontSize: 10.u, height: 1.6)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown where reminders matter while the phone or browser blocks them: the
/// reminders still collect in the app, and one tap turns them on.
class NoticesOffCard extends ConsumerWidget {
  const NoticesOffCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final web = ref.watch(webRemindersAvailableProvider);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(Ic.bellRing, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(l.noticesOffTitle, size: 11), Muted(l.noticesOffBody, size: 9.5)],
                ),
              ),
            ],
          ),
          SizedBox(height: 6.u),
          AppButton(
            l.noticesOffAction,
            onTap: () async {
              if (web) {
                await setWebReminders(context, ref, on: true);
              } else {
                await context.push('/permissions');
              }
              ref.invalidate(noticesEnabledProvider);
            },
          ),
        ],
      ),
    );
  }
}

/// On the home screen: the reminders of today the reader has not seen,
/// when the phone did not show them.
class MissedNoticesCard extends ConsumerWidget {
  const MissedNoticesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(noticesEnabledProvider).valueOrNull != false) return const SizedBox.shrink();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final missed = [
      for (final n in ref.watch(inboxUnreadProvider).valueOrNull ?? const <InboxNotice>[])
        if (n.at.isAfter(today)) n,
    ];
    if (missed.isEmpty) return const SizedBox.shrink();
    final l = context.l;
    final last = missed.first;
    return AppCard(
      onTap: () => context.push('/notifications'),
      child: Row(
        children: [
          FeatureArt(Ic.bellRing, size: 12),
          SizedBox(width: 8.u),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(l.missedNotices(toArabicDigits(missed.length)), size: 10.5),
                Muted('${last.title}: ${last.body}', size: 9),
              ],
            ),
          ),
          Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
        ],
      ),
    );
  }
}

/// The bell on the home screen, with the number of reminders not yet seen.
class InboxBell extends ConsumerWidget {
  const InboxBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(inboxUnreadProvider).valueOrNull?.length ?? 0;
    final night = isNight(context);
    return Pressable(
      onTap: () => context.push('/notifications'),
      semanticLabel: context.l.inboxTitle,
      child: SizedBox(
        width: 30.u,
        height: 30.u,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 28.u,
              height: 28.u,
              decoration: BoxDecoration(
                color: surfaceOf(context),
                shape: BoxShape.circle,
                border: Border.all(color: night ? AppColors.nightLine : context.tone.line),
              ),
              child: Icon(Ic.bell, size: 13.u, color: night ? AppColors.nightInk : context.tone.ink),
            ),
            if (unread > 0)
              PositionedDirectional(
                top: -2.u,
                end: -2.u,
                child: Container(
                  constraints: BoxConstraints(minWidth: 15.u),
                  padding: EdgeInsets.symmetric(horizontal: 3.u, vertical: 1.u),
                  decoration: BoxDecoration(color: context.tone.clay, borderRadius: BorderRadius.circular(8.u)),
                  child: Text(
                    unread > 99 ? '+٩٩' : toArabicDigits(unread),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 8.u, color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
