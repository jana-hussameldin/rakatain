import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/library_content.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/library/chapters.dart';

/// Companions and the righteous. Prophets live in the Quran stories, which
/// are told by the verses themselves.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return LibraryGate(
      title: context.l.peopleTitle,
      builder: (library) {
        final group = PersonGroup.values[_tab.clamp(0, 1)];
        return [
          Segmented(
            items: [context.l.catCompanions, context.l.catRighteous, context.l.catProphets],
            selected: _tab,
            onChanged: (v) => v == 2 ? context.push('/stories') : setState(() => _tab = v),
          ),
          for (final (i, p) in library.people.where((p) => p.group == group).indexed)
            Reveal(
              index: i,
              child: AppCard(
                onTap: () => context.push('/people/${p.key}'),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Heading(p.name), Muted(p.tag)],
                      ),
                    ),
                    ReadTick('people:${p.key}'),
                    SizedBox(width: 4.u),
                    Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                  ],
                ),
              ),
            ),
          Muted(context.l.peopleNote, center: true, size: 9.4),
        ];
      },
    );
  }
}

class PersonScreen extends ConsumerWidget {
  const PersonScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(libraryProvider).valueOrNull?.person(id).name;
    return LibraryGate(
      title: name ?? context.l.peopleTitle,
      builder: (library) {
        final p = library.person(id);
        final chapters = ref.watch(chaptersProvider).valueOrNull?['people']?[id];
        return [
          Center(child: Muted(p.tag)),
          AppCard(child: Body(p.story)),
          if (chapters != null) ChapterList(chapters),
          for (final v in p.quran) AyahCard(surah: v.surah, ayah: v.ayah, to: v.to, size: 12.5),
          for (final h in p.hadith) HadithCard(h, size: 11.5),
          InfoCard(
            color: context.tone.amberLight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(context.l.lessonForYou), Body(p.lesson, size: 10.4)],
            ),
          ),
          ReadToggle('people:$id'),
          if (p.source != null) Muted(context.l.historySource(p.source!), size: 9, center: true),
        ];
      },
    );
  }
}

/// Everyday strengths of a believer, each tied to its text.
class StrengthsScreen extends ConsumerWidget {
  const StrengthsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hadith = ref.watch(contentProvider).hadith;
    return LibraryGate(
      title: context.l.strengthsTitle,
      builder: (library) => [
        Muted(context.l.strengthsIntro, size: 10),
        for (final (i, s) in library.strengths.indexed)
          Reveal(
            index: i,
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Heading(s.title),
                  Body(s.line, size: 10.4),
                  SizedBox(height: 4.u),
                  if (s.hadith != null) HadithCard(s.hadith!, size: 11, boxed: false),
                  if (s.verse case final v?)
                    AyahCard(surah: v.surah, ayah: v.ayah, from: v.from ?? 0, until: v.until, boxed: false),
                ],
              ),
            ),
          ),
        SectionLabel(context.l.weakTitle),
        Muted(context.l.weakIntro, size: 9.8),
        for (final id in library.weakHadith)
          if (hadith[id] case final h?)
            InfoCard(
              color: context.tone.clayLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '«${h.text}»',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 11.u, height: 1.8, color: inkOf(context)),
                  ),
                  RefLine(context.citation(h.sources, grade: h.grade)),
                ],
              ),
            ),
      ],
    );
  }
}
