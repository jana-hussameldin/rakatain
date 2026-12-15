import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/domain/plan_engine.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Screens 6 and 7: the short core questions, ending with the first plan.
class IntakeScreen extends ConsumerStatefulWidget {
  const IntakeScreen({this.single = false, this.edit = false, super.key});

  final bool single;

  /// Opened to change the plan: earlier answers are filled in and the
  /// encouragement after the first question is not shown again.
  final bool edit;

  @override
  ConsumerState<IntakeScreen> createState() => _IntakeScreenState();
}

class _IntakeScreenState extends ConsumerState<IntakeScreen> {
  int _step = 0;
  String? _prayer;
  String? _goal;
  int? _minutes;
  String? _slot;

  /// The slot question comes from the longer sign-up set, where the plan reads it.
  static const _slotPart = 'signup';
  static const _slotIndex = 5;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final store = ref.read(storeProvider);
    final core = await store.answers('core');
    final signup = await store.answers(_slotPart);
    if (!mounted) return;
    setState(() {
      _prayer = core[0];
      _goal = core[1];
      _minutes = int.tryParse(core[2] ?? '');
      _slot = signup[_slotIndex];
    });
  }

  Future<void> _skip() async => _advance();

  Future<void> _advance() async {
    final store = ref.read(storeProvider);
    if (_step == 0) {
      if (_prayer != null) await store.saveAnswer('core', 0, _prayer!);
      setState(() => _step = _prayer == null || widget.edit ? 2 : 1);
    } else if (_step == 1) {
      setState(() => _step = 2);
    } else {
      if (_goal != null) await store.saveAnswer('core', 1, _goal!);
      if (_minutes != null) await store.saveAnswer('core', 2, '$_minutes');
      if (_slot != null) await store.saveAnswer(_slotPart, _slotIndex, _slot!);
      await store.setSetting('next_intake_at', null);
      // The longer sign-up questions are no longer asked; these answers are enough.
      await store.setFlag('flow_signup', true);
      if (!mounted) return;
      context.pushReplacement(widget.single ? '/home' : '/plan');
    }
  }

  @override
  Widget build(BuildContext context) {
    final intake = ref.watch(contentProvider).intake;
    return AnimatedSwitcher(
      duration: Motion.medium,
      switchInCurve: Motion.swapIn,
      switchOutCurve: Motion.swapOut,
      child: KeyedSubtree(
        key: ValueKey(_step),
        child: switch (_step) {
          0 => _prayerStep(intake['prayer'] as Json),
          1 => _replyStep((intake['prayer'] as Json)['replies'] as Json),
          _ => _goalStep(intake['goal'] as Json, intake['minutes'] as Json),
        },
      ),
    );
  }

  Widget _prayerStep(Json q) => AppScreen(
    rafiq: false,
    footer: _footer(_prayer != null),
    children: [
      Muted(context.l.stepOf(1, 2)),
      Heading(q['q'] as String, size: 15),
      Muted(q['hint'] as String, size: 10),
      for (final o in (q['options'] as List).cast<String>())
        OptionTile(o, selected: _prayer == o, onTap: () => setState(() => _prayer = o)),
    ],
  );

  Widget _replyStep(Json replies) {
    final lines = ((replies[_prayer] as List?) ?? const []).cast<String>();
    return AppScreen(
      rafiq: false,
      scroll: false,
      footer: AppButton(context.l.keepGoing, onTap: _advance),
      children: [
        const Spacer(),
        Center(child: FeatureArt(Ic.heartHandshake, size: 30, breathe: true)),
        SizedBox(height: 10.u),
        if (lines.isNotEmpty) Reveal(child: Heading(lines.first, size: 15, center: true)),
        SizedBox(height: 8.u),
        if (lines.length > 1) Reveal(index: 2, child: Muted(lines[1], size: 11, center: true)),
        const Spacer(),
      ],
    );
  }

  Widget _goalStep(Json goal, Json minutes) => AppScreen(
    rafiq: false,
    footer: _footer(_goal != null && _minutes != null),
    children: [
      Muted(context.l.stepOf(2, 2)),
      Heading(goal['q'] as String, size: 15),
      Wrap(
        spacing: 6.u,
        runSpacing: 6.u,
        children: [
          for (final o in (goal['options'] as List).cast<String>())
            Pill(o, size: 11, selected: _goal == o, onTap: () => setState(() => _goal = o)),
        ],
      ),
      SizedBox(height: 6.u),
      Heading(minutes['q'] as String, size: 13),
      Row(
        children: [
          for (final m in (minutes['options'] as List).cast<int>())
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(end: 5.u),
                child: OptionTile(
                  '$m',
                  selected: _minutes == m,
                  trailing: const SizedBox.shrink(),
                  onTap: () => setState(() => _minutes = m),
                ),
              ),
            ),
        ],
      ),
      Muted(minutes['hint'] as String, size: 10),
      if (_slotQuestion() case final slot?) ...[
        SizedBox(height: 6.u),
        Heading(slot.text, size: 13),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          children: [
            for (final o in slot.options)
              Pill(o, size: 11, selected: _slot == o, onTap: () => setState(() => _slot = o)),
          ],
        ),
      ],
    ],
  );

  FlowQuestion? _slotQuestion() {
    final questions = ref.read(contentProvider).parts[_slotPart]?.questions;
    return questions != null && questions.length > _slotIndex ? questions[_slotIndex] : null;
  }

  Widget _footer(bool enabled) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppButton(context.l.next, onTap: enabled ? _advance : null),
      AppButton(context.l.skip, tone: ButtonTone.text, onTap: _skip),
    ],
  );
}

final firstPlanProvider = storeQuery<FirstPlan>((store, ref) async {
  final core = await store.answers('core');
  final signup = await store.answers('signup');
  final intake = ref.read(contentProvider).intake;
  int? indexOf(String section, String? answer) {
    final i = ((intake[section] as Json)['options'] as List).indexOf(answer);
    return i < 0 ? null : i;
  }

  return FirstPlan.fromAnswers(
    prayerIndex: indexOf('prayer', core[0]),
    goalIndex: indexOf('goal', core[1]),
    minutes: int.tryParse(core[2] ?? ''),
    slot: signup[5],
  );
});

/// Screen 8: the plan is built by local rules from the answers.
class FirstPlanScreen extends ConsumerWidget {
  const FirstPlanScreen({super.key});

  Future<void> _accept(BuildContext context, WidgetRef ref, FirstPlan plan) async {
    final store = ref.read(storeProvider);
    final l = context.l;
    await store.setSetting('plan_focus', plan.focus.name);
    await store.setSetting('plan_pages', '${plan.dailyPages}');
    if (await store.activeHabit() == null) {
      await store.startHabit(
        title: l.habitMorningAdhkar,
        reference: '/adhkar/morning',
        smallVersion: l.habitMorningSmall,
        reason: l.habitMorningReason,
        reminderMinutes: 7 * 60,
      );
    }
    if (context.mounted)
      context.push(
        plan.focus == PlanFocus.fajr
            ? '/alarm/setup?next=/permissions'
            : '/permissions',
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(firstPlanProvider).valueOrNull ?? FirstPlan.fromAnswers();
    return AppScreen(
      title: context.l.planTitle,
      rafiq: false,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(context.l.planStart, onTap: () => _accept(context, ref, plan)),
          AppButton(
            context.l.planEdit,
            tone: ButtonTone.text,
            onTap: () => context.pushReplacement('/intake?edit=1'),
          ),
        ],
      ),
      children: [
        Muted(context.l.planBuilt, size: 10),
        Reveal(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(plan.focus == PlanFocus.fajr ? context.l.planFocusFajr : context.l.planFocusOne),
                Muted(
                  plan.focus == PlanFocus.fajr ? context.l.planFocusFajrBody : context.l.planFocusOneBody,
                ),
              ],
            ),
          ),
        ),
        Reveal(
          index: 1,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Heading(
                  context.l.planQuran(
                    plan.dailyPages == 1 ? context.l.onePage : context.l.nPages(plan.dailyPages),
                  ),
                ),
                Muted(context.l.planQuranBody),
              ],
            ),
          ),
        ),
        Reveal(
          index: 2,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Heading(context.l.planHabit), Muted(context.l.planHabitBody)],
            ),
          ),
        ),
        Muted(context.l.planChangeNote, center: true),
        const SizedBox.shrink(),
      ],
    );
  }
}
