import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/learn/day_facts.dart';

final _tajweedDoneProvider = storeQuery((s, _) => s.jsonSetting('tajweed_done'));

class TajweedScreen extends ConsumerWidget {
  const TajweedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessons = ref.watch(contentProvider).tajweed;
    final done = ref.watch(_tajweedDoneProvider).valueOrNull ?? const {};
    return AppScreen(
      title: context.l.tajweedTitle,
      children: [
        Muted(context.l.tajweedIntro, size: 10),
        for (final (i, lesson) in lessons.indexed)
          OptionTile(
            lesson['title'] as String,
            selected: done[lesson['key']] == true,
            onTap: () => context.push('/tajweed/$i'),
          ),
        ProgressBar(done.length / lessons.length),
        Muted(context.l.lessonsDone(done.length, lessons.length), center: true),
      ],
    );
  }
}

class TajweedLessonScreen extends ConsumerStatefulWidget {
  const TajweedLessonScreen({required this.index, super.key});

  final int index;

  @override
  ConsumerState<TajweedLessonScreen> createState() => _TajweedLessonScreenState();
}

class _TajweedLessonScreenState extends ConsumerState<TajweedLessonScreen> {
  bool _practice = false;
  int? _picked;

  Future<void> _finish(Json lesson) async {
    final store = ref.read(storeProvider);
    final done = await store.jsonSetting('tajweed_done');
    done[lesson['key'] as String] = true;
    await store.setJsonSetting('tajweed_done', done);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final lesson = ref.watch(contentProvider).tajweed[widget.index];
    final quiz = lesson['quiz'] as Json;
    final options = (quiz['options'] as List).cast<String>();
    if (_practice) {
      final answered = _picked != null;
      final right = _picked == quiz['answer'];
      return AppScreen(
        title: context.l.practiceOf(lesson['title'] as String),
        rafiq: false,
        footer: answered
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppButton(
                    context.l.reciteItVoice,
                    icon: Ic.mic,
                    tone: ButtonTone.soft,
                    onTap: () => context.push('/test/recite?surah=${lesson['s']}&ayah=${lesson['a']}'),
                  ),
                  SizedBox(height: 4.u),
                  AppButton(context.l.finish, onTap: () => _finish(lesson)),
                ],
              )
            : null,
        children: [
          Heading(quiz['q'] as String, size: 13),
          AyahCard(surah: lesson['s'] as int, ayah: lesson['a'] as int, size: 14),
          for (var i = 0; i < options.length; i++)
            OptionTile(
              options[i],
              selected: answered && i == quiz['answer'],
              onTap: answered ? null : () => setState(() => _picked = i),
              trailing: answered && i == _picked && !right ? Icon(Ic.x, size: 13.u, color: context.tone.clay) : null,
            ),
          if (answered)
            Reveal(
              child: InfoCard(
                color: right ? context.tone.sage : context.tone.amberLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Heading(right ? context.l.correctWord : context.l.almost),
                    Body(quiz['explain'] as String, size: 10),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return AppScreen(
      title: lesson['title'] as String,
      rafiq: false,
      footer: AppButton(context.l.practice, onTap: () => setState(() => _practice = true)),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(context.l.theRule),
              Body(lesson['rule'] as String, size: 10.2),
              for (final point in (lesson['points'] as List? ?? const []).cast<String>())
                Padding(
                  padding: EdgeInsets.only(top: 4.u),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsetsDirectional.only(top: 5.u, end: 5.u),
                        child: Icon(Ic.circle, size: 5.u, color: context.tone.pine),
                      ),
                      Expanded(child: Body(point, size: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        AyahCard(surah: lesson['s'] as int, ayah: lesson['a'] as int, size: 15),
        InfoCard(color: context.tone.amberLight, child: Body(lesson['tip'] as String, size: 10)),
      ],
    );
  }
}

class FiqhScreen extends ConsumerWidget {
  const FiqhScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessons = ref.watch(contentProvider).fiqh;
    return AppScreen(
      title: context.l.fiqhTitle,
      children: [
        Muted(context.l.fiqhIntro, size: 10),
        // Grouped by topic; each card names its own lesson.
        for (final topic in {for (final l in lessons) l['title'] as String}) ...[
          SectionLabel(topic),
          for (final (i, l) in lessons.indexed)
            if (l['title'] == topic)
              AppCard(
                onTap: () => context.push('/fiqh/$i'),
                child: Row(
                  children: [
                    Expanded(child: Heading(l['lesson'] as String? ?? topic, size: 11)),
                    Icon(Ic.chevronLeft, size: 13.u, color: context.tone.muted),
                  ],
                ),
              ),
        ],
        AppCard(
          onTap: () => context.push('/ask'),
          child: Row(
            children: [
              FeatureArt(Ic.phone, size: 12),
              SizedBox(width: 6.u),
              Expanded(child: Heading(context.l.personalQuestion, size: 10)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Lessons quote their evidence and state what it says, nothing more.
class FiqhLessonScreen extends ConsumerWidget {
  const FiqhLessonScreen({required this.index, super.key});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(contentProvider).fiqh[index];
    return AppScreen(
      title: l['lesson'] as String,
      rafiq: false,
      footer: AppButton(
        context.l.testTitle,
        onTap: () => context.push('/test/quiz?topic=${Uri.encodeComponent(context.l.quizTopicFiqh)}'),
      ),
      children: [
        AyahCard(
          surah: l['s'] as int,
          ayah: l['a'] as int,
          from: (l['i'] as int?) ?? 0,
          until: l['j'] as int?,
          size: 13,
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Heading(l['listTitle'] as String),
              for (final item in (l['list'] as List).cast<String>())
                Padding(
                  padding: EdgeInsets.only(top: 2.u),
                  child: Body(item, size: 10),
                ),
            ],
          ),
        ),
        // The lesson in full: each part with its steps and its evidence.
        for (final part in (l['parts'] as List? ?? const []).cast<Json>())
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(part['h'] as String),
                for (final item in (part['items'] as List).cast<String>())
                  Padding(
                    padding: EdgeInsets.only(top: 3.u),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: EdgeInsetsDirectional.only(top: 5.u, end: 5.u),
                          child: Icon(Ic.circle, size: 5.u, color: context.tone.pine),
                        ),
                        Expanded(child: Body(item, size: 10)),
                      ],
                    ),
                  ),
                SizedBox(height: 4.u),
                Muted(part['src'] as String, size: 8.5),
              ],
            ),
          ),
        InfoCard(color: context.tone.amberLight, child: Body(l['note'] as String, size: 9.8)),
      ],
    );
  }
}

class NamesScreen extends ConsumerWidget {
  const NamesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(contentProvider).names;
    final today = Reminders.nameIndexFor(DateTime.now(), names.length);
    return AppScreen(
      title: context.l.namesTitle,
      children: [
        const HadithCard('names', size: 11.5),
        Muted(context.l.namesListNote, size: 9.2, center: true),
        const DayFactCard(DayFactKind.names),
        AppCard(
          onTap: () => context.push('/names/$today'),
          child: Row(
            children: [
              Expanded(child: Muted(context.l.todayName, size: 10)),
              Heading(names[today]['name'] as String, size: 13),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6.u,
          crossAxisSpacing: 6.u,
          childAspectRatio: 1.6,
          children: [
            for (final (i, n) in names.indexed)
              AppCard(
                onTap: () => context.push('/names/$i'),
                padding: EdgeInsets.zero,
                child: Center(
                  child: Text(
                    n['name'] as String,
                    style: TextStyle(
                      fontFamily: AppFonts.naskh,
                      fontSize: 13.u,
                      fontWeight: i == today ? FontWeight.w700 : FontWeight.w400,
                      color: i == today ? context.tone.amber : context.tone.pine,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A promise about a name appears only when a text supports it.
class NameScreen extends ConsumerWidget {
  const NameScreen({required this.index, super.key});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(contentProvider).names;
    final n = names[index];
    final hadith = n['hadith'] as String?;
    return AppScreen(
      title: n['name'] as String,
      footer: index < names.length - 1
          ? AppButton(
              context.l.nextName,
              tone: ButtonTone.soft,
              onTap: () => context.pushReplacement('/names/${index + 1}'),
            )
          : null,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.meaningLabel), Body(n['meaning'] as String)],
          ),
        ),
        if (n['s'] case final int s) AyahCard(surah: s, ayah: n['a'] as int, size: 13),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Heading(context.l.teachesMe), Body(n['learn'] as String)],
          ),
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.callByIt),
              if (hadith != null) ...[
                HadithCard(hadith, size: 11.5, boxed: false),
                SizedBox(height: 3.u),
                Muted(context.l.greatNameSaying, size: 9.6),
              ] else
                Muted(context.l.noSpecialText, size: 10),
            ],
          ),
        ),
      ],
    );
  }
}
