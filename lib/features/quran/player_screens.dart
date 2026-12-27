import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/reciters.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/core/platform/recitation_library.dart';
import 'package:rakatain/features/library/recitation_screens.dart';
import 'package:rakatain/features/quran/quran_common.dart';

class RecitersScreen extends ConsumerStatefulWidget {
  const RecitersScreen({super.key});

  @override
  ConsumerState<RecitersScreen> createState() => _RecitersScreenState();
}

class _RecitersScreenState extends ConsumerState<RecitersScreen> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(reciterProvider).valueOrNull;
    final list = reciters
        .where(
          (r) => switch (_filter) {
            1 => r.region == 'egypt',
            2 => r.region == 'haramain',
            3 => r.teacher,
            _ => true,
          },
        )
        .toList();
    return AppScreen(
      title: context.l.whichVoice,
      rafiq: false,
      children: [
        Segmented(
          items: [context.l.filterAll, context.l.filterEgypt, context.l.filterHaramain, context.l.filterTeacher],
          selected: _filter,
          onChanged: (v) => setState(() => _filter = v),
        ),
        for (final r in list)
          OptionTile(
            reciterName(context, r.id),
            sub: r.teacher ? context.l.styleTeacher : context.l.styleMurattal,
            selected: selected?.id == r.id,
            onTap: () async {
              await ref.read(storeProvider).setSetting('reciter', r.id);
              if (context.mounted) context.pop();
            },
          ),
      ],
    );
  }
}

/// One player for every verse audio in the app.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  int _repeat = 1;
  double _speed = 1;
  int? _sleep;

  /// Whole-surah recordings have no verse boundaries, so memorising switches
  /// to the single-verse audio of the chosen verse.
  Future<void> _pickAyahToRepeat(int surah) async {
    final count = ref.read(contentProvider).quran.surah(surah).count;
    final ayah = await showAppSheet<int>(
      context,
      (sheet) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Heading(context.l.repeatAyahTitle),
            SizedBox(height: 6.u),
            Wrap(
              spacing: 5.u,
              runSpacing: 5.u,
              children: [
                for (var a = 1; a <= count; a++) Pill(toArabicDigits(a), onTap: () => Navigator.of(sheet).pop(a)),
              ],
            ),
          ],
        ),
      ),
    );
    if (ayah == null || !mounted) return;
    setState(() => _repeat = 3);
    await ref.read(quranAudioProvider).playRange(context, surah, ayah, ayah, repeatEach: 3);
  }

  /// A live station: its name, play and pause, and the sleep timer. There is
  /// no verse to show and no position to seek to.
  Widget _radio(BuildContext context, AudioService audio, AudioStatus status) => AppScreen(
    title: context.l.radioTitle,
    rafiq: false,
    children: [
      Center(child: Pill(context.l.radioLive, selected: true)),
      SizedBox(height: 10.u),
      Center(child: Heading(status.artist ?? '', size: 13)),
      SizedBox(height: 10.u),
      if (status.error) InfoCard(color: context.tone.clayLight, child: Body(context.l.audioError, size: 10)),
      Center(
        child: Pressable(
          onTap: status.playing ? audio.pause : audio.play,
          semanticLabel: status.playing ? context.l.pause : context.l.play,
          child: Container(
            width: 50.u,
            height: 50.u,
            decoration: BoxDecoration(color: context.tone.pine, shape: BoxShape.circle),
            child: status.loading
                ? Padding(
                    padding: EdgeInsets.all(15.u),
                    child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : Icon(status.playing ? Ic.pause : Ic.play, color: Colors.white, size: 21.u),
          ),
        ),
      ),
      SizedBox(height: 4.u),
      _Control(
        icon: Ic.timer,
        label: _sleep == null ? context.l.sleepTimer : context.l.sleepN(_sleep!),
        onTap: () {
          final next = const {null: 15, 15: 30, 30: 60, 60: null}[_sleep];
          setState(() => _sleep = next);
          audio.sleepAfter(next == null ? null : Duration(minutes: next));
        },
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final audio = ref.watch(audioServiceProvider);
    final quran = ref.watch(contentProvider).quran;
    final reciter = ref.watch(reciterProvider).valueOrNull;
    final last = ref.watch(_lastAudioProvider).valueOrNull?.split(':').map(int.parse).toList();
    return StreamBuilder<AudioStatus>(
      stream: audio.status,
      builder: (context, snap) {
        final status = snap.data ?? const AudioStatus();
        if (status.tag?.startsWith('radio:') ?? false) return _radio(context, audio, status);
        final now = _NowPlaying.parse(status.tag);
        final surah = now?.surah ?? last?[0] ?? 1;
        final from = last?[1] ?? 1;
        final ayah = now?.ayah ?? from;
        final whole = now != null && now.ayah == null;
        // Repeat restarts from the verse being heard, never from an older range.
        final inRange = last != null && last[0] == surah && last[1] <= ayah && last[2] >= ayah;
        final to = inRange ? last[2] : ayah;
        final server = ref.watch(playingMoshafProvider);
        final timings = whole && server != null ? ref.watch(ayahTimingsProvider((server, surah))).valueOrNull : null;
        final within = status.duration == null || status.duration!.inMilliseconds == 0
            ? 0.0
            : (status.position.inMilliseconds / status.duration!.inMilliseconds).clamp(0.0, 1.0);
        // A range of verses is one listening session: the bar runs across the
        // whole range instead of restarting at every verse.
        final start = inRange ? last[1] : ayah;
        final span = to - start + 1;
        final progress = whole || span <= 1 ? within : ((ayah - start) + within) / span;
        return AppScreen(
          title: context.l.surahNamed(quran.surah(surah).name),
          rafiq: false,
          children: [
            Center(
              child: whole
                  ? Pill(context.l.byReciter(status.artist ?? ''))
                  : Pressable(
                      onTap: () => context.push('/reciters'),
                      child: Pill(
                        context.l.byReciter(reciter == null ? '' : reciterName(context, reciter.id)),
                        icon: Ic.chevronDown,
                      ),
                    ),
            ),
            AnimatedSwitcher(
              duration: Motion.medium,
              switchInCurve: Motion.swapIn,
              switchOutCurve: Motion.swapOut,
              child: whole && timings != null
                  ? _FollowAlong(
                      key: ValueKey('follow:$surah'),
                      surah: surah,
                      timings: timings,
                      position: status.position,
                      duration: status.duration,
                    )
                  : whole
                  ? AyahCard(
                      key: ValueKey('surah:$surah'),
                      surah: surah,
                      ayah: 1,
                      to: quran.surah(surah).count,
                      size: 13,
                    )
                  : span > 1
                  ? _SurahText(
                      key: ValueKey('range:$surah'),
                      surah: surah,
                      current: ayah,
                      onAyah: (a) => ref
                          .read(quranAudioProvider)
                          .playRange(context, surah, a, quran.surah(surah).count, repeatEach: _repeat),
                    )
                  : AyahCard(key: ValueKey('$surah:$ayah'), surah: surah, ayah: ayah, size: 14, mark: true),
            ),
            if (status.error) InfoCard(color: context.tone.clayLight, child: Body(context.l.audioError, size: 10)),
            ProgressBar(progress, height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _RoundIcon(Ic.skipForward, onTap: audio.previous),
                SizedBox(width: 12.u),
                Pressable(
                  onTap: status.playing ? audio.pause : audio.play,
                  semanticLabel: status.playing ? context.l.pause : context.l.play,
                  child: Container(
                    width: 50.u,
                    height: 50.u,
                    decoration: BoxDecoration(color: context.tone.pine, shape: BoxShape.circle),
                    child: status.loading
                        ? Padding(
                            padding: EdgeInsets.all(15.u),
                            child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Icon(status.playing ? Ic.pause : Ic.play, color: Colors.white, size: 21.u),
                  ),
                ),
                SizedBox(width: 12.u),
                _RoundIcon(Ic.skipBack, onTap: audio.next),
              ],
            ),
            SizedBox(height: 4.u),
            Row(
              children: [
                if (whole)
                  Expanded(
                    child: _Control(
                      icon: Ic.repeat,
                      label: context.l.repeatAyahPick,
                      onTap: () => _pickAyahToRepeat(surah),
                    ),
                  ),
                if (!whole)
                  Expanded(
                    child: _Control(
                      icon: Ic.repeat,
                      label: context.l.repeatN(_repeat),
                      onTap: () async {
                        final next = const {1: 3, 3: 10, 10: 100, 100: 1}[_repeat]!;
                        setState(() => _repeat = next);
                        await ref.read(quranAudioProvider).playRange(context, surah, ayah, to, repeatEach: next);
                      },
                    ),
                  ),
                Expanded(
                  child: _Control(
                    icon: Ic.timer,
                    label: _sleep == null ? context.l.sleepTimer : context.l.sleepN(_sleep!),
                    onTap: () {
                      final next = const {null: 15, 15: 30, 30: 60, 60: null}[_sleep];
                      setState(() => _sleep = next);
                      audio.sleepAfter(next == null ? null : Duration(minutes: next));
                    },
                  ),
                ),
                Expanded(
                  child: _Control(
                    icon: Ic.gauge,
                    label: context.l.speedN(_speed),
                    onTap: () {
                      final next = _speed == 1.0 ? 1.25 : (_speed == 1.25 ? 0.75 : 1.0);
                      setState(() => _speed = next);
                      audio.setSpeed(next);
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

final _lastAudioProvider = storeQuery((s, _) => s.setting('last_audio'));

/// The surah's text with the verse being recited marked, moving with the
/// recording.
class _FollowAlong extends ConsumerWidget {
  const _FollowAlong({
    required this.surah,
    required this.timings,
    required this.position,
    required this.duration,
    super.key,
  });

  final int surah;
  final List<AyahTiming> timings;
  final Duration position;
  final Duration? duration;

  /// The timings are trusted when they end close to where the recording
  /// ends. When they do not (a list in seconds read as milliseconds, or kept
  /// for a slightly different edit of the file), they are stretched to fit.
  double get _scale {
    final total = duration?.inMilliseconds ?? 0;
    final end = timings.last.end.inMilliseconds;
    if (total <= 0 || end <= 0) return 1;
    final ratio = total / end;
    return ratio > 0.85 && ratio < 1.15 ? 1 : ratio;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    var current = timings.first.ayah;
    final scale = _scale;
    final at = position.inMilliseconds / scale;
    for (final t in timings) {
      if (t.start.inMilliseconds > at) break;
      current = t.ayah;
    }
    return _SurahText(surah: surah, current: current);
  }
}

/// The whole surah as one flowing text, the verse being recited marked and
/// kept in view as the recitation moves on. Tapping a verse starts from it.
class _SurahText extends ConsumerStatefulWidget {
  const _SurahText({required this.surah, required this.current, this.onAyah, super.key});

  final int surah;
  final int current;
  final void Function(int ayah)? onAyah;

  @override
  ConsumerState<_SurahText> createState() => _SurahTextState();
}

class _SurahTextState extends ConsumerState<_SurahText> {
  static const _highlight = Color(0xFFFFE08A);

  final _scroll = ScrollController();
  final _text = GlobalKey();
  final _taps = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(jump: true));
  }

  @override
  void didUpdateWidget(_SurahText old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  /// Scrolls so the marked verse sits in the upper third of the box.
  void _follow({bool jump = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final box = _text.currentContext?.findRenderObject();
    if (box is! RenderParagraph) return;
    final offset = _offsetOf(widget.current);
    if (offset == null) return;
    final rects = box.getBoxesForSelection(TextSelection(baseOffset: offset, extentOffset: offset + 1));
    if (rects.isEmpty) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (rects.first.top - viewport / 3).clamp(0.0, _scroll.position.maxScrollExtent);
    if (jump) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target, duration: Motion.medium, curve: Curves.easeOutCubic);
    }
  }

  int? _offsetOf(int ayah) {
    final quran = ref.read(contentProvider).quran;
    var offset = 0;
    for (var a = 1; a < ayah; a++) {
      offset += _verse(quran.ayah(widget.surah, a), a).length;
    }
    return offset;
  }

  TapGestureRecognizer _tap(int ayah) {
    final tap = TapGestureRecognizer()..onTap = () => widget.onAyah?.call(ayah);
    _taps.add(tap);
    return tap;
  }

  static String _verse(String text, int a) => '$text \u06DD${toArabicDigits(a)} ';

  @override
  Widget build(BuildContext context) {
    final quran = ref.watch(contentProvider).quran;
    final count = quran.surah(widget.surah).count;
    final night = isNight(context);
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final style = TextStyle(
      fontFamily: AppFonts.quran,
      height: 2.05,
      leadingDistribution: TextLeadingDistribution.even,
      fontSize: 13.5.u,
      color: night ? AppColors.nightInk : context.tone.ink,
    );
    return AppCard(
      child: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
            child: SingleChildScrollView(
              controller: _scroll,
              child: Text.rich(
                key: _text,
                TextSpan(
                  children: [
                    for (var a = 1; a <= count; a++)
                      TextSpan(
                        text: _verse(quran.ayah(widget.surah, a), a),
                        recognizer: widget.onAyah == null ? null : _tap(a),
                        style: a == widget.current
                            ? TextStyle(
                                backgroundColor: night
                                    ? _highlight.withValues(alpha: 0.35)
                                    : _highlight.withValues(alpha: 0.75),
                              )
                            : null,
                      ),
                  ],
                ),
                style: style,
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
              ),
            ),
          ),
          RefLine(context.ayahLabel(widget.surah, widget.current)),
        ],
      ),
    );
  }
}

/// Reads a queue tag: `surah:ayah` for a verse, `surah:n` for a whole-surah recording.
class _NowPlaying {
  const _NowPlaying(this.surah, this.ayah);

  final int surah;
  final int? ayah;

  static _NowPlaying? parse(String? tag) {
    final parts = tag?.split(':');
    if (parts == null || parts.length != 2) return null;
    if (parts[0] == 'surah') {
      final surah = int.tryParse(parts[1]);
      return surah == null ? null : _NowPlaying(surah, null);
    }
    final surah = int.tryParse(parts[0]);
    final ayah = int.tryParse(parts[1]);
    return surah == null || ayah == null ? null : _NowPlaying(surah, ayah);
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon(this.icon, {required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      width: 34.u,
      height: 34.u,
      decoration: BoxDecoration(color: context.tone.sage, shape: BoxShape.circle),
      child: Icon(icon, size: 15.u, color: context.tone.onSage),
    ),
  );
}

class _Control extends StatelessWidget {
  const _Control({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Column(
      children: [
        Icon(icon, size: 14.u, color: context.tone.pine),
        SizedBox(height: 2.u),
        Muted(label, size: 8.6, center: true),
      ],
    ),
  );
}

/// Khatma plan: recalculates itself, and a missed day shows no backlog.
class KhatmaScreen extends ConsumerWidget {
  const KhatmaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(khatmaProvider).valueOrNull;
    final now = DateTime.now();
    final options = [(30, context.l.oneMonth), (60, context.l.twoMonths), (180, context.l.sixMonths)];
    return AppScreen(
      title: context.l.khatmaTitle,
      children: [
        if (plan == null) ...[
          Heading(context.l.khatmaAsk, size: 13),
          for (final (days, label) in options)
            OptionTile(
              label,
              sub: context.l.pagesPerDay((604 / days).ceil()),
              onTap: () => ref.read(storeProvider).startKhatma(days),
            ),
        ] else ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Heading(context.l.khatmaToday(plan.pagesToday(now)), size: 13),
                SizedBox(height: 4.u),
                ProgressBar(plan.progress),
                SizedBox(height: 3.u),
                Muted(context.l.khatmaProgress(plan.pagesRead, plan.daysLeft(now))),
              ],
            ),
          ),
          Muted(context.l.khatmaAdjusts, center: true),
          AppButton(context.l.khatmaRead, onTap: () => openWird(context, ref)),
          AppButton(
            context.l.khatmaRestart,
            tone: ButtonTone.text,
            onTap: () => ref.read(storeProvider).startKhatma(plan.totalDays),
          ),
        ],
      ],
    );
  }
}

/// Saved verses and notes.
class SavedScreen extends ConsumerWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(bookmarksProvider).valueOrNull ?? const [];
    final notes = ref.watch(notesProvider).valueOrNull ?? const [];
    return AppScreen(
      title: context.l.savedTitle,
      children: [
        if (bookmarks.isEmpty && notes.isEmpty) EmptyNote(context.l.savedEmpty, icon: Ic.bookmark),
        for (final b in bookmarks)
          Pressable(
            onTap: () => context.push('/mushaf?surah=${b['surah']}&ayah=${b['ayah']}&visit=1'),
            child: AyahCard(surah: b['surah']! as int, ayah: b['ayah']! as int, size: 11.5),
          ),
        for (final n in notes)
          AppCard(
            onTap: () => context.push('/ayah/${n['surah']}/${n['ayah']}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Body(n['body']! as String, size: 10),
                Muted(context.ayahLabel(n['surah']! as int, n['ayah']! as int)),
              ],
            ),
          ),
      ],
    );
  }
}
