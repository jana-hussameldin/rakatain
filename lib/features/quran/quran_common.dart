import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/content/reciters.dart';
import 'package:rakatain/core/content/whole_recordings.dart';
import 'package:rakatain/core/data/saved_audio.dart';
import 'package:rakatain/core/platform/recitation_library.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/platform/tafsir_source.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';
import 'package:rakatain/features/library/recitation_screens.dart';

String reciterName(BuildContext context, String id) => switch (id) {
  'minshawi' => context.l.recMinshawi,
  'husary' => context.l.recHusary,
  'abdulbasit' => context.l.recAbdulbasit,
  'alafasy' => context.l.recAlafasy,
  'sudais' => context.l.recSudais,
  'shuraim' => context.l.recShuraim,
  'hudhaify' => context.l.recHudhaify,
  'ajamy' => context.l.recAjamy,
  'ayyub' => context.l.recAyyub,
  _ => context.l.recJibreel,
};

final reciterProvider = storeQuery((s, _) async => reciterById(await s.setting('reciter')));

class QuranAudio {
  QuranAudio(this._ref);
  final Ref _ref;

  /// The library recording of [surah] by [reciter], when the catalogue is at
  /// hand quickly enough to start within the tap. Only a recording under the
  /// same reciter's name is taken: his usual folder first, otherwise his
  /// murattal Hafs mushaf. Anything less certain plays verse by verse.
  Future<(RecitationLibrary, Moshaf)?> _wholeRecording(Reciter reciter, int surah) async {
    if (!hasWholeRecording(reciter.id)) return null;
    try {
      final library = await _ref.read(recitationLibraryProvider.future);
      final listing = await library.reciters().timeout(const Duration(milliseconds: 1500));
      final moshaf = pickWholeRecording(listing, reciter.id, surah);
      return moshaf == null ? null : (library, moshaf);
    } on Object {
      return null;
    }
  }

  /// Looks up the chosen reciter's whole recording of [surah] and its verse
  /// timings ahead of a tap, so playing from a verse need not wait for them.
  Future<void> prepare(int surah) async {
    try {
      final reciter = reciterById(await _ref.read(storeProvider).setting('reciter'));
      final whole = await _wholeRecording(reciter, surah);
      if (whole != null) await whole.$1.timings(whole.$2.server, surah);
    } on Object {
      // Verse by verse instead.
    }
  }

  /// Queues verses in order. Failures surface through [AudioStatus.error].
  Future<void> playRange(BuildContext context, int surah, int from, int to, {int repeatEach = 1}) async {
    final content = _ref.read(contentProvider);
    final store = _ref.read(storeProvider);
    final reciter = reciterById(await store.setting('reciter'));
    final quran = content.quran;
    if (!context.mounted) return;
    final name = reciterName(context, reciter.id);
    final saved = await SavedAudio.read(store);
    // A whole surah from its start plays as one recording, unless its verses
    // were saved for listening offline.
    if (repeatEach == 1 && to == quran.surah(surah).count && !saved.has(reciter.id, surah)) {
      // Part-way in only when the verse's place in the recording is already
      // known; looking it up first would delay the start past the tap.
      final whole = await _wholeRecording(reciter, surah);
      final at = whole == null || from == 1
          ? Duration.zero
          : whole.$1.knownTimings(whole.$2.server, surah)?.where((t) => t.ayah == from).firstOrNull?.start;
      if ((whole, at) case ((final library, final moshaf)?, final at?)) {
        final audio = _ref.read(audioServiceProvider);
        _ref.read(playingMoshafProvider.notifier).state = moshaf.server;
        unawaited(store.setSetting('last_audio', '$surah:$from:$to'));
        await audio.setQueue([
          AudioQueueItem(
            url: await library.sourceFor(moshaf, surah),
            title: quran.surah(surah).name,
            subtitle: name,
            tag: 'surah:$surah',
          ),
        ], at: at == Duration.zero ? null : at);
        await audio.play();
        unawaited(
          library.timings(moshaf.server, surah).then((t) {
            if (t != null) _ref.read(wholeTimingsProvider.notifier).state = (moshaf.server, surah, t);
          }),
        );
        await store.logEvent('ayah_listen', ref: '$surah:$from');
        return;
      }
    }
    final items = [
      for (var a = from; a <= to; a++)
        AudioQueueItem(
          url: await _address(reciter, saved, surah, a),
          title: '${quran.surah(surah).name} $a',
          subtitle: name,
          tag: '$surah:$a',
        ),
    ];
    final audio = _ref.read(audioServiceProvider);
    // Saved without waiting: Safari only lets audio start close to the tap.
    unawaited(store.setSetting('last_audio', '$surah:$from:$to'));
    await audio.setQueue(items, repeatEach: repeatEach);
    await audio.play();
    await store.logEvent('ayah_listen', ref: '$surah:$from');
  }

  /// Several passages in one queue, such as the verses read before sleep.
  Future<void> playPassages(BuildContext context, List<(int, int, int)> passages) async {
    final quran = _ref.read(contentProvider).quran;
    final store = _ref.read(storeProvider);
    final reciter = reciterById(await store.setting('reciter'));
    final saved = await SavedAudio.read(store);
    if (!context.mounted) return;
    final name = reciterName(context, reciter.id);
    final items = [
      for (final (surah, from, to) in passages)
        for (var a = from; a <= to; a++)
          AudioQueueItem(
            url: await _address(reciter, saved, surah, a),
            title: '${quran.surah(surah).name} $a',
            subtitle: name,
            tag: '$surah:$a',
          ),
    ];
    final audio = _ref.read(audioServiceProvider);
    final (surah, from, _) = passages.first;
    unawaited(_ref.read(storeProvider).setSetting('last_audio', '$surah:$from:$from'));
    await audio.setQueue(items);
    await audio.play();
  }

  /// The local copy when the surah was saved; the store decides whether the
  /// platform needs a different address for it.
  Future<String> _address(Reciter reciter, SavedAudio saved, int surah, int ayah) {
    final url = reciter.urlFor(_ref.read(contentProvider).quran.absolute(surah, ayah));
    return saved.has(reciter.id, surah) ? _ref.read(offlineStoreProvider).resolve(url) : Future.value(url);
  }

  /// The verses a children's tale ends with. They ship with the app in
  /// Mishary Alafasy's voice, so a child hears them without a connection;
  /// a verse that did not ship is streamed in the chosen reciter's voice.
  Future<void> playKidVerses(BuildContext context, int surah, int from, int to, {int repeatEach = 1}) async {
    final quran = _ref.read(contentProvider).quran;
    final bundled = await _ref.read(kidVersesProvider.future);
    final numbers = [for (var a = from; a <= to; a++) quran.absolute(surah, a)];
    if (!context.mounted) return;
    if (!numbers.every(bundled.contains)) return playRange(context, surah, from, to, repeatEach: repeatEach);
    final name = reciterName(context, 'alafasy');
    final items = [
      for (final (i, n) in numbers.indexed)
        AudioQueueItem(
          url: kIsWeb
              ? Uri.base.resolve('assets/assets/kid_verses/$n.mp3').toString()
              : 'asset:///assets/kid_verses/$n.mp3',
          title: '${quran.surah(surah).name} ${from + i}',
          subtitle: name,
          tag: '$surah:${from + i}',
        ),
    ];
    final audio = _ref.read(audioServiceProvider);
    unawaited(_ref.read(storeProvider).setSetting('last_audio', '$surah:$from:$to'));
    await audio.setQueue(items, repeatEach: repeatEach);
    await audio.play();
  }

  Future<void> playAyah(BuildContext context, int s, int a, {int repeat = 1}) =>
      playRange(context, s, a, a, repeatEach: repeat);
}

final quranAudioProvider = Provider((ref) => QuranAudio(ref));

/// Absolute numbers of the verses bundled for the children's tales.
final kidVersesProvider = FutureProvider<Set<int>>((ref) async {
  try {
    final list = jsonDecode(await rootBundle.loadString('assets/kid_verses/index.json')) as List;
    return list.cast<int>().toSet();
  } on Object {
    return const <int>{};
  }
});

/// Today's portion: the khatma's next page when a khatma is running, otherwise
/// the reader's own last place.
Future<void> openWird(BuildContext context, WidgetRef ref) async {
  final plan = await ref.read(storeProvider).khatma();
  if (!context.mounted) return;
  if (plan != null && plan.pagesRead < plan.totalPages) {
    await context.push('/mushaf?page=${plan.pagesRead + 1}&khatma=1');
  } else {
    await context.push('/mushaf');
  }
}

/// Verse timings of the whole-surah recording started from the mushaf or
/// Rafiq, so the page can still mark the verse being heard.
final wholeTimingsProvider = StateProvider<(Uri, int, List<AyahTiming>)?>((ref) => null);

/// The verse being recited right now, so readers can follow it on the page.
final playingAyahProvider = StreamProvider<AyahPosition?>((ref) {
  final whole = ref.watch(wholeTimingsProvider);
  return ref
      .watch(audioServiceProvider)
      .status
      .map((status) {
        if (!status.playing && !status.loading) return null;
        if (status.tag case final tag? when tag.startsWith('surah:')) {
          final surah = int.tryParse(tag.substring(6));
          if (whole == null || surah != whole.$2 || ref.read(playingMoshafProvider) != whole.$1) return null;
          final ayah = ayahAt(whole.$3, status.position, status.duration);
          return ayah == null ? null : AyahPosition(surah!, ayah);
        }
        final parts = status.tag?.split(':');
        if (parts == null || parts.length != 2) return null;
        final surah = int.tryParse(parts[0]);
        final ayah = int.tryParse(parts[1]);
        return surah == null || ayah == null ? null : AyahPosition(surah, ayah);
      })
      .distinct((a, b) => a?.id == b?.id);
});

/// Lazily loaded per surah; the file ships with the app so it works offline.
final tafsirProvider = FutureProvider.family<Map<int, String>, int>((ref, surah) async {
  return AppContent.loadTafsir(ref.read(assetBundleProvider), surah);
});

final wasitProvider = FutureProvider.family<Map<int, String>, int>((ref, surah) async {
  final root = await ref.read(externalServiceProvider).supportPath('tafsir_wasit');
  return WasitTafsir(root: root).surah(surah);
});

/// Saheeh International, loaded only when the English tab is opened.
final englishProvider = FutureProvider<List<List<String>>>((ref) async {
  final raw = await ref.read(assetBundleProvider).loadString('assets/content/translation_en.json', cache: false);
  return [for (final s in jsonDecode(raw) as List) (s as List).cast<String>()];
});

final assetBundleProvider = Provider<AssetBundle>((ref) => throw UnimplementedError());

Future<void> reportProblem(BuildContext context, WidgetRef ref, String refText) async {
  final received = context.l.reportReceived;
  final failed = context.l.reportNeedsAccount;
  Map<String, dynamic>? sent;
  try {
    sent = await ref.read(accountServiceProvider).callFunction('submit-content', {'kind': 'report', 'body': refText});
  } on Object {
    sent = null;
  }
  await ref.read(storeProvider).logEvent('report', ref: refText);
  if (!context.mounted) return;
  if (sent != null && sent['error'] == null) return showNote(context, received);
  // Without an account or a connection the report goes by email instead, so
  // it is never lost while the reader is told it was received.
  final opened = await ref
      .read(externalServiceProvider)
      .open(
        'mailto:$supportEmail?subject=${Uri.encodeComponent('Rakatain report')}&body=${Uri.encodeComponent(refText)}',
      );
  if (!opened && context.mounted) showNote(context, failed);
}

const supportEmail = 'janahussam3@gmail.com';

/// A small bar while a recitation plays: pause or resume, open the player,
/// or stop it. Shown under the mushaf page and in Rafiq.
class ListeningBar extends ConsumerStatefulWidget {
  const ListeningBar({super.key});

  @override
  ConsumerState<ListeningBar> createState() => _ListeningBarState();
}

class _ListeningBarState extends ConsumerState<ListeningBar> {
  String? _closed;

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(audioServiceProvider);
    return StreamBuilder<AudioStatus>(
      stream: audio.status,
      builder: (context, snap) {
        final status = snap.data;
        final tag = status?.tag ?? '';
        // A whole-surah recording is tagged surah:N; its verse comes from the
        // recording's timings when they are known.
        final whole = tag.startsWith('surah:') ? int.tryParse(tag.substring(6)) : null;
        final parts = tag.split(':');
        final surah = whole ?? (parts.length == 2 ? int.tryParse(parts[0]) : null);
        final ayah = whole != null
            ? ref.watch(playingAyahProvider).valueOrNull?.ayah
            : (parts.length == 2 ? int.tryParse(parts[1]) : null);
        final active = status != null && (status.playing || status.loading || status.position > Duration.zero);
        if (status == null || surah == null || (ayah == null && whole == null) || !active)
          return const SizedBox.shrink();
        if (_closed == status.tag && !status.playing) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.fromLTRB(11.u, 3.u, 11.u, 0),
          child: AppCard(
            padding: EdgeInsets.symmetric(horizontal: 6.u, vertical: 4.u),
            child: Row(
              children: [
                Pressable(
                  onTap: status.playing ? audio.pause : audio.play,
                  semanticLabel: status.playing ? context.l.pause : context.l.play,
                  child: Container(
                    width: 26.u,
                    height: 26.u,
                    decoration: BoxDecoration(color: context.tone.pine, shape: BoxShape.circle),
                    child: Icon(status.playing ? Ic.pause : Ic.play, size: 12.u, color: Colors.white),
                  ),
                ),
                SizedBox(width: 6.u),
                Expanded(
                  child: Pressable(
                    onTap: () => context.push('/player'),
                    child: Body(
                      ayah == null
                          ? context.l.surahNamed(ref.read(contentProvider).quran.surah(surah).name)
                          : context.ayahLabel(surah, ayah),
                      size: 10,
                    ),
                  ),
                ),
                Pressable(
                  onTap: () async {
                    setState(() => _closed = status.tag);
                    await audio.stop();
                  },
                  semanticLabel: context.l.stopListening,
                  child: Padding(
                    padding: EdgeInsets.all(4.u),
                    child: Icon(Ic.x, size: 13.u, color: context.tone.muted),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
