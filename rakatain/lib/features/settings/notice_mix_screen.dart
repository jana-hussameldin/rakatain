import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/companion.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';

final _mixProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  ref.watch(revisionProvider);
  return ref.read(storeProvider).jsonSetting('notice_mix');
});

/// The rest of today's reminders as they will now arrive.
final _previewProvider = FutureProvider.autoDispose<List<CompanionNotice>>((ref) async {
  ref.watch(_mixProvider);
  final now = DateTime.now();
  final day = await ref.read(remindersProvider).companionDay(ref.read(scheduleProvider), now);
  final next = [
    for (final n in day)
      if (n.at.isAfter(now)) n,
  ];
  if (next.isNotEmpty) return next.take(4).toList();
  final tomorrow = await ref
      .read(remindersProvider)
      .companionDay(ref.read(scheduleProvider), now.add(const Duration(days: 1)));
  return tomorrow.take(4).toList();
});

/// What the day's reminders carry: the app's own mix by default, or the
/// kinds the reader picks, taking turns through the day.
class NoticeMixScreen extends ConsumerWidget {
  const NoticeMixScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final mix = ref.watch(_mixProvider).valueOrNull;
    if (mix == null) return const LoadingScreen();
    final kinds = {...(mix['kinds'] as List? ?? const []).cast<String>()}..remove('default');
    final keepDefault = (mix['kinds'] as List?)?.contains('default') ?? false;
    final custom = kinds.isNotEmpty;
    final surah = (mix['surah'] as int?) ?? 67;
    final quran = ref.watch(contentProvider).quran;

    /// Every change starts from what is saved now, not from this build's copy,
    /// so quick taps on several rows all count.
    Future<void> change(Map<String, dynamic> Function(Map<String, dynamic> saved) edit) async {
      final store = ref.read(storeProvider);
      final saved = await store.jsonSetting('notice_mix');
      await store.setJsonSetting('notice_mix', edit(saved));
      unawaited(ref.read(remindersProvider).planCompanion(ref.read(scheduleProvider)));
    }

    Future<void> save(Map<String, dynamic> values) => change((saved) => {...saved, ...values});

    Future<void> toggle(String kind) => change((saved) {
      final all = (saved['kinds'] as List? ?? const []).cast<String>();
      final keep = all.contains('default');
      final next = {...all}..remove('default');
      next.contains(kind) ? next.remove(kind) : next.add(kind);
      return {
        ...saved,
        'kinds': [
          if (keep && next.isNotEmpty) 'default',
          for (final k in Reminders.mixKinds)
            if (next.contains(k)) k,
        ],
        if (kind == 'ordered' || kind == 'surah') 'reset': DateTime.now().millisecondsSinceEpoch,
      };
    });

    final options = [
      ('hadith', l.mixHadith, l.mixHadithSub),
      ('dhikr', l.mixDhikr, l.mixDhikrSub),
      ('ordered', l.mixOrdered, l.mixOrderedSub),
      ('wird', l.mixWird, l.mixWirdSub),
      ('surah', l.mixSurah, l.mixSurahSub(quran.surah(surah).name)),
    ];
    final preview = ref.watch(_previewProvider).valueOrNull;
    return AppScreen(
      title: l.noticeMixTitle,
      rafiq: false,
      children: [
        Muted(l.mixIntro, size: 9.8),
        OptionTile(l.mixDefault, sub: l.mixDefaultSub, selected: !custom, onTap: () => save({'kinds': <String>[]})),
        SectionLabel(l.mixOrPick),
        for (final (key, title, sub) in options)
          OptionTile(title, sub: sub, multi: true, selected: kinds.contains(key), onTap: () => toggle(key)),
        if (kinds.contains('surah'))
          AppCard(
            child: Row(
              children: [
                Expanded(child: Heading(l.mixWhichSurah, size: 10.5)),
                DropdownButton<int>(
                  value: surah,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (var s = 1; s <= 114; s++)
                      DropdownMenuItem(value: s, child: Text('${toArabicDigits(s)}. ${quran.surah(s).name}')),
                  ],
                  onChanged: (v) =>
                      v == null ? null : save({'surah': v, 'reset': DateTime.now().millisecondsSinceEpoch}),
                ),
              ],
            ),
          ),
        if (custom)
          OptionTile(
            l.mixKeepDefault,
            sub: l.mixKeepDefaultSub,
            multi: true,
            selected: keepDefault,
            onTap: () => change((saved) {
              final all = (saved['kinds'] as List? ?? const []).cast<String>();
              final rest = all.where((k) => k != 'default');
              return {
                ...saved,
                'kinds': [if (!all.contains('default')) 'default', ...rest],
              };
            }),
          ),
        if (kinds.contains('ordered'))
          AppButton(
            l.mixOrderedRestart,
            tone: ButtonTone.text,
            onTap: () => save({'orderedFrom': 1, 'reset': DateTime.now().millisecondsSinceEpoch}),
          ),
        if (preview != null && preview.isNotEmpty) ...[
          SectionLabel(l.mixPreview),
          for (final n in preview)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Muted('${toArabicDigits(clock(n.at))} ${clockPeriod(context, n.at)}', size: 8.5),
                  SizedBox(height: 2.u),
                  Heading(n.title, size: 10.5),
                  SizedBox(height: 3.u),
                  Text(
                    n.body,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.u, height: 1.6),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
