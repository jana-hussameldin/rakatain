import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/answers.dart';
import 'package:rakatain/core/content/search.dart';
import 'package:rakatain/core/domain/rafiq_intents.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/rafiq/rafiq_screen.dart';
import 'package:rakatain/features/worship/content_search.dart';

/// Approved dua requests, fetched once while the screen is open
/// rather than again on every rebuild.
final _duaRequestsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.read(accountServiceProvider).select('dua_requests', where: {'status': 'approved'}),
);

/// Screen 33.
class AskScreen extends ConsumerWidget {
  const AskScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final external = ref.read(externalServiceProvider);
    return AppScreen(
      title: context.l.askTitle,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(context.l.iftaName),
              Muted(context.l.iftaNumbers, size: 10),
              SizedBox(height: 5.u),
              Row(
                children: [
                  Expanded(
                    child: AppButton(context.l.call107, icon: Ic.phone, onTap: () => external.call('107')),
                  ),
                  SizedBox(width: 5.u),
                  Expanded(
                    child: AppButton(
                      context.l.officialSite,
                      tone: ButtonTone.outline,
                      onTap: () => external.open('https://www.dar-alifta.org'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppButton(context.l.askSearchTitle, tone: ButtonTone.soft, onTap: () => context.push('/ask/sheikh')),
        InfoCard(color: context.tone.amberLight, child: Body(context.l.notFatwaNote, size: 9.8)),
      ],
    );
  }
}

/// Answers a religious question from what the app holds and has reviewed:
/// verses by topic, sound hadith, duas and adhkar. Anything it cannot answer
/// goes to the official fatwa bodies, by phone or by searching their sites.
class AskSheikhScreen extends ConsumerStatefulWidget {
  const AskSheikhScreen({super.key});

  @override
  ConsumerState<AskSheikhScreen> createState() => _AskSheikhScreenState();
}

class _AskSheikhScreenState extends ConsumerState<AskSheikhScreen> {
  final _text = TextEditingController();
  String _asked = '';
  LocalAnswer? _answer;
  SearchResult? _found;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _search([String? corrected]) async {
    final query = (corrected ?? _text.text).trim();
    if (query.length < 3) return;
    if (corrected != null) _text.text = corrected;
    FocusScope.of(context).unfocus();
    final answer = (await ref.read(localAnswererProvider.future)).answer(query);
    if (!mounted) return;
    setState(() {
      _asked = query;
      _answer = answer.isEmpty ? null : answer;
      _found = ref.read(contentSearchProvider).search(query, limit: 6);
    });
  }

  void _searchSite(String site) => ref
      .read(externalServiceProvider)
      .open('https://www.google.com/search?q=${Uri.encodeQueryComponent('site:$site $_asked')}');

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final found = _found;
    final searched = _asked.isNotEmpty;
    final nothing = searched && answer == null && (found == null || found.hits.isEmpty);
    return AppScreen(
      title: context.l.askSearchTitle,
      children: [
        TextField(
          controller: _text,
          maxLines: 3,
          minLines: 1,
          maxLength: 300,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(hintText: context.l.questionHint),
        ),
        AppButton(context.l.askSearchAction, icon: Ic.search, onTap: _search),
        if (answer != null) ...[
          SectionLabel(context.l.askFromQuran),
          for (final (surah, from, to) in answer.verses)
            AyahCard(surah: surah, ayah: from, to: to == from ? null : to, size: 12),
          for (final id in answer.hadith) HadithCard(id, size: 11),
          for (final (route, label) in answer.go)
            AppButton(label, tone: ButtonTone.soft, onTap: () => context.push(route)),
        ],
        if (found != null && (found.hits.isNotEmpty || found.suggestion != null)) ...[
          SectionLabel(context.l.askFromDuas),
          SearchResultsView(
            result: found,
            query: _asked,
            limit: 6,
            onSituation: (_) => context.push('/duas'),
            onSuggestion: _search,
          ),
        ],
        if (nothing) InfoCard(child: Body(context.l.askNothing, size: 10)),
        if (searched) ...[
          SectionLabel(context.l.askOfficial),
          if (_asked.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    context.l.askSearchIfta,
                    tone: ButtonTone.outline,
                    onTap: () => _searchSite('dar-alifta.org'),
                  ),
                ),
                SizedBox(width: 5.u),
                Expanded(
                  child: AppButton(
                    context.l.askSearchAzhar,
                    tone: ButtonTone.outline,
                    onTap: () => _searchSite('azhar.eg'),
                  ),
                ),
              ],
            ),
        ],
        const _FatwaContacts(),
        InfoCard(color: context.tone.amberLight, child: Body(context.l.notFatwaNote, size: 9.8)),
      ],
    );
  }
}

/// Phone lines of the two official fatwa bodies in Egypt, as they publish them.
class _FatwaContacts extends ConsumerWidget {
  const _FatwaContacts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final external = ref.read(externalServiceProvider);
    Widget body(String name, String hours, String number, String abroad) => AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(name, size: 11),
          Muted(hours, size: 9.5),
          SizedBox(height: 5.u),
          AppButton(context.l.callNumber(number), icon: Ic.phone, onTap: () => external.call(number)),
          Muted(context.l.callAbroad(abroad), size: 9.5, center: true),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        body(context.l.iftaName, context.l.iftaHours, '107', '0020225970400'),
        SizedBox(height: 6.u),
        body(context.l.azharFatwaName, context.l.azharFatwaHours, '19906', '0020219906'),
      ],
    );
  }
}

class QuestionBankScreen extends ConsumerStatefulWidget {
  const QuestionBankScreen({this.topic, super.key});

  final String? topic;

  @override
  ConsumerState<QuestionBankScreen> createState() => _QuestionBankScreenState();
}

class _QuestionBankScreenState extends ConsumerState<QuestionBankScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.questionBank,
      children: [
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.searchQuestions),
        ),
        FutureBuilder(
          future: ref
              .read(accountServiceProvider)
              .select('published_answers', where: {if (widget.topic != null) 'topic': widget.topic}, limit: 80),
          builder: (context, snap) {
            final q = _search.text.trim();
            final rows = (snap.data ?? const [])
                .where((r) => q.isEmpty || (r['question'] as String).contains(q))
                .toList();
            if (rows.isEmpty) return EmptyNote(context.l.bankEmpty, icon: Ic.library);
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(r['question'] as String),
                          Body(r['answer'] as String, size: 10),
                          Muted(r['source'] as String? ?? ''),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        Muted(context.l.bankRule, center: true),
        AppButton(context.l.askSearchTitle, tone: ButtonTone.soft, onTap: () => context.push('/ask/sheikh')),
      ],
    );
  }
}

class YouthScreen extends StatelessWidget {
  const YouthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final questions = [context.l.y1, context.l.y2, context.l.y3, context.l.y4];
    return AppScreen(
      title: context.l.youthQuestions,
      children: [
        Heading(context.l.youthIntro, size: 12),
        for (final q in questions) AppCard(onTap: () => context.push('/ask/sheikh'), child: Heading(q, size: 10.5)),
        Muted(context.l.youthNote),
        AppButton(context.l.askSearchTitle, onTap: () => context.push('/ask/sheikh')),
        AppButton(context.l.youthSupport, tone: ButtonTone.text, onTap: () => context.push('/support')),
      ],
    );
  }
}

/// Requests are moderated on the server before anyone sees them.
class PrayForMeScreen extends ConsumerStatefulWidget {
  const PrayForMeScreen({super.key});

  @override
  ConsumerState<PrayForMeScreen> createState() => _PrayForMeScreenState();
}

class _PrayForMeScreenState extends ConsumerState<PrayForMeScreen> {
  final Set<String> _prayed = {};

  Future<void> _request() async {
    final controller = TextEditingController();
    final text = await showAppSheet<String>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.anonRequest),
          SizedBox(height: 6.u),
          TextField(
            controller: controller,
            maxLines: 2,
            maxLength: 120,
            decoration: InputDecoration(hintText: context.l.anonRequestHint),
          ),
          AppButton(context.l.sendForReview, onTap: () => Navigator.pop(context, controller.text.trim())),
        ],
      ),
    );
    controller.dispose();
    if (text == null || text.isEmpty) return;
    await ref.read(accountServiceProvider).callFunction('submit-content', {
      'kind': 'dua_request',
      'body': scrubPersonalData(text),
    });
    if (mounted) showNote(context, context.l.sentForReview);
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.pleaseMakeDua,
      footer: AppButton(context.l.anonRequest, tone: ButtonTone.soft, onTap: _request),
      children: [
        const HadithCard('ghayb', size: 11.5),
        FutureBuilder(
          future: ref.watch(_duaRequestsProvider.future),
          builder: (context, snap) {
            final rows = snap.data ?? const [];
            if (rows.isEmpty) return EmptyNote(context.l.duaRequestsEmpty, icon: Ic.heartHandshake);
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: EdgeInsets.only(bottom: 5.u),
                    child: AppCard(
                      child: Row(
                        children: [
                          Expanded(child: Body(r['body'] as String, size: 10)),
                          Pill(
                            _prayed.contains(r['id']) ? context.l.prayedForIt : context.l.prayForIt,
                            selected: _prayed.contains(r['id']),
                            onTap: () async {
                              if (!_prayed.add(r['id'] as String)) return;
                              setState(() {});
                              await ref.read(accountServiceProvider).callFunction('dua-amen', {'id': r['id']});
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        Muted(context.l.duaRequestRule, center: true),
      ],
    );
  }
}

/// Screen 36.
class AddInfoScreen extends ConsumerStatefulWidget {
  const AddInfoScreen({super.key});

  @override
  ConsumerState<AddInfoScreen> createState() => _AddInfoScreenState();
}

class _AddInfoScreenState extends ConsumerState<AddInfoScreen> {
  final _info = TextEditingController();
  final _source = TextEditingController();

  @override
  void dispose() {
    _info.dispose();
    _source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _info.text.trim().length >= 10 && _source.text.trim().length >= 3;
    final stages = [context.l.stSent, context.l.stReview, context.l.stApproved, context.l.stAll];
    return AppScreen(
      title: context.l.addInfo,
      rafiq: false,
      footer: AppButton(
        context.l.sendForReview,
        onTap: ready
            ? () async {
                await ref.read(accountServiceProvider).callFunction('submit-content', {
                  'kind': 'info',
                  'body': scrubPersonalData(_info.text.trim()),
                  'source': _source.text.trim(),
                });
                if (context.mounted) {
                  showNote(context, context.l.sentForReview);
                  context.pop();
                }
              }
            : null,
      ),
      children: [
        SectionLabel(context.l.infoLabel),
        TextField(
          controller: _info,
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.infoHint),
        ),
        SectionLabel(context.l.sourceRequired),
        TextField(
          controller: _source,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.sourceHint),
        ),
        SectionLabel(context.l.infoJourney),
        Row(children: [for (final s in stages) Expanded(child: Muted(s, size: 8.6, center: true))]),
        Muted(context.l.infoLimit, center: true),
      ],
    );
  }
}

/// Screen 37. Claims are made through a server function that locks the row, so
/// two members can never hold the same juz.
class FamilyKhatmaScreen extends ConsumerStatefulWidget {
  const FamilyKhatmaScreen({super.key});

  @override
  ConsumerState<FamilyKhatmaScreen> createState() => _FamilyKhatmaScreenState();
}

class _FamilyKhatmaScreenState extends ConsumerState<FamilyKhatmaScreen> {
  int _version = 0;

  /// Asked once per change, not on every rebuild of the screen.
  late Future<List<Map<String, dynamic>>> _claims = ref.read(accountServiceProvider).select('juz_claims');

  void _reload() {
    _version++;
    _claims = ref.read(accountServiceProvider).select('juz_claims');
  }

  /// Juz the reader just took, shown as taken while the server confirms.
  final _claiming = <int>{};

  /// The last list the server gave, kept on screen while it is asked again.
  List<Map<String, dynamic>>? _last;

  Future<void> _claim(int juz) async {
    setState(() => _claiming.add(juz));
    final res = await ref.read(accountServiceProvider).callFunction('family-khatma', {'action': 'claim', 'juz': juz});
    if (!mounted) return;
    if (res == null) showNote(context, context.l.needAccount);
    setState(() {
      _claiming.remove(juz);
      _reload();
    });
  }

  Future<void> _createOrJoin() async {
    final code = TextEditingController();
    final join = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(context.l.createKhatma, onTap: () => Navigator.pop(context, false)),
          SizedBox(height: 6.u),
          TextField(
            controller: code,
            decoration: InputDecoration(hintText: context.l.inviteCode),
          ),
          SizedBox(height: 4.u),
          AppButton(context.l.joinKhatma, tone: ButtonTone.soft, onTap: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (join != null) {
      final res = await ref
          .read(accountServiceProvider)
          .callFunction('family-khatma', join ? {'action': 'join', 'code': code.text.trim()} : {'action': 'create'});
      if (mounted && res == null) showNote(context, context.l.needAccount);
      if (mounted) setState(_reload);
    }
    code.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      title: context.l.familyKhatma,
      children: [
        FutureBuilder(
          key: ValueKey(_version),
          future: _claims,
          builder: (context, snap) {
            if (snap.data != null) _last = snap.data;
            if (_last == null && snap.connectionState != ConnectionState.done) return const VerseLoader();
            final claims = {
              for (final j in _claiming) j: const <String, dynamic>{'done': false},
              for (final c in _last ?? const <Map<String, dynamic>>[]) c['juz'] as int: c,
            };
            if (claims.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EmptyNote(context.l.khatmaFamilyEmpty, icon: Ic.usersRound),
                  AppButton(context.l.startOrJoin, onTap: _createOrJoin),
                ],
              );
            }
            final done = claims.values.where((c) => c['done'] == true).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.juzDone(done), center: true),
                SizedBox(height: 4.u),
                ProgressBar(done / 30),
                SizedBox(height: 6.u),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4.u,
                  crossAxisSpacing: 4.u,
                  children: [
                    for (var j = 1; j <= 30; j++)
                      Pressable(
                        onTap: claims[j] == null ? () => _claim(j) : null,
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8.u),
                            color: claims[j]?['done'] == true
                                ? context.tone.pineLight
                                : (claims[j] != null ? context.tone.amberLight : surfaceOf(context)),
                            border: Border.all(color: context.tone.line),
                          ),
                          child: Text(
                            '$j',
                            style: TextStyle(
                              fontSize: 10.u,
                              color: claims[j]?['done'] == true
                                  ? Colors.white
                                  : (claims[j] != null ? context.tone.ink : inkOf(context)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        Muted(context.l.khatmaFamilyNote, center: true),
      ],
    );
  }
}

/// Screen 39. Reading other apps' usage needs a platform permission that Apple
/// and Google must approve first, so this explains the state truthfully.
class YourTimeScreen extends ConsumerWidget {
  const YourTimeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppScreen(
      title: context.l.yourTimeTitle,
      children: [
        Body(context.l.timeBody),
        InfoCard(color: context.tone.amberLight, child: Body(context.l.timePending, size: 10)),
        const AyahCard(surah: 94, ayah: 5, size: 13),
        AppButton(context.l.openQuranInstead, onTap: () => context.go('/quran')),
      ],
    );
  }
}
