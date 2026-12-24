import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/test/test_screens.dart';

/// Surah picker for the meaning quiz.
class MeaningPickScreen extends ConsumerStatefulWidget {
  const MeaningPickScreen({super.key});

  @override
  ConsumerState<MeaningPickScreen> createState() => _MeaningPickScreenState();
}

class _MeaningPickScreenState extends ConsumerState<MeaningPickScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final surahs = ref.watch(contentProvider).quran.surahs;
    final q = skeleton(_query);
    return AppScreen(
      title: context.l.meaningQuizTitle,
      children: [
        Muted(context.l.meaningQuizIntro, size: 10),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: context.l.searchSurah,
            prefixIcon: Icon(Ic.search, size: 13.u),
          ),
        ),
        for (final s in surahs.where((s) => q.isEmpty || skeleton(s.name).contains(q)))
          AppCard(
            onTap: () => context.push('/test/meaning/${s.number}'),
            child: Row(
              children: [
                SizedBox(width: 20.u, child: Muted(toArabicDigits(s.number), size: 9)),
                Expanded(child: Heading(s.name, size: 10.5)),
                Muted(context.l.ayatCount(toArabicDigits(s.count)), size: 9),
              ],
            ),
          ),
      ],
    );
  }
}

final _meaningSourceProvider = FutureProvider.family<Map<int, Map<int, String>>, int>((ref, surah) async {
  final next = surah % 114 + 1;
  return {surah: await ref.watch(tafsirProvider(surah).future), next: await ref.watch(tafsirProvider(next).future)};
});

/// Each question shows a verse and asks for its meaning. The right answer is
/// the verse's own explanation in al-Muyassar; the others are explanations of
/// other verses, so every option is real tafsir text.
class MeaningQuizScreen extends ConsumerWidget {
  const MeaningQuizScreen({required this.surah, super.key});

  final int surah;

  static const _perRound = 10;

  static String _short(String text) {
    const limit = 150;
    if (text.length <= limit) return text;
    final cut = text.lastIndexOf(' ', limit);
    return '${text.substring(0, cut > 60 ? cut : limit)} …';
  }

  static List<Json> questions(
    BuildContext context,
    QuranData quran,
    int surah,
    Map<int, Map<int, String>> tafsir,
    DateTime day,
  ) {
    final random = Random(day.year * 10000 + day.month * 100 + day.day + surah);
    final own = tafsir[surah]!;
    final pool = [
      for (final e in tafsir.entries)
        for (final t in e.value.entries) (e.key, t.key, _short(t.value)),
    ];
    final ayahs = own.keys.toList()..shuffle(random);
    final name = quran.surah(surah).name;
    return [
      for (final a in ayahs.take(_perRound))
        () {
          final right = _short(own[a]!);
          final others = (pool.where((p) => !(p.$1 == surah && p.$2 == a) && p.$3 != right).toList()..shuffle(random))
              .take(3)
              .map((p) => p.$3);
          final options = [right, ...others]..shuffle(random);
          return <String, dynamic>{
            'q': context.l.meaningQuestion(name, toArabicDigits(a)),
            'options': options,
            'answer': options.indexOf(right),
            'explain': own[a]!,
            'topic': context.l.meaningQuizTitle,
            's': surah,
            'a': a,
          };
        }(),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(_meaningSourceProvider(surah));
    return switch (source) {
      AsyncData(:final value) => QuizScreen(
        questions: questions(context, ref.read(contentProvider).quran, surah, value, ref.read(storeProvider).now),
        topic: 'meaning',
      ),
      AsyncError() => AppScreen(
        title: context.l.meaningQuizTitle,
        children: [EmptyNote(context.l.libraryFailed, icon: Ic.triangleAlert)],
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}
