import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/ui/ui.dart';

enum JuzState { free, taken, done, mine, mineDone }

class Circle {
  Circle.fromJson(Map<String, dynamic> j)
    : id = j['id'] as String,
      memorial = j['kind'] == 'memorial',
      title = j['title'] as String,
      honoree = j['honoree'] as String?,
      code = j['code'] as String,
      round = j['round'] as int,
      challenge = j['challenge'] as String?,
      owner = j['owner'] as bool,
      members = j['members'] as int,
      juz = [for (final s in (j['juz'] as List).cast<String>()) JuzState.values.byName(s)];

  final String id;
  final bool memorial;
  final String title;
  final String? honoree;
  final String code;
  final int round;
  final String? challenge;
  final bool owner;
  final int members;
  final List<JuzState> juz;

  int get read => juz.where((s) => s == JuzState.done || s == JuzState.mineDone).length;
}

/// Null when the user has no account, so screens can explain why.
final circlesProvider = FutureProvider<List<Circle>?>((ref) async {
  final res = await ref.read(accountServiceProvider).callFunction('circles', {'action': 'list'});
  if (res == null) return null;
  return [for (final c in (res['circles'] as List? ?? const []).cast<Map<String, dynamic>>()) Circle.fromJson(c)];
});

const challengeKeys = ['mulk', 'duha', 'fajr', 'adhkar', 'sadaqa', 'qiyam', 'silatRahim'];

String challengeLabel(BuildContext context, String key) => switch (key) {
  'kahf' => context.l.chKahf,
  'mulk' => context.l.chMulk,
  'duha' => context.l.chDuha,
  'fajr' => context.l.chFajr,
  'adhkar' => context.l.chAdhkar,
  'sadaqa' => context.l.chSadaqa,
  'qiyam' => context.l.chQiyam,
  _ => context.l.chSilatRahim,
};

/// Memorial khatmas and friend circles in one list. [memorial] picks which
/// kind the create button makes first.
class CirclesScreen extends ConsumerWidget {
  const CirclesScreen({this.memorial = false, super.key});

  final bool memorial;

  Future<void> _create(BuildContext context, WidgetRef ref, bool forMemorial) async {
    final title = TextEditingController();
    final honoree = TextEditingController();
    final ok = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(forMemorial ? context.l.memorialNew : context.l.circleNew),
          SizedBox(height: 6.u),
          if (forMemorial) ...[
            TextField(
              controller: honoree,
              maxLength: 60,
              decoration: InputDecoration(hintText: context.l.memorialHonoree),
            ),
            SizedBox(height: 4.u),
          ],
          TextField(
            controller: title,
            maxLength: 60,
            decoration: InputDecoration(
              hintText: forMemorial ? context.l.memorialTitleHint : context.l.circleTitleHint,
            ),
          ),
          SizedBox(height: 6.u),
          AppButton(context.l.create, onTap: () => Navigator.pop(context, true)),
        ],
      ),
    );
    final name = title.text.trim().isEmpty ? honoree.text.trim() : title.text.trim();
    final who = honoree.text.trim();
    title.dispose();
    honoree.dispose();
    if (ok != true || name.isEmpty) return;
    final res = await ref.read(accountServiceProvider).callFunction('circles', {
      'action': 'create',
      'kind': forMemorial ? 'memorial' : 'sohba',
      'title': name,
      'honoree': who,
    });
    if (!context.mounted) return;
    if (res == null || res['id'] == null) {
      showNote(context, context.l.needAccount);
      return;
    }
    ref.invalidate(circlesProvider);
    context.push('/circles/${res['id']}');
  }

  Future<void> _join(BuildContext context, WidgetRef ref) async {
    final code = TextEditingController();
    final ok = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.circleJoin),
          SizedBox(height: 6.u),
          TextField(
            controller: code,
            textCapitalization: TextCapitalization.characters,
            maxLength: 8,
            decoration: InputDecoration(hintText: context.l.inviteCode),
          ),
          AppButton(context.l.joinKhatma, onTap: () => Navigator.pop(context, true)),
        ],
      ),
    );
    final value = code.text.trim();
    code.dispose();
    if (ok != true || value.isEmpty) return;
    final res = await ref.read(accountServiceProvider).callFunction('circles', {'action': 'join', 'code': value});
    if (!context.mounted) return;
    if (res == null) {
      showNote(context, context.l.needAccount);
    } else if (res['id'] == null) {
      showNote(context, res['error'] == 'full' ? context.l.circleFull : context.l.circleNotFound);
    } else {
      ref.invalidate(circlesProvider);
      context.push('/circles/${res['id']}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final circles = ref.watch(circlesProvider);
    final list = circles.valueOrNull ?? const <Circle>[];
    Widget section(String label, bool kind) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(label),
        for (final c in list.where((c) => c.memorial == kind))
          AppCard(
            onTap: () => context.push('/circles/${c.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(c.title, size: 11),
                Muted(context.l.circleProgress(toArabicDigits(c.read), toArabicDigits(c.members)), size: 9),
                SizedBox(height: 3.u),
                ProgressBar(c.read / 30, height: 4),
              ],
            ),
          ),
        AppButton(
          kind ? context.l.memorialNew : context.l.circleNew,
          tone: ButtonTone.soft,
          onTap: () => _create(context, ref, kind),
        ),
      ],
    );
    return AppScreen(
      title: memorial ? context.l.memorialTitle : context.l.circlesTitle,
      children: [
        Muted(memorial ? context.l.memorialIntro : context.l.circlesIntro, size: 10),
        if (circles.isLoading) const VerseLoader(),
        if (circles.hasValue && circles.valueOrNull == null)
          InfoCard(color: context.tone.amberLight, child: Body(context.l.circlesNeedAccount, size: 10)),
        if (circles.hasError) ...[
          EmptyNote(context.l.needsInternet, icon: Ic.triangleAlert),
          AppButton(context.l.retry, tone: ButtonTone.soft, onTap: () => ref.invalidate(circlesProvider)),
        ],
        if (memorial) section(context.l.memorialTitle, true) else section(context.l.circlesTitle, false),
        if (memorial) section(context.l.circlesTitle, false) else section(context.l.memorialTitle, true),
        AppButton(context.l.circleJoin, tone: ButtonTone.outline, onTap: () => _join(context, ref)),
        Muted(context.l.circlesPrivacy, size: 9, center: true),
      ],
    );
  }
}

/// What the reader just asked for in a circle, shown at once while the
/// server confirms it: juz states by number, and the weekly challenge.
final _circlePending = StateProvider.family<({Map<int, JuzState> juz, String? challenge}), String>(
  (ref, id) => (juz: const {}, challenge: null),
);

class CircleScreen extends ConsumerWidget {
  const CircleScreen({required this.id, super.key});

  final String id;

  Future<void> _act(BuildContext context, WidgetRef ref, String action, int juz) async {
    // The screen may be left before the server answers; the container lives on.
    final container = ProviderScope.containerOf(context, listen: false);
    final pending = container.read(_circlePending(id).notifier);
    final shown = switch (action) {
      'claim' => JuzState.mine,
      'done' => JuzState.mineDone,
      _ => JuzState.free,
    };
    pending.update((p) => (juz: {...p.juz, juz: shown}, challenge: p.challenge));
    final res = await container.read(accountServiceProvider).callFunction('circles', {
      'action': action,
      'circle': id,
      'juz': juz,
    });
    if (context.mounted && (res == null || res['ok'] != true)) showNote(context, context.l.circleTryAgain);
    container.invalidate(circlesProvider);
    await container.read(circlesProvider.future).catchError((Object _) => <Circle>[]);
    pending.update((p) => (juz: {...p.juz}..remove(juz), challenge: p.challenge));
  }

  Future<void> _tap(BuildContext context, WidgetRef ref, Circle c, JuzState state, int juz) async {
    switch (state) {
      case JuzState.free:
        await _act(context, ref, 'claim', juz);
      case JuzState.mine:
        final choice = await showAppSheet<String>(
          context,
          (context) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.juzN(toArabicDigits(juz))),
              SizedBox(height: 6.u),
              AppButton(context.l.juzRead, onTap: () => Navigator.pop(context, 'read')),
              AppButton(context.l.juzMarkDone, tone: ButtonTone.soft, onTap: () => Navigator.pop(context, 'done')),
              AppButton(context.l.juzRelease, tone: ButtonTone.text, onTap: () => Navigator.pop(context, 'release')),
            ],
          ),
        );
        if (!context.mounted || choice == null) return;
        if (choice == 'read') {
          final start = ref.read(contentProvider).quran.juzStart(juz);
          context.push('/mushaf?surah=${start.surah}&ayah=${start.ayah}&visit=1');
        } else {
          await _act(context, ref, choice, juz);
        }
      case _:
        return;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final circles = ref.watch(circlesProvider);
    final c = circles.valueOrNull?.where((c) => c.id == id).firstOrNull;
    final pending = ref.watch(_circlePending(id));
    if (c == null) {
      return AppScreen(
        title: context.l.circlesTitle,
        children: [
          if (circles.isLoading && !circles.hasValue) const VerseLoader(),
          if (circles.hasError) ...[
            EmptyNote(context.l.needsInternet, icon: Ic.triangleAlert),
            AppButton(context.l.retry, tone: ButtonTone.soft, onTap: () => ref.invalidate(circlesProvider)),
          ],
          if (circles.hasValue && !circles.hasError)
            EmptyNote(circles.value == null ? context.l.needAccount : context.l.circleNotFound),
        ],
      );
    }
    final colors = {
      JuzState.free: (surfaceOf(context), inkOf(context)),
      JuzState.taken: (context.tone.sand, context.tone.sandText),
      JuzState.done: (context.tone.sage, context.tone.pine),
      JuzState.mine: (context.tone.amberLight, context.tone.amber),
      JuzState.mineDone: (context.tone.pine, Colors.white),
    };
    return AppScreen(
      title: c.title,
      trailing: BarIcon(
        Ic.share2,
        label: context.l.circleInvite,
        onTap: () => ref
            .read(externalServiceProvider)
            .share(
              c.memorial ? context.l.memorialInviteText(c.title, c.code) : context.l.circleInviteText(c.title, c.code),
            ),
      ),
      children: [
        if (c.memorial) ...[
          if (c.honoree case final h? when h.isNotEmpty) Heading(context.l.memorialFor(h), center: true),
          const HadithCard('janaza', size: 10.5),
        ],
        ArchCard(
          child: Column(
            children: [
              Text(
                context.l.circleRound(toArabicDigits(c.round)),
                style: TextStyle(fontSize: 9.5.u, color: const Color(0xCCFFFFFF)),
              ),
              Text(
                context.l.juzDone(c.read),
                style: TextStyle(fontSize: 17.u, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              SizedBox(height: 4.u),
              ProgressBar(c.read / 30, height: 5),
              SizedBox(height: 3.u),
              Text(
                context.l.circleMembers(toArabicDigits(c.members), c.code),
                style: TextStyle(fontSize: 9.u, color: const Color(0xCCFFFFFF)),
              ),
            ],
          ),
        ),
        Muted(context.l.circleTapHint, size: 9.4, center: true),
        GridView.count(
          crossAxisCount: 6,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4.u,
          crossAxisSpacing: 4.u,
          children: [
            for (var j = 1; j <= 30; j++)
              Pressable(
                onTap: () => _tap(context, ref, c, pending.juz[j] ?? c.juz[j - 1], j),
                semanticLabel: context.l.juzN(toArabicDigits(j)),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8.u),
                    color: colors[pending.juz[j] ?? c.juz[j - 1]]!.$1,
                    border: Border.all(
                      color: (pending.juz[j] ?? c.juz[j - 1]) == JuzState.mine ? context.tone.amber : context.tone.line,
                    ),
                  ),
                  child: Text(
                    toArabicDigits(j),
                    style: TextStyle(fontSize: 10.u, color: colors[pending.juz[j] ?? c.juz[j - 1]]!.$2),
                  ),
                ),
              ),
          ],
        ),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          alignment: WrapAlignment.center,
          children: [
            for (final (state, label) in [
              (JuzState.free, context.l.juzFree),
              (JuzState.taken, context.l.juzTaken),
              (JuzState.mine, context.l.juzMine),
              (JuzState.done, context.l.juzReadDone),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8.u,
                    height: 8.u,
                    decoration: BoxDecoration(
                      color: colors[state]!.$1,
                      border: Border.all(color: context.tone.line),
                      borderRadius: BorderRadius.circular(2.u),
                    ),
                  ),
                  SizedBox(width: 3.u),
                  Muted(label, size: 8.6),
                ],
              ),
          ],
        ),
        if (!c.memorial) ...[
          SectionLabel(context.l.weeklyChallenge),
          if (pending.challenge ?? c.challenge case final ch?)
            InfoCard(color: context.tone.sage, child: Heading(challengeLabel(context, ch), size: 11))
          else
            Muted(c.owner ? context.l.challengePick : context.l.challengeNone, size: 9.6),
          if (c.owner)
            Wrap(
              spacing: 4.u,
              runSpacing: 6.u,
              children: [
                for (final k in challengeKeys)
                  Pill(
                    challengeLabel(context, k),
                    selected: (pending.challenge ?? c.challenge) == k,
                    onTap: () async {
                      final container = ProviderScope.containerOf(context, listen: false);
                      final shown = container.read(_circlePending(id).notifier)
                        ..update((p) => (juz: p.juz, challenge: k));
                      await container.read(accountServiceProvider).callFunction('circles', {
                        'action': 'challenge',
                        'circle': id,
                        'challenge': k,
                      });
                      container.invalidate(circlesProvider);
                      await container.read(circlesProvider.future).catchError((Object _) => <Circle>[]);
                      shown.update((p) => (juz: p.juz, challenge: null));
                    },
                  ),
              ],
            ),
        ],
        AppButton(
          context.l.circleLeave,
          tone: ButtonTone.text,
          onTap: () {
            // Leave the screen at once; the server catches up behind it.
            final container = ProviderScope.containerOf(context, listen: false);
            context.pop();
            unawaited(
              container
                  .read(accountServiceProvider)
                  .callFunction('circles', {'action': 'leave', 'circle': id})
                  .whenComplete(() => container.invalidate(circlesProvider)),
            );
          },
        ),
      ],
    );
  }
}
