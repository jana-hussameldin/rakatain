import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/quran_data.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/recitation_library.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/quran/quran_common.dart';

/// A short introduction for well-known reciters, matched by the words of their name.
final _biosProvider = FutureProvider<List<(List<String>, String)>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/reciter_bios.json');
  return [
    for (final j in ((jsonDecode(raw) as Map<String, dynamic>)['reciters'] as List).cast<Map<String, dynamic>>())
      ([for (final w in (j['match'] as List).cast<String>()) normalizeArabic(w)], j['bio'] as String),
  ];
});

String? _bioOf(List<(List<String>, String)>? bios, String name) {
  if (bios == null) return null;
  final words = normalizeArabic(name).split(' ').toSet();
  final joined = normalizeArabic(name).replaceAll(' ', '');
  for (final (match, bio) in bios) {
    if (match.every((w) => words.contains(w) || (match.length == 1 && joined.contains(w)))) return bio;
  }
  return null;
}

final _recitersProvider = FutureProvider.family<List<LibraryReciter>, bool>((ref, refresh) async {
  final library = await ref.watch(recitationLibraryProvider.future);
  return library.reciters(refresh: refresh);
});

/// Full-surah recitations by many reciters, streamed or kept for offline use.
class RecitationsScreen extends ConsumerStatefulWidget {
  const RecitationsScreen({super.key});

  @override
  ConsumerState<RecitationsScreen> createState() => _RecitationsScreenState();
}

class _RecitationsScreenState extends ConsumerState<RecitationsScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reciters = ref.watch(_recitersProvider(false));
    final bios = ref.watch(_biosProvider).valueOrNull;
    final q = normalizeArabic(_query);
    return AppScreen(
      title: context.l.recitationsTitle,
      children: [
        AppCard(
          onTap: () => context.push('/radio'),
          child: Row(
            children: [
              FeatureArt(Ic.headphones, size: 12),
              SizedBox(width: 6.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.radioTitle, size: 10.5), Muted(context.l.radioSub, size: 8.8)],
                ),
              ),
              Pill(context.l.radioLive, selected: true, size: 8.4),
            ],
          ),
        ),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: context.l.searchReciter,
            prefixIcon: Icon(Ic.search, size: 13.u),
          ),
        ),
        ...switch (reciters) {
          AsyncData(:final value) => [
            for (final r in value.where((r) => q.isEmpty || normalizeArabic(r.name).contains(q)).take(150))
              AppCard(
                onTap: () => context.push('/recitations/${r.id}'),
                child: Row(
                  children: [
                    FeatureArt(Ic.headphones, size: 12),
                    SizedBox(width: 6.u),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Heading(r.name, size: 10.5),
                          Muted(r.moshafs.map((m) => m.name).join(' · '), size: 8.8),
                          if (_bioOf(bios, r.name) case final bio?) Muted(bio, size: 8.8),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
          AsyncError() => [
            EmptyNote(context.l.recitationsOffline, icon: Ic.triangleAlert),
            AppButton(context.l.retry, tone: ButtonTone.soft, onTap: () => ref.invalidate(_recitersProvider(false))),
          ],
          _ => [const VerseLoader()],
        },
      ],
    );
  }
}

class ReciterScreen extends ConsumerStatefulWidget {
  const ReciterScreen({required this.id, super.key});

  final int id;

  @override
  ConsumerState<ReciterScreen> createState() => _ReciterScreenState();
}

class _ReciterScreenState extends ConsumerState<ReciterScreen> {
  final _search = TextEditingController();
  String _query = '';
  int _moshaf = 0;
  int? _loadedFor;
  Set<int> _saved = {};
  final Map<int, double> _progress = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadSaved(RecitationLibrary library, Moshaf moshaf) async {
    final saved = await library.downloaded(moshaf);
    if (mounted) setState(() => _saved = saved);
  }

  Future<void> _play(
    RecitationLibrary library,
    LibraryReciter reciter,
    Moshaf moshaf,
    int surah, {
    Duration? at,
  }) async {
    final quran = ref.read(contentProvider).quran;
    final order = moshaf.surahs.where((s) => s >= surah).toList()..sort();
    final items = [
      for (final s in order)
        AudioQueueItem(
          url: await library.sourceFor(moshaf, s),
          title: quran.surah(s).name,
          subtitle: reciter.name,
          tag: 'surah:$s',
        ),
    ];
    final audio = ref.read(audioServiceProvider);
    ref.read(playingMoshafProvider.notifier).state = moshaf.server;
    await audio.setQueue(items, at: at);
    await audio.play();
    await ref.read(storeProvider).logEvent('surah_listen', ref: '$surah');
    if (mounted) context.push('/player');
  }

  Future<void> _download(RecitationLibrary library, Moshaf moshaf, int surah) async {
    setState(() => _progress[surah] = 0);
    final failed = context.l.downloadFailed;
    final run = library.download(moshaf, surah);
    library.progress(moshaf, surah)?.listen((p) {
      if (mounted) setState(() => _progress[surah] = p);
    });
    try {
      await run;
      if (mounted) setState(() => _saved = {..._saved, surah});
    } on Object {
      if (mounted) showNote(context, failed);
    } finally {
      if (mounted) setState(() => _progress.remove(surah));
    }
  }

  Future<void> _remove(RecitationLibrary library, Moshaf moshaf, int surah) async {
    await library.remove(moshaf, surah);
    if (mounted) setState(() => _saved = {..._saved}..remove(surah));
  }

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final library = ref.watch(recitationLibraryProvider).valueOrNull;
    final listing = ref.watch(_recitersProvider(false));
    final reciter = listing.valueOrNull?.where((r) => r.id == widget.id).firstOrNull;
    if (library == null || reciter == null) {
      // A failed or empty catalogue must not leave the reader on a spinner.
      final failed = listing.hasError || (listing.hasValue && reciter == null);
      return AppScreen(
        title: context.l.recitationsTitle,
        children: [
          if (!failed) const VerseLoader(),
          if (failed) ...[
            EmptyNote(context.l.recitationsOffline, icon: Ic.triangleAlert),
            AppButton(context.l.retry, tone: ButtonTone.soft, onTap: () => ref.invalidate(_recitersProvider(false))),
          ],
        ],
      );
    }
    final moshaf = reciter.moshafs[_moshaf.clamp(0, reciter.moshafs.length - 1)];
    if (_loadedFor != moshaf.id) {
      _loadedFor = moshaf.id;
      _loadSaved(library, moshaf);
    }
    final surahs = moshaf.surahs.toList()..sort();
    // A surah's name, another name it is known by, or its number.
    final aliases = {
      for (final MapEntry(:key, :value)
          in ((ref.read(contentProvider).rafiqLexicon['surahAliases'] as Map?) ?? const {}).entries)
        key as String: value as int,
    };
    final named = _query.trim().isEmpty
        ? null
        : {for (final s in quran.surahsNamed(_query, aliases: aliases)) s.number};
    final shown = named == null ? surahs : surahs.where(named.contains).toList();
    // Someone who remembers a verse but not the surah's name finds it here.
    final verses = _query.trim().length < 3
        ? const <QuranSearchHit>[]
        : quran.search(_query, limit: 15).where((h) => moshaf.surahs.contains(h.position.surah)).toList();
    final bio = _bioOf(ref.watch(_biosProvider).valueOrNull, reciter.name);
    return AppScreen(
      title: reciter.name,
      children: [
        if (bio != null) InfoCard(child: Body(bio, size: 10)),
        if (reciter.moshafs.length > 1)
          Wrap(
            spacing: 4.u,
            runSpacing: 6.u,
            children: [
              for (final (i, m) in reciter.moshafs.indexed)
                Pill(
                  m.name,
                  selected: i == _moshaf,
                  onTap: () {
                    setState(() {
                      _moshaf = i;
                      _saved = {};
                    });
                  },
                ),
            ],
          ),
        Muted(context.l.moshafCount(toArabicDigits(surahs.length)), size: 9.4),
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: context.l.searchSurahOrAyah,
            prefixIcon: Icon(Ic.search, size: 13.u),
          ),
        ),
        if (shown.isEmpty && verses.isEmpty) EmptyNote(context.l.searchEmpty, icon: Ic.search),
        for (final s in shown)
          AppCard(
            padding: EdgeInsets.symmetric(horizontal: 9.u, vertical: 6.u),
            child: Row(
              children: [
                SizedBox(width: 18.u, child: Muted(toArabicDigits(s), size: 9)),
                Expanded(child: Heading(quran.surah(s).name, size: 10.5)),
                if (_progress[s] case final p?)
                  SizedBox(
                    width: 16.u,
                    height: 16.u,
                    child: CircularProgressIndicator(value: p == 0 ? null : p, strokeWidth: 2),
                  )
                else if (!RecitationLibrary.canDownload)
                  const SizedBox.shrink()
                else if (_saved.contains(s))
                  IconButton(
                    tooltip: context.l.removeDownload,
                    icon: Icon(Ic.circleCheck, size: 14.u, color: context.tone.pine),
                    onPressed: () => _remove(library, moshaf, s),
                  )
                else
                  IconButton(
                    tooltip: context.l.downloadSurah,
                    icon: Icon(Ic.chevronDown, size: 14.u, color: context.tone.muted),
                    onPressed: () => _download(library, moshaf, s),
                  ),
                IconButton(
                  tooltip: context.l.play,
                  icon: Icon(Ic.play, size: 14.u, color: context.tone.amber),
                  onPressed: () => _play(library, reciter, moshaf, s),
                ),
              ],
            ),
          ),
        if (verses.isNotEmpty) ...[
          SectionLabel(context.l.versesFound),
          for (final h in verses)
            _VerseHit(
              hit: h,
              server: moshaf.server,
              onPlay: (at) => _play(library, reciter, moshaf, h.position.surah, at: at),
            ),
        ],
      ],
    );
  }
}

/// A verse found by its words, with the two ways to listen: from the verse
/// itself, when the recording's verse timings place it, or the whole surah
/// from its start.
class _VerseHit extends ConsumerWidget {
  const _VerseHit({required this.hit, required this.server, required this.onPlay});

  final QuranSearchHit hit;
  final Uri server;
  final Future<void> Function(Duration? at) onPlay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timings = ref.watch(ayahTimingsProvider((server, hit.position.surah))).valueOrNull;
    final start = timings?.where((t) => t.ayah == hit.position.ayah).firstOrNull?.start;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QuranText(hit.text, size: 10.5),
          RefLine(context.ayahLabel(hit.position.surah, hit.position.ayah)),
          SizedBox(height: 4.u),
          Row(
            children: [
              if (start != null) ...[
                Expanded(
                  child: AppButton(context.l.playFromAyah, icon: Ic.play, onTap: () => onPlay(start)),
                ),
                SizedBox(width: 6.u),
              ],
              Expanded(
                child: AppButton(
                  context.l.playSurahFromStart,
                  icon: Ic.play,
                  tone: start == null ? ButtonTone.primary : ButtonTone.soft,
                  onTap: () => onPlay(null),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The recording whose whole surahs are in the queue, so the player can look
/// up where each verse falls in it.
final playingMoshafProvider = StateProvider<Uri?>((ref) => null);

final ayahTimingsProvider = FutureProvider.family<List<AyahTiming>?, (Uri, int)>((ref, key) async {
  final library = await ref.watch(recitationLibraryProvider.future);
  return library.timings(key.$1, key.$2);
});
