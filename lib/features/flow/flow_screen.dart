import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/content/content.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Opens [destination], first walking through the section's questions the first
/// time the user reaches it. Skipped questions never come back on their own.
extension SectionIntro on BuildContext {
  /// Sections whose answers shape what the screen shows. The others open
  /// straight away: their questions only delayed the reader.
  static const _shaping = {'hifz', 'childhabit'};

  Future<void> openWithIntro(WidgetRef ref, String part, String destination) async {
    if (!_shaping.contains(part)) {
      push(destination);
      return;
    }
    final seen = await ref.read(storeProvider).flag('flow_$part');
    if (!mounted) return;
    push(seen ? destination : '/flow/$part?then=${Uri.encodeComponent(destination)}');
  }
}

/// One question at a time, then a short reply with its verse or hadith.
class FlowScreen extends ConsumerStatefulWidget {
  const FlowScreen({required this.part, required this.then, this.only, super.key});

  final String part;
  final String then;
  final int? only;

  @override
  ConsumerState<FlowScreen> createState() => _FlowScreenState();
}

class _FlowScreenState extends ConsumerState<FlowScreen> {
  int _index = 0;
  bool _showingReply = false;
  final Set<String> _selected = {};

  /// How many times these questions were opened before, so replies rotate.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.only ?? 0;
    _countVisit();
  }

  Future<void> _countVisit() async {
    final store = ref.read(storeProvider);
    final key = 'flow_turn_${widget.part}';
    final turn = int.tryParse(await store.setting(key) ?? '') ?? 0;
    await store.setSetting(key, '${turn + 1}');
    if (mounted) setState(() => _turn = turn);
  }

  Future<void> _submit() async {
    final part = ref.read(contentProvider).parts[widget.part]!;
    await ref.read(storeProvider).saveAnswer(widget.part, _index, _selected.join('|'));
    if (mounted) setState(() => _showingReply = true);
    assert(part.questions.isNotEmpty);
  }

  Future<void> _next({bool skipped = false}) async {
    final part = ref.read(contentProvider).parts[widget.part]!;
    final last = widget.only != null || _index >= part.questions.length - 1;
    if (last) {
      if (widget.only == null) await ref.read(storeProvider).setFlag('flow_${widget.part}', true);
      if (mounted) context.pushReplacement(widget.then);
      return;
    }
    setState(() {
      _index++;
      _selected.clear();
      _showingReply = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final part = ref.watch(contentProvider).parts[widget.part]!;
    final question = part.questions[_index];
    return AppScreen(
      title: part.label,
      rafiq: false,
      footer:
          _showingReply
              ? AppButton(context.l.continueLabel, onTap: _next)
              : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppButton(context.l.continueLabel, onTap: _selected.isEmpty ? null : _submit),
                  AppButton(context.l.skip, tone: ButtonTone.text, onTap: () => _next(skipped: true)),
                ],
              ),
      children: [
        ProgressBar((_index + (_showingReply ? 1 : 0)) / part.questions.length, height: 4),
        AnimatedSwitcher(
          duration: Motion.medium,
          switchInCurve: Motion.swapIn,
          switchOutCurve: Motion.swapOut,
          child: _showingReply ? _reply(question) : _ask(question)),
      ],
    );
  }

  Widget _ask(FlowQuestion question) {
    return Column(
      key: ValueKey('q$_index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 6.u),
        Heading(question.text, size: 15),
        SizedBox(height: 9.u),
        for (final option in question.options)
          Padding(
            padding: EdgeInsets.only(bottom: 6.u),
            child: OptionTile(
              option,
              multi: question.multi,
              selected: _selected.contains(option),
              onTap:
                  () => setState(() {
                    if (question.multi) {
                      if (!_selected.remove(option)) _selected.add(option);
                    } else {
                      _selected
                        ..clear()
                        ..add(option);
                    }
                  }),
            ),
          ),
        Muted(context.l.noWrongAnswer, center: true),
      ],
    );
  }

  Widget _reply(FlowQuestion question) {
    final chosen = question.options.where(_selected.contains).toList();
    final lines = <String>{for (final o in chosen) ?question.replyFor(o, _turn)}.toList();
    final evidence = [for (final o in chosen) ?question.evidenceFor(o, _turn)].firstOrNull;
    return Column(
      key: ValueKey('r$_index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 26.u),
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: 6.u),
            child: Reveal(index: i, child: Heading(line, size: 14, center: true)),
          ),
        if (evidence != null) ...[
          SizedBox(height: 8.u),
          Reveal(index: lines.length + 1, child: EvidenceCard(evidence)),
        ],
      ],
    );
  }
}
