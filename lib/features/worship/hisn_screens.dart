import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';

/// One entry of Hisn al-Muslim: either the dua as written, or verses that are
/// always shown from the bundled mushaf.
class HisnItem {
  const HisnItem({required this.count, required this.source, this.text, this.verses = const []});

  factory HisnItem.fromJson(Map<String, dynamic> json) => HisnItem(
    text: json['text'] as String?,
    count: json['count'] as int,
    source: json['src'] as String,
    verses: [for (final r in (json['q'] as List?) ?? const []) ((r as List)[0] as int, r[1] as int, r[2] as int)],
  );

  final String? text;
  final int count;
  final String source;
  final List<(int, int, int)> verses;
}

class HisnChapter {
  const HisnChapter(this.title, this.items);
  final String title;
  final List<HisnItem> items;
}

/// Only entries traced to a sound source are bundled; the morning, evening,
/// sleep and after-prayer chapters live in the app's own adhkar.
final hisnProvider = FutureProvider<List<HisnChapter>>((ref) async {
  final raw = jsonDecode(await rootBundle.loadString('assets/content/hisn.json')) as List;
  return [
    for (final c in raw.cast<Map<String, dynamic>>())
      HisnChapter(c['title'] as String, [
        for (final i in (c['items'] as List).cast<Map<String, dynamic>>()) HisnItem.fromJson(i),
      ]),
  ];
});

class HisnScreen extends ConsumerStatefulWidget {
  const HisnScreen({super.key});

  @override
  ConsumerState<HisnScreen> createState() => _HisnScreenState();
}

class _HisnScreenState extends ConsumerState<HisnScreen> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final chapters = ref.watch(hisnProvider).valueOrNull;
    final words = normalizeArabic(_filter).split(' ').where((w) => w.isNotEmpty).toList();
    final shown = [
      for (final (i, c) in (chapters ?? const <HisnChapter>[]).indexed)
        if (words.every(normalizeArabic(c.title).contains)) (i, c),
    ];
    return AppScreen(
      title: context.l.hisnTitle,
      children: [
        Muted(context.l.hisnIntro, center: true),
        TextField(
          onChanged: (v) => setState(() => _filter = v),
          decoration: InputDecoration(
            hintText: context.l.hisnSearchHint,
            prefixIcon: Icon(Ic.search, size: 14.u),
          ),
        ),
        if (words.isEmpty)
          Wrap(
            spacing: 5.u,
            runSpacing: 5.u,
            alignment: WrapAlignment.center,
            children: [
              Pill(context.l.adhkarMorning, onTap: () => context.push('/adhkar/morning')),
              Pill(context.l.adhkarEvening, onTap: () => context.push('/adhkar/evening')),
              Pill(context.l.adhkarSleep, onTap: () => context.push('/adhkar/sleep')),
              Pill(context.l.adhkarOf(context.l.catAfterPrayer), onTap: () => context.push('/adhkar/prayer')),
            ],
          ),
        if (chapters == null)
          const Center(child: CircularProgressIndicator())
        else if (shown.isEmpty)
          Muted(context.l.sunnahNoResults, center: true)
        else
          for (final (i, c) in shown)
            AppCard(
              onTap: () => context.push('/hisn/$i'),
              child: Row(
                children: [
                  Expanded(child: Heading(c.title, size: 10.5)),
                  Muted(toArabicDigits(c.items.length)),
                  SizedBox(width: 4.u),
                  Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                ],
              ),
            ),
      ],
    );
  }
}

class HisnChapterScreen extends ConsumerWidget {
  const HisnChapterScreen({required this.index, super.key});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chapters = ref.watch(hisnProvider).valueOrNull;
    if (chapters == null || index < 0 || index >= chapters.length) {
      return AppScreen(
        title: context.l.hisnTitle,
        children: const [Center(child: CircularProgressIndicator())],
      );
    }
    final chapter = chapters[index];
    return AppScreen(title: chapter.title, children: [for (final item in chapter.items) _HisnCard(item)]);
  }
}

class _HisnCard extends StatelessWidget {
  const _HisnCard(this.item);

  final HisnItem item;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (item.text != null)
            Text(
              item.text!,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 12.5.u, height: 1.9, color: inkOf(context)),
            )
          else
            for (final (surah, from, to) in item.verses)
              AyahCard(surah: surah, ayah: from, to: from == to ? null : to, size: 12.5, boxed: false),
          SizedBox(height: 4.u),
          Row(
            children: [
              Expanded(child: RefLine(item.source)),
              if (item.count > 1) Pill(context.l.hisnTimes(toArabicDigits(item.count))),
            ],
          ),
        ],
      ),
    );
  }
}
