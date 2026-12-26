import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/content/sharh.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/verse_screens.dart';
import 'package:rakatain/features/quran/quran_common.dart';
import 'package:rakatain/features/quran/quran_index_screens.dart';

/// The reviewed explanations, read from the bundle the first time a hadith is
/// explained and kept for the rest of the session.
final sharhProvider = FutureProvider<SharhIndex>(
  (ref) async => compute(SharhIndex.parse, await rootBundle.loadString('assets/content/sharh.json', cache: false)),
);

/// A hadith explained on a page of its own: the text and its source at the
/// top, then Rafiq's explanation as it is written. Nothing here goes through
/// the chat, so the conversation is left as it was.
class HadithExplainScreen extends ConsumerStatefulWidget {
  const HadithExplainScreen({required this.citation, required this.text, super.key});

  final String citation;
  final String text;

  @override
  ConsumerState<HadithExplainScreen> createState() => _HadithExplainScreenState();
}

class _HadithExplainScreenState extends ConsumerState<HadithExplainScreen> {
  /// The reviewed explanation shipped with the app, when there is one. A
  /// hadith without one is not explained by a model: the reader is sent to
  /// the sources and the scholars instead.
  Sharh? _sharh;
  bool _looked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    try {
      final index = await ref.read(sharhProvider.future);
      _sharh = index.find(widget.text, widget.citation);
    } on Object {
      _sharh = null;
    }
    if (!mounted) return;
    setState(() => _looked = true);
  }

  @override
  Widget build(BuildContext context) => AppScreen(
    title: context.l.explainHadith,
    rafiq: false,
    children: [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '«${widget.text}»',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 13.u, height: 1.9, color: context.tone.ink),
            ),
            SizedBox(height: 4.u),
            Muted(widget.citation, size: 9, center: true),
          ],
        ),
      ),
      if (hadithSourceUrl(widget.citation) case final url?) SourceLink(label: context.l.hadithSourceOpen, url: url),
      if (!_looked)
        const VerseLoader()
      else if (_sharh case final sharh?) ...[
        SectionLabel(context.l.sharhLabel),
        AppCard(child: Body(sharh.explanation, size: 10.5)),
        Muted(context.l.sharhFrom, size: 8.8, center: true),
        SourceLink(label: context.l.sharhOpen, url: sharh.url),
        _shareRow(sharh.explanation),
        Center(
          child: AppButton(
            context.l.reportError,
            tone: ButtonTone.text,
            onTap: () => reportProblem(context, ref, 'sharh:${sharh.id} ${widget.citation}'),
          ),
        ),
      ] else
        ..._unreviewed(),
    ],
  );

  Widget _shareRow(String explanation) => Row(
    children: [
      Expanded(
        child: AppButton(
          context.l.shareHadith,
          icon: Ic.share2,
          tone: ButtonTone.soft,
          onTap: () => shareStory(context, text: widget.text, reference: widget.citation, quran: false),
        ),
      ),
      SizedBox(width: 6.u),
      Expanded(
        child: AppButton(
          context.l.shareWithExplanation,
          onTap: () => ref
              .read(externalServiceProvider)
              .share(
                '«${widget.text}»\n${widget.citation}\n\n${context.l.explanationLabel}:\n$explanation\n\n'
                '${context.l.sharedFromApp}',
              ),
        ),
      ),
    ],
  );

  List<Widget> _unreviewed() => [
    AppCard(child: Body(context.l.explainNoReviewed, size: 10.5)),
    AppButton(
      context.l.rafiqOpenDorar,
      tone: ButtonTone.soft,
      onTap: () => ref
          .read(externalServiceProvider)
          .open('https://dorar.net/hadith/search?q=${Uri.encodeQueryComponent(widget.text)}'),
    ),
    AppButton(context.l.callIfta, tone: ButtonTone.outline, onTap: () => ref.read(externalServiceProvider).call('107')),
  ];
}

/// A verse on a page of its own: the verse, its meaning from al-Muyassar, a
/// reflection on its surah, and its story when it belongs to one. It can be
/// shared alone or with its meaning.
class VerseMeaningScreen extends ConsumerWidget {
  const VerseMeaningScreen({required this.surah, required this.ayah, super.key});

  final int surah;
  final int ayah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l;
    final quran = ref.watch(contentProvider).quran;
    final info = quran.surah(surah);
    final tafsir = ref.watch(tafsirProvider(surah)).valueOrNull?[ayah];
    final facts = ref.watch(surahFactsProvider).valueOrNull?[surah - 1];
    final touch = facts?['touch'] as Map<String, dynamic>?;
    final story = ref.watch(contentProvider).stories.where((s) {
      return (s['refs'] as List).cast<List<dynamic>>().any(
        (r) => r[0] == surah && (r[1] as int) <= ayah && ayah <= (r[2] as int),
      );
    }).firstOrNull;
    final text = forSystemFont(quran.ayah(surah, ayah));
    final reference = context.ayahLabel(surah, ayah);

    return AppScreen(
      title: l.verseMeaningTitle,
      footer: Row(
        children: [
          Expanded(
            child: AppButton(
              l.shareVerse,
              icon: Ic.share2,
              tone: ButtonTone.soft,
              onTap: () => shareStory(context, text: text, reference: reference),
            ),
          ),
          SizedBox(width: 6.u),
          Expanded(
            child: AppButton(
              l.shareWithMeaning,
              onTap: tafsir == null
                  ? null
                  : () => ref
                        .read(externalServiceProvider)
                        .share(
                          '﴿$text﴾\n$reference\n\n${l.meaningLabel}: $tafsir\n(${l.tafsirMuyassar})\n\n${l.sharedFromApp}',
                        ),
            ),
          ),
        ],
      ),
      children: [
        AyahCard(surah: surah, ayah: ayah, size: 14),
        SectionLabel(l.meaningLabel),
        if (tafsir == null)
          const VerseLoader()
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Body(tafsir, size: 10.5),
                SizedBox(height: 3.u),
                Muted(l.tafsirMuyassar, size: 8.8),
              ],
            ),
          ),
        if (touch != null) ...[
          SectionLabel(l.surahTouchTitle),
          AppCard(child: Body(touch['text'] as String, size: 10.5)),
        ],
        if (story != null)
          AppButton(
            l.verseStory(story['title'] as String),
            tone: ButtonTone.soft,
            icon: Ic.bookOpen,
            onTap: () => context.push('/stories/${story['key']}'),
          ),
        AppButton(
          l.surahStoryOf(info.name),
          tone: ButtonTone.outline,
          onTap: () => context.push('/surah-story/$surah'),
        ),
        AppButton(
          l.rafiqAskMore,
          tone: ButtonTone.text,
          onTap: () => context.push('/rafiq?ask=${Uri.encodeComponent(l.askAboutVerse(reference))}'),
        ),
      ],
    );
  }
}
