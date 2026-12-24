import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/reciters.dart';
import 'package:rakatain/core/data/saved_audio.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/quran/quran_common.dart';

final _savedAudioProvider = storeQuery((s, _) => SavedAudio.read(s));
final _appSavedProvider = FutureProvider.autoDispose((ref) => ref.read(offlineStoreProvider).appSaved());

/// On the web the app keeps its own offline copy without being asked, a
/// little after it opens, so it starts with no connection the next time.
/// Turning the copy off on the offline screen stops this.
final keepAppOfflineProvider = FutureProvider<void>((ref) async {
  final offline = ref.read(offlineStoreProvider);
  if (!offline.appNeedsSaving) return;
  await Future<void>.delayed(const Duration(seconds: 20));
  try {
    if (await ref.read(storeProvider).setting('offline_app_auto') == 'off') return;
    if (await offline.appSaved()) return;
    await offline.saveApp();
  } on Object {
    // Tried again on the next launch.
  }
});

final _juzAmma = [for (var s = 78; s <= 114; s++) s];
const _favourites = [18, 32, 36, 56, 67];

/// Saving downloads four verses at a time: fast on a good line, and a single
/// failure stops the surah without leaving it marked as saved.
const _parallel = 4;

class OfflineScreen extends ConsumerStatefulWidget {
  const OfflineScreen({super.key});

  @override
  ConsumerState<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends ConsumerState<OfflineScreen> {
  int? _surah;
  int _done = 0;
  int _total = 0;
  bool _stop = false;
  bool _savingApp = false;

  bool get _busy => _surah != null || _savingApp;

  List<String> _urls(Reciter reciter, int surah) {
    final quran = ref.read(contentProvider).quran;
    return [for (var a = 1; a <= quran.surah(surah).count; a++) reciter.urlFor(quran.absolute(surah, a))];
  }

  Future<void> _save(Reciter reciter, List<int> surahs) async {
    final store = ref.read(storeProvider);
    final offline = ref.read(offlineStoreProvider);
    _stop = false;
    try {
      for (final surah in surahs) {
        if (_stop || !mounted) break;
        if ((await SavedAudio.read(store)).has(reciter.id, surah)) continue;
        final urls = _urls(reciter, surah);
        setState(() {
          _surah = surah;
          _done = 0;
          _total = urls.length;
        });
        final parts = [
          for (var i = 0; i < _parallel; i++) [for (var j = i; j < urls.length; j += _parallel) urls[j]],
        ];
        await Future.wait([
          for (final part in parts)
            if (part.isNotEmpty)
              offline.saveAudio(
                part,
                onProgress: (_) {
                  if (mounted) setState(() => _done++);
                },
              ),
        ]);
        await (await SavedAudio.read(store)).toggled(reciter.id, surah, saved: true).write(store);
      }
    } on Object {
      if (mounted) showNote(context, context.l.offlineFailed);
    } finally {
      if (mounted) setState(() => _surah = null);
    }
  }

  Future<void> _remove(Reciter reciter, int surah) async {
    final name = ref.read(contentProvider).quran.surah(surah).name;
    final sure = await showAppSheet<bool>(
      context,
      (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(context.l.offlineRemoveAsk(name), size: 13),
          SizedBox(height: 8.u),
          AppButton(context.l.offlineRemove, onTap: () => Navigator.pop(context, true)),
          AppButton(context.l.cancel, tone: ButtonTone.text, onTap: () => Navigator.pop(context, false)),
        ],
      ),
    );
    if (sure != true) return;
    final store = ref.read(storeProvider);
    await (await SavedAudio.read(store)).toggled(reciter.id, surah, saved: false).write(store);
    await ref.read(offlineStoreProvider).removeAudio(_urls(reciter, surah));
  }

  Future<void> _saveApp() async {
    unawaited(ref.read(storeProvider).setSetting('offline_app_auto', 'on'));
    setState(() {
      _savingApp = true;
      _done = 0;
      _total = 0;
    });
    try {
      await ref
          .read(offlineStoreProvider)
          .saveApp(
            onProgress: (done, total) {
              if (mounted) {
                setState(() {
                  _done = done;
                  _total = total;
                });
              }
            },
          );
    } on Object {
      if (mounted) showNote(context, context.l.offlineFailed);
    } finally {
      if (mounted) setState(() => _savingApp = false);
      ref.invalidate(_appSavedProvider);
    }
  }

  Future<void> _removeApp() async {
    await ref.read(storeProvider).setSetting('offline_app_auto', 'off');
    await ref.read(offlineStoreProvider).removeApp();
    ref.invalidate(_appSavedProvider);
  }

  @override
  Widget build(BuildContext context) {
    final reciter = ref.watch(reciterProvider).valueOrNull;
    final saved = ref.watch(_savedAudioProvider).valueOrNull;
    if (reciter == null || saved == null) return const LoadingScreen();
    final quran = ref.watch(contentProvider).quran;
    final mine = saved.surahs(reciter.id);
    return AppScreen(
      title: context.l.offlineTitle,
      rafiq: false,
      children: [
        Body(context.l.offlineIntro, size: 10),
        if (ref.read(offlineStoreProvider).appNeedsSaving)
          _appCard(context)
        else
          InfoCard(child: Body(context.l.offlineBundled, size: 10)),
        SectionLabel(context.l.offlineAudioLabel(reciterName(context, reciter.id))),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Heading(context.l.offlineAudioCount(digits(mine.length)), size: 10.5)),
                  if (!_busy)
                    AppButton(
                      context.l.offlineChangeReciter,
                      tone: ButtonTone.text,
                      onTap: () => context.push('/reciters'),
                    ),
                ],
              ),
              SizedBox(height: 4.u),
              ProgressBar(mine.length / 114),
              if (_surah != null) ...[
                SizedBox(height: 6.u),
                _progress(
                  context,
                  '${quran.surah(_surah!).name} · ${context.l.offlineSaving(digits(_done), digits(_total))}',
                ),
              ],
            ],
          ),
        ),
        for (final (label, surahs) in [
          (context.l.offlineJuzAmma, _juzAmma),
          (context.l.offlineFavourites, _favourites),
          (context.l.offlineAllSurahs, [for (var s = 1; s <= 114; s++) s]),
        ])
          if (!surahs.every(mine.contains))
            AppButton(
              label,
              icon: Ic.download,
              tone: ButtonTone.soft,
              onTap: _busy ? null : () => _save(reciter, surahs),
            ),
        SizedBox(height: 4.u),
        for (final info in quran.surahs)
          _SurahRow(
            name: info.name,
            number: info.number,
            saved: mine.contains(info.number),
            active: _surah == info.number,
            onSave: _busy ? null : () => _save(reciter, [info.number]),
            onRemove: _busy ? null : () => _remove(reciter, info.number),
          ),
      ],
    );
  }

  Widget _appCard(BuildContext context) {
    final saved = ref.watch(_appSavedProvider).valueOrNull ?? false;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                saved ? Ic.circleCheck : Ic.wifiOff,
                size: 14.u,
                color: saved ? context.tone.pine : context.tone.muted,
              ),
              SizedBox(width: 8.u),
              Expanded(child: Heading(context.l.offlineAppLabel, size: 10.5)),
              if (saved) Muted(context.l.offlineAppSaved),
            ],
          ),
          SizedBox(height: 3.u),
          Muted(context.l.offlineAppSub),
          SizedBox(height: 6.u),
          if (_savingApp)
            _progress(context, context.l.offlineSaving(digits(_done), _total == 0 ? '…' : digits(_total)))
          else ...[
            AppButton(
              saved ? context.l.offlineAppRefresh : context.l.offlineAppSave,
              icon: Ic.download,
              tone: saved ? ButtonTone.outline : ButtonTone.primary,
              onTap: _busy ? null : _saveApp,
            ),
            if (saved) AppButton(context.l.offlineAppRemove, tone: ButtonTone.text, onTap: _busy ? null : _removeApp),
          ],
        ],
      ),
    );
  }

  Widget _progress(BuildContext context, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Muted(label)),
          if (_surah != null) AppButton(context.l.offlineStop, tone: ButtonTone.text, onTap: () => _stop = true),
        ],
      ),
      SizedBox(height: 3.u),
      ProgressBar(_total == 0 ? 0 : _done / _total, height: 4),
    ],
  );
}

class _SurahRow extends StatelessWidget {
  const _SurahRow({
    required this.name,
    required this.number,
    required this.saved,
    required this.active,
    required this.onSave,
    required this.onRemove,
  });

  final String name;
  final int number;
  final bool saved;
  final bool active;
  final VoidCallback? onSave;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: saved ? onRemove : onSave,
    child: Row(
      children: [
        SizedBox(width: 22.u, child: Muted(digits(number), center: true)),
        SizedBox(width: 6.u),
        Expanded(child: Heading(name, size: 10.5)),
        if (active)
          SizedBox.square(dimension: 13.u, child: const CircularProgressIndicator(strokeWidth: 1.6))
        else if (saved) ...[
          Muted(context.l.offlineSaved),
          SizedBox(width: 6.u),
          Icon(Ic.trash, size: 13.u, color: context.tone.muted),
        ] else
          Icon(Ic.download, size: 14.u, color: onSave == null ? context.tone.line : context.tone.pine),
      ],
    ),
  );
}
