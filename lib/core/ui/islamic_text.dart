import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/sharh.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/theme/app_colors.dart';
import 'package:rakatain/core/theme/app_theme.dart';
import 'package:rakatain/core/theme/tone.dart';
import 'package:rakatain/core/theme/ui_scale.dart';
import 'package:rakatain/core/ui/app_icons.dart';
import 'package:rakatain/core/ui/cards.dart';
import 'package:rakatain/l10n/l10n.dart';

extension CitationText on BuildContext {
  /// Formats a source list. Only a narration in both Sahih collections is shown
  /// as agreed upon, so nothing is ever presented above its real grade.
  String citation(List<String> sources, {String? grade}) {
    final context = this;
    final bukhari = sources.where((s) => s.startsWith(context.l.srcBukhari)).firstOrNull;
    final muslim = sources.where((s) => s.startsWith(context.l.srcMuslim)).firstOrNull;
    final text = (bukhari != null && muslim != null)
        ? context.l.citeAgreed(bukhari, muslim)
        : context.l.citeNarrated(sources.join(context.l.citeJoin));
    return grade == null ? text : context.l.citeGraded(text, grade);
  }

  /// "٧ آيات"، "٢٨٦ آية": a verse count in the form Arabic gives it.
  String ayahs(int n) => counted(n, one: l.ayahOne, two: l.ayahTwo, few: l.ayahFew, many: l.ayahMany);

  String ayahLabel(int surah, int from, [int? to]) {
    final context = this;
    final name = surahName(surah);
    if (to == null || to == from) {
      return context.l.refAyah(name, toArabicDigits(from));
    }
    return context.l.refAyat(name, toArabicDigits(from), toArabicDigits(to));
  }

  String surahName(int surah) => ProviderScope.containerOf(this).read(contentProvider).quran.surah(surah).name;
}

class QuranText extends StatelessWidget {
  const QuranText(this.text, {this.size = 12.5, this.color, this.align = TextAlign.center, super.key});

  final String text;
  final double size;
  final Color? color;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    textDirection: TextDirection.rtl,
    style: TextStyle(
      fontFamily: AppFonts.quran,
      height: 2.05,
      // Split the tall line box evenly so marks above and below the first and
      // last lines never crowd the edges or the reference under them.
      leadingDistribution: TextLeadingDistribution.even,
      fontSize: size.u,
      color: color ?? (isNight(context) ? AppColors.nightInk : context.tone.ink),
    ),
  );
}

class RefLine extends StatelessWidget {
  const RefLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: 7.u),
    child: Muted(text, size: 8.8, center: true),
  );
}

/// Verse card. Text always comes from the bundled mushaf, addressed by surah
/// and ayah, and always carries its reference.
class AyahCard extends ConsumerWidget {
  const AyahCard({
    required this.surah,
    required this.ayah,
    this.to,
    this.from = 0,
    this.until,
    this.size = 12.5,
    this.mark = false,
    this.boxed = true,
    super.key,
  });

  final int surah;
  final int ayah;
  final int? to;
  final int from;
  final int? until;
  final double size;
  final bool mark;
  final bool boxed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quran = ref.watch(contentProvider).quran;
    // A passage may open part-way into its first verse, at words that stand
    // on their own, and run on to the end of the verses after it.
    final text = to == null
        ? quran.slice(surah, ayah, from, until, mark: mark)
        : from > 0
        ? '${quran.slice(surah, ayah, from, null, mark: true)} ${quran.range(surah, ayah + 1, to!)}'
        : quran.range(surah, ayah, to!);
    final column = Column(
      children: [
        QuranText(text, size: size),
        RefLine(context.ayahLabel(surah, ayah, to)),
      ],
    );
    return boxed ? AppCard(child: column) : column;
  }
}

/// Hadith card: full text, then the citation.
class HadithCard extends ConsumerWidget {
  const HadithCard(this.id, {this.size = 12, this.boxed = true, super.key});

  final String id;
  final double size;
  final bool boxed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An id missing from the bundled collection shows nothing rather than
    // breaking the page around it.
    final h = ref.watch(contentProvider).hadith[id];
    if (h == null) return const SizedBox.shrink();
    final column = Column(
      children: [
        Text(
          h.isDua ? h.text : '«${h.text}»',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppFonts.naskh,
            fontSize: size.u,
            height: 1.8,
            color: isNight(context) ? AppColors.nightInk : context.tone.ink,
          ),
        ),
        Row(
          children: [
            Expanded(child: RefLine(context.citation(h.sources, grade: h.grade))),
            if (boxed) HadithSourceButton(h.sources.first),
            if (boxed && !_weak(h.grade)) ExplainHadith(text: h.text, citation: h.sources.first),
          ],
        ),
      ],
    );
    return boxed ? AppCard(child: column) : column;
  }
}

/// One entry of a dua list: a verse (or part of one) from the mushaf, or a
/// sound hadith, as the duas and the situation lists store them.
class DuaItemCard extends StatelessWidget {
  const DuaItemCard(this.item, {super.key});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final quran = item['quran'] as Map<String, dynamic>?;
    if (quran == null) return HadithCard(item['hadith'] as String, size: 12.5);
    final ayah = quran['a'] as int;
    final last = quran['b'] as int? ?? ayah;
    return AyahCard(
      surah: quran['s'] as int,
      ayah: ayah,
      to: last == ayah ? null : last,
      from: quran['from'] as int? ?? 0,
      until: quran['until'] as int?,
      size: 13,
    );
  }
}

bool _weak(String? grade) => grade != null && (grade.contains('ضعيف') || grade.contains('موضوع'));

/// A plain link to where a text comes from, so a reader can check it
/// against the original.
class SourceLink extends ConsumerWidget {
  const SourceLink({required this.label, required this.url, super.key});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: InkWell(
      onTap: () => ref.read(externalServiceProvider).open(url),
      borderRadius: BorderRadius.circular(8.u),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8.u, vertical: 5.u),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Ic.bookMarked, size: 11.u, color: context.tone.pineText),
            SizedBox(width: 4.u),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5.u,
                color: context.tone.pineText,
                decoration: TextDecoration.underline,
                decorationColor: context.tone.pineText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The small source button beside a hadith's reference: it opens the hadith
/// in its book on sunnah.com.
class HadithSourceButton extends ConsumerWidget {
  const HadithSourceButton(this.citation, {super.key});

  final String citation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = hadithSourceUrl(citation);
    if (url == null) return const SizedBox.shrink();
    return Tooltip(
      message: context.l.hadithSourceOpen,
      child: InkResponse(
        onTap: () => ref.read(externalServiceProvider).open(url),
        radius: 18.u,
        child: Padding(
          padding: EdgeInsets.all(4.u),
          child: Icon(Ic.bookMarked, size: 13.u, color: context.tone.pineText),
        ),
      ),
    );
  }
}

/// Asks Rafiq to explain a hadith: its meaning, the story behind it, what it
/// teaches, and when to act on it.
class ExplainHadith extends StatelessWidget {
  const ExplainHadith({required this.text, required this.citation, super.key});

  final String text;
  final String citation;

  static const _limit = 600;

  @override
  Widget build(BuildContext context) {
    final matn = text.length > _limit ? text.substring(text.length - _limit) : text;
    return Tooltip(
      message: context.l.explainHadith,
      child: InkResponse(
        // The explanation opens on a page of its own, wherever the card is,
        // so a conversation with Rafiq is never interrupted by it.
        onTap: () =>
            context.push('/explain/hadith?src=${Uri.encodeComponent(citation)}&text=${Uri.encodeComponent(matn)}'),
        radius: 18.u,
        child: Padding(
          padding: EdgeInsets.all(4.u),
          child: Icon(Ic.lightbulb, size: 13.u, color: context.tone.pineText),
        ),
      ),
    );
  }
}

class EvidenceCard extends StatelessWidget {
  const EvidenceCard(this.evidence, {this.size = 12.5, super.key});

  final Evidence evidence;
  final double size;

  @override
  Widget build(BuildContext context) => evidence.hadith != null
      ? HadithCard(evidence.hadith!, size: size)
      : AyahCard(surah: evidence.surah!, ayah: evidence.ayah!, from: evidence.from, until: evidence.until, size: size);
}
