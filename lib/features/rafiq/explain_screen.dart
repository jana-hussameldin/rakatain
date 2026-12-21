import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/rafiq/rafiq_stream.dart';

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
  String _answer = '';
  bool _waiting = true;
  bool _failed = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _explain());
  }

  Future<void> _explain() async {
    final run = ++_run;
    setState(() {
      _answer = '';
      _waiting = true;
      _failed = false;
    });
    final store = ref.read(storeProvider);
    if (!await store.flag('rafiq_ai', fallback: true)) {
      if (mounted) {
        setState(() {
          _waiting = false;
          _failed = true;
        });
      }
      return;
    }
    final device = await rafiqDeviceId(store);
    if (!mounted) return;
    var painted = '';
    var done = false;
    // No app map and no personal day: the question is the same for everyone,
    // so the answer can be shared from the server's cache.
    await for (final event in askRafiq(
      text: context.l.explainHadithAsk(widget.citation, widget.text),
      history: const [],
      map: const [],
      me: '',
      device: device,
      token: rafiqAccessToken(),
    )) {
      if (!mounted || run != _run) return;
      switch (event) {
        case RafiqDelta(text: final chunk):
          painted += chunk;
          setState(() {
            _waiting = false;
            _answer = withoutMarkers(painted);
          });
        case RafiqReset():
          painted = '';
          setState(() => _answer = '');
        case RafiqDone(:final answer):
          done = true;
          setState(() {
            _waiting = false;
            _answer = answer.reply.isEmpty ? withoutMarkers(painted) : answer.reply;
          });
        case RafiqFailure():
          break;
      }
    }
    if (!mounted || run != _run) return;
    setState(() {
      _waiting = false;
      _failed = !done && _answer.trim().length < 40;
    });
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
      SectionLabel(context.l.explainByRafiq),
      if (_waiting)
        Row(
          children: [
            const RafiqArt(size: 30, mood: RafiqMood.thinking),
            SizedBox(width: 6.u),
            Expanded(child: Muted(context.l.rafiqSearching)),
          ],
        )
      else if (_failed)
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Body(context.l.explainFailed, size: 10),
              SizedBox(height: 6.u),
              AppButton(context.l.retry, tone: ButtonTone.soft, onTap: _explain),
            ],
          ),
        )
      else
        AppCard(child: Body(_answer, size: 10.5)),
      if (!_waiting && !_failed) ...[
        Muted(context.l.explainNote, size: 8.8, center: true),
        AppButton(
          context.l.rafiqAskMore,
          tone: ButtonTone.soft,
          onTap: () => context.push('/rafiq'),
        ),
      ],
    ],
  );
}
