import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/library_content.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// Words of the verse, or of its slice, exactly as written in the mushaf.
String verseText(QuranData quran, VerseRef v, {bool slice = false}) {
  if (slice && v.hasSlice) return quran.ayah(v.surah, v.ayah).split(' ').sublist(v.from!, v.until).join(' ');
  if (v.to != null) return quran.range(v.surah, v.ayah, v.to!);
  return quran.slice(v.surah, v.ayah, v.from ?? 0, v.until);
}

/// Pick a feeling or a life focus and get verses for it, ready for a bio,
/// a caption or a story.
class VerseForYouScreen extends ConsumerStatefulWidget {
  const VerseForYouScreen({super.key});

  @override
  ConsumerState<VerseForYouScreen> createState() => _VerseForYouScreenState();
}

class _VerseForYouScreenState extends ConsumerState<VerseForYouScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    return LibraryGate(
      title: context.l.verseForYou,
      builder: (library) {
        final (dayTopic, dayVerse) = library.verseOfDay(ref.read(storeProvider).now);
        final topics = library.match(_query);
        final hits = _query.trim().length >= 3 && topics.isEmpty ? quran.search(_query, limit: 12) : const [];
        return [
          Muted(context.l.verseForYouIntro, size: 10),
          TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: context.l.verseSearchHint,
              prefixIcon: Icon(Ic.search, size: 13.u),
            ),
          ),
          if (_query.isEmpty) ...[
            SectionLabel(context.l.verseOfDay),
            AppCard(
              onTap: () => context.push('/verse/${dayTopic.key}/${dayTopic.verses.indexOf(dayVerse)}'),
              child: Column(
                children: [
                  QuranText(verseText(quran, dayVerse, slice: true), size: 13),
                  RefLine(context.ayahLabel(dayVerse.surah, dayVerse.ayah, dayVerse.to)),
                ],
              ),
            ),
            SectionLabel(context.l.verseHowFeel),
          ],
          TileGrid(
            children: [
              for (final (i, t) in topics.indexed)
                Reveal(
                  index: i,
                  child: AppCard(
                    onTap: () => context.push('/verse/${t.key}'),
                    child: Row(
                      children: [
                        FeatureArt(topicIcons[t.icon] ?? Ic.sparkles, size: 12),
                        SizedBox(width: 5.u),
                        Expanded(child: Heading(t.title, size: 10.5)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (hits.isNotEmpty) ...[
            SectionLabel(context.l.verseFromMushaf),
            for (final h in hits)
              AppCard(
                onTap: () => context.push('/ayah/${h.position.surah}/${h.position.ayah}'),
                child: Column(
                  children: [
                    QuranText(h.text, size: 11.5),
                    RefLine(context.ayahLabel(h.position.surah, h.position.ayah)),
                  ],
                ),
              ),
          ],
          if (topics.isEmpty && hits.isEmpty) EmptyNote(context.l.verseNoMatch, icon: Ic.search),
        ];
      },
    );
  }
}

class VerseTopicScreen extends ConsumerWidget {
  const VerseTopicScreen({required this.topic, super.key});

  final String topic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quran = ref.watch(contentProvider).quran;
    final library = ref.watch(libraryProvider).valueOrNull;
    final t = library?.topic(topic);
    return LibraryGate(
      title: t?.title ?? context.l.verseForYou,
      builder: (library) => [
        for (final (i, v) in library.topic(topic).verses.indexed)
          Reveal(
            index: i,
            child: AppCard(
              onTap: () => context.push('/verse/$topic/$i'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  QuranText(verseText(quran, v), size: 12),
                  RefLine(context.ayahLabel(v.surah, v.ayah, v.to)),
                  if (v.note != null) ...[SizedBox(height: 3.u), Muted(v.note!, size: 9.6, center: true)],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One verse, with its meaning and the ways to take it out of the app.
class VerseShareScreen extends ConsumerStatefulWidget {
  const VerseShareScreen({required this.topic, required this.index, super.key});

  final String topic;
  final int index;

  @override
  ConsumerState<VerseShareScreen> createState() => _VerseShareScreenState();
}

class _VerseShareScreenState extends ConsumerState<VerseShareScreen> {
  final _story = GlobalKey();
  bool _busy = false;

  String _withRef(String text, VerseRef v) => '$text\n﴿${context.ayahLabel(v.surah, v.ayah, v.to)}﴾';

  Future<void> _copyBio(String text, VerseRef v) async {
    await Clipboard.setData(ClipboardData(text: forSystemFont(_withRef(text, v))));
    await ref.read(storeProvider).logEvent('verse_bio', ref: v.id);
    if (mounted) showNote(context, context.l.copiedForBio);
  }

  Future<void> _shareImage(VerseRef v) async {
    setState(() => _busy = true);
    try {
      final boundary = _story.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final external = ref.read(externalServiceProvider);
      final path = await external.supportPath('verse_story.png');
      await external.writeBytes(path, bytes.buffer.asUint8List());
      await external.shareFile(path);
      await ref.read(storeProvider).logEvent('verse_story', ref: v.id);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    return LibraryGate(
      title: context.l.verseForYou,
      builder: (library) {
        final topic = library.topic(widget.topic);
        final v = topic.verses[widget.index.clamp(0, topic.verses.length - 1)];
        final short = verseText(quran, v, slice: true);
        final full = verseText(quran, v);
        final meaning = ref.watch(tafsirProvider(v.surah)).valueOrNull?[v.ayah];
        return [
          RepaintBoundary(
            key: _story,
            child: StoryCard(text: short, reference: context.ayahLabel(v.surah, v.ayah, v.to)),
          ),
          if (v.hasSlice) Muted(context.l.sliceNote, size: 9.4, center: true),
          if (v.note != null) InfoCard(color: context.tone.sage, child: Body(v.note!, size: 10.4)),
          if (meaning != null)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Heading(context.l.meaningMuyassar),
                  Body(meaning, size: 10.2),
                  Muted(context.l.muyassarSource, size: 8.6),
                ],
              ),
            ),
          AppButton(context.l.copyForBio, icon: Ic.stickyNote, onTap: () => _copyBio(short, v)),
          AppButton(
            context.l.shareAsStory,
            icon: Ic.share2,
            tone: ButtonTone.soft,
            busy: _busy,
            onTap: _busy ? null : () => _shareImage(v),
          ),
          AppButton(
            context.l.shareAsText,
            tone: ButtonTone.outline,
            onTap: () => ref.read(externalServiceProvider).share(_withRef(full, v)),
          ),
          AppButton(
            context.l.openInMushaf,
            tone: ButtonTone.text,
            onTap: () => context.push('/mushaf?page=${quran.pageOf(v.surah, v.ayah)}&visit=1'),
          ),
        ];
      },
    );
  }
}

/// Longest hadith that still reads well on a story card; longer ones are
/// shared as text so nothing is cut.
const storyTextLimit = 320;

/// Shows [text] on a story card and shares it as an image. Verses render in the
/// mushaf script; a hadith renders in naskh with its citation.
Future<void> shareStory(BuildContext context, {required String text, required String reference, bool quran = true}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StorySheet(text: text, reference: reference, quran: quran),
    );

class _StorySheet extends ConsumerStatefulWidget {
  const _StorySheet({required this.text, required this.reference, required this.quran});

  final String text;
  final String reference;
  final bool quran;

  @override
  ConsumerState<_StorySheet> createState() => _StorySheetState();
}

class _StorySheetState extends ConsumerState<_StorySheet> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) return;
      final external = ref.read(externalServiceProvider);
      final path = await external.supportPath('story.png');
      await external.writeBytes(path, bytes.buffer.asUint8List());
      await external.shareFile(path);
      await ref.read(storeProvider).logEvent('story_share', ref: widget.reference);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Container(
      margin: EdgeInsets.all(10.u),
      padding: EdgeInsets.all(10.u),
      decoration: BoxDecoration(color: surfaceOf(context), borderRadius: BorderRadius.circular(16.u)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
            child: RepaintBoundary(
              key: _card,
              child: StoryCard(text: widget.text, reference: widget.reference, quran: widget.quran),
            ),
          ),
          SizedBox(height: 8.u),
          AppButton(context.l.shareAsStory, icon: Ic.share2, busy: _busy, onTap: _busy ? null : _share),
          SizedBox(height: 4.u),
          AppButton(
            context.l.shareAsText,
            tone: ButtonTone.outline,
            onTap: () => ref
                .read(externalServiceProvider)
                .share(
                  widget.quran
                      ? '${forSystemFont(widget.text)}\n﴿${widget.reference}﴾'
                      : '«${widget.text}»\n(${widget.reference})',
                ),
          ),
        ],
      ),
    ),
  );
}

/// Portrait card sized for stories and reels.
class StoryCard extends StatelessWidget {
  const StoryCard({required this.text, required this.reference, this.caption, this.quran = true, super.key});

  final String text;
  final String reference;
  final String? caption;

  /// False for a hadith, which is set in naskh with its citation in brackets.
  final bool quran;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 9 / 16,
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: 16.u, vertical: 22.u),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14.u),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.pine, AppColors.night],
        ),
      ),
      child: Column(
        children: [
          Icon(Ic.moonStar, size: 16.u, color: AppColors.amberLight),
          const Spacer(),
          if (quran)
            QuranText(text, size: 17, color: AppColors.nightInk)
          else
            Text(
              '«$text»',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: AppFonts.naskh, fontSize: 13.5.u, height: 1.9, color: AppColors.nightInk),
            ),
          SizedBox(height: 8.u),
          Text(
            quran ? '﴿$reference﴾' : '($reference)',
            style: TextStyle(fontSize: 10.u, color: AppColors.goldLight),
          ),
          if (caption case final c? when c.trim().isNotEmpty) ...[
            SizedBox(height: 12.u),
            Text(
              c.trim(),
              textAlign: TextAlign.center,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5.u, height: 1.6, color: AppColors.nightInk),
            ),
          ],
          const Spacer(),
          Text(
            context.l.appName,
            style: TextStyle(fontFamily: AppFonts.kid, fontSize: 10.u, color: AppColors.nightMuted),
          ),
        ],
      ),
    ),
  );
}
