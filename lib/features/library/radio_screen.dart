import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/quran_radio.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/library/library_common.dart';

final quranRadiosProvider = Provider<QuranRadios>((ref) => QuranRadios());

final _stationsProvider = FutureProvider<List<QuranStation>>((ref) async {
  final radios = ref.watch(quranRadiosProvider);
  return radios.stations(
    reciterNames: () async {
      final library = await ref.read(recitationLibraryProvider.future);
      return [for (final r in await library.reciters()) r.name];
    },
  );
});

/// Plays [station] on the app's player, as a queue of one live stream.
Future<void> playStation(WidgetRef ref, QuranStation station, String heading) async {
  final audio = ref.read(audioServiceProvider);
  await audio.setQueue([
    AudioQueueItem(url: station.url.toString(), title: heading, subtitle: station.name, tag: station.tag),
  ]);
  await audio.play();
}

/// Live Quran: the Cairo Quran Radio first, then the reciter stations.
class QuranRadioScreen extends ConsumerStatefulWidget {
  const QuranRadioScreen({super.key});

  @override
  ConsumerState<QuranRadioScreen> createState() => _QuranRadioScreenState();
}

class _QuranRadioScreenState extends ConsumerState<QuranRadioScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stations = ref.watch(_stationsProvider);
    final audio = ref.watch(audioServiceProvider);
    final q = normalizeArabic(_query);
    return StreamBuilder<AudioStatus>(
      stream: audio.status,
      builder: (context, snap) {
        final status = snap.data ?? const AudioStatus();
        Widget card(QuranStation s) {
          final current = status.tag == s.tag;
          final playing = current && status.playing;
          final loading = current && status.loading;
          return AppCard(
            onTap: () async {
              if (playing) return audio.pause();
              if (current) return audio.play();
              try {
                await playStation(ref, s, context.l.radioTitle);
              } on Object {
                if (context.mounted) showNote(context, context.l.networkError);
              }
            },
            child: Row(
              children: [
                FeatureArt(Ic.headphones, size: 12),
                SizedBox(width: 6.u),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(s.name, size: 10.5),
                      if (s.official) ...[SizedBox(height: 2.u), Pill(context.l.radioLive, selected: true, size: 8.4)],
                    ],
                  ),
                ),
                SizedBox(
                  width: 22.u,
                  height: 22.u,
                  child: loading
                      ? Padding(padding: EdgeInsets.all(4.u), child: const CircularProgressIndicator(strokeWidth: 2))
                      : Icon(playing ? Ic.pause : Ic.play, size: 15.u, color: context.tone.pine),
                ),
              ],
            ),
          );
        }

        return AppScreen(
          title: context.l.radioTitle,
          children: [
            Muted(context.l.radioSub, size: 9.2),
            if (status.error && (status.tag?.startsWith('radio:') ?? false))
              InfoCard(color: context.tone.clayLight, child: Body(context.l.audioError, size: 10)),
            ...switch (stations) {
              AsyncData(:final value) => [
                for (final s in value.where((s) => s.official)) card(s),
                if (value.any((s) => !s.official)) ...[
                  SectionLabel(context.l.radioReciters),
                  TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: context.l.radioSearch,
                      prefixIcon: Icon(Ic.search, size: 13.u),
                    ),
                  ),
                  for (final s in value.where((s) => !s.official && (q.isEmpty || normalizeArabic(s.name).contains(q))))
                    card(s),
                ],
              ],
              AsyncError() => [
                EmptyNote(context.l.radioOffline, icon: Ic.triangleAlert),
                AppButton(context.l.retry, tone: ButtonTone.soft, onTap: () => ref.invalidate(_stationsProvider)),
              ],
              _ => [const VerseLoader()],
            },
          ],
        );
      },
    );
  }
}
