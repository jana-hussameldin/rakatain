import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/broadcasts.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Shown on the home screen until the newest broadcast is dismissed.
class BroadcastHomeCard extends ConsumerWidget {
  const BroadcastHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(unseenBroadcastProvider).valueOrNull;
    return AnimatedSize(
      duration: Motion.medium,
      curve: Curves.easeOut,
      child: item == null ? const SizedBox(width: double.infinity) : _BroadcastCard(item: item, onHome: true),
    );
  }
}

class _BroadcastCard extends ConsumerWidget {
  const _BroadcastCard({required this.item, this.onHome = false});

  final Broadcast item;
  final bool onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final night = isNight(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FeatureArt(item.isDua ? Ic.heartHandshake : Ic.messageCircle, size: 10),
              SizedBox(width: 6.u),
              Expanded(
                child: Heading(
                  item.title ?? (item.isDua ? context.l.broadcastDuaTitle : context.l.broadcastMessageTitle),
                  size: 10.5,
                ),
              ),
              Muted(dayLabel(context, item.createdAt), size: 8.5),
            ],
          ),
          SizedBox(height: 8.u),
          Text(
            item.body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.naskh,
              fontSize: 13.u,
              height: 1.9,
              color: night ? AppColors.nightInk : context.tone.ink,
            ),
          ),
          if (item.source != null) RefLine(item.source!),
          if (onHome) ...[
            SizedBox(height: 8.u),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    item.isDua ? context.l.broadcastAmeen : context.l.broadcastGotIt,
                    tone: ButtonTone.soft,
                    onTap: () => markBroadcastsSeen(ref, item),
                  ),
                ),
                SizedBox(width: 6.u),
                Expanded(
                  child: AppButton(
                    context.l.broadcastAll,
                    tone: ButtonTone.outline,
                    onTap: () => context.push('/messages'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String dayLabel(BuildContext context, DateTime at) {
  final days = DateTime.now().difference(at.toLocal()).inDays;
  if (days <= 0) return context.l.today;
  if (days == 1) return context.l.yesterday;
  return context.l.daysAgo(days);
}

class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(broadcastsProvider);
    final offline = ref.watch(accountServiceProvider).status == AccountStatus.offline;
    final admin = ref.watch(isAdminProvider).valueOrNull ?? false;
    return AppScreen(
      title: context.l.messagesTitle,
      trailing: admin
          ? BarIcon(Ic.plus, label: context.l.settingsBroadcast, onTap: () => context.push('/admin/broadcast'))
          : null,
      children: [
        if (admin)
          AppCard(
            onTap: () => context.push('/admin/stats'),
            child: Row(
              children: [
                FeatureArt(Ic.gauge, size: 9),
                SizedBox(width: 6.u),
                Expanded(child: Heading(context.l.adminDashTitle, size: 10.5)),
                Icon(Ic.chevronLeft, size: 12.u, color: context.tone.muted),
              ],
            ),
          ),
        if (admin)
          AppCard(
            onTap: () => context.push('/admin/notices'),
            child: Row(
              children: [
                FeatureArt(Ic.bellRing, size: 9),
                SizedBox(width: 6.u),
                Expanded(child: Heading(context.l.curatedTitle, size: 10.5)),
                Icon(Ic.chevronLeft, size: 12.u, color: context.tone.muted),
              ],
            ),
          ),
        if (offline)
          EmptyNote(context.l.messagesOffline, icon: Ic.messageCircle)
        else
          ...switch (list) {
            AsyncData(:final value) when value.isEmpty => [EmptyNote(context.l.messagesEmpty, icon: Ic.messageCircle)],
            AsyncData(:final value) => [
              for (final item in value) _BroadcastCard(item: item),
            ],
            AsyncError() => [EmptyNote(context.l.messagesError, icon: Ic.messageCircle)],
            _ => [const VerseLoader()],
          },
      ],
    );
  }
}

/// Admin only. The server checks the role again; this screen is only offered
/// to accounts listed as admins.
class BroadcastComposeScreen extends ConsumerStatefulWidget {
  const BroadcastComposeScreen({super.key});

  @override
  ConsumerState<BroadcastComposeScreen> createState() => _BroadcastComposeScreenState();
}

class _BroadcastComposeScreenState extends ConsumerState<BroadcastComposeScreen> {
  final _body = TextEditingController();
  final _source = TextEditingController();
  final _title = TextEditingController();
  final _to = TextEditingController();
  String _kind = 'dua';
  bool _email = false;
  bool _schedule = false;
  bool _busy = false;

  @override
  void dispose() {
    _body.dispose();
    _source.dispose();
    _title.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = context.l;
    final confirmed = await showAppSheet<bool>(
      context,
      (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(l.broadcastConfirmTitle),
          SizedBox(height: 6.u),
          Body(
            _to.text.trim().isNotEmpty
                ? l.broadcastConfirmOne(_to.text.trim())
                : (_email ? l.broadcastConfirmEmail : l.broadcastConfirmApp),
            size: 10,
          ),
          SizedBox(height: 10.u),
          AppButton(l.broadcastSend, onTap: () => Navigator.of(sheet).pop(true)),
          SizedBox(height: 6.u),
          AppButton(l.cancel, tone: ButtonTone.text, onTap: () => Navigator.of(sheet).pop(false)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    Map<String, dynamic>? res;
    try {
      res = await ref.read(accountServiceProvider).callFunction('broadcast', {
        'action': 'send',
        'kind': _kind,
        'title': _title.text.trim(),
        'body': _body.text.trim(),
        'source': _source.text.trim(),
        'email': _email,
        'to': _to.text.trim(),
      });
    } on Exception {
      res = null;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (res != null && res['error'] == 'recipient') {
      showNote(context, l.broadcastNoSuchUser);
      return;
    }
    if (res == null || res['id'] == null) {
      final reason = res?['error'];
      showNote(context, reason == null ? l.broadcastFailed : l.broadcastFailedWhy('$reason'));
      return;
    }
    ref.invalidate(broadcastsProvider);
    final note = switch (res['email']) {
      'sent' => l.broadcastSentEmail(res['emailed'] as int? ?? 0),
      'not_configured' => l.broadcastSentNoEmail,
      _ => l.broadcastSent,
    };
    showNote(context, note);
    if (_schedule) {
      context.pushReplacement(
        Uri(
          path: '/admin/notices/edit',
          queryParameters: {
            'body': _body.text.trim(),
            if (_title.text.trim().isNotEmpty) 'title': _title.text.trim(),
            if (_source.text.trim().isNotEmpty) 'source': _source.text.trim(),
          },
        ).toString(),
      );
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(isAdminProvider).valueOrNull ?? false;
    final ready = _body.text.trim().isNotEmpty && !_busy;
    final preview = Broadcast(
      id: 'preview',
      kind: _kind,
      title: _title.text.trim().isEmpty ? null : _title.text.trim(),
      body: _body.text.trim().isEmpty ? context.l.broadcastPreviewEmpty : _body.text.trim(),
      source: _source.text.trim().isEmpty ? null : _source.text.trim(),
      createdAt: DateTime.now(),
    );
    if (!admin) {
      return AppScreen(
        title: context.l.broadcastTitle,
        children: [EmptyNote(context.l.broadcastNotAdmin, icon: Ic.lock)],
      );
    }
    return AppScreen(
      title: context.l.broadcastTitle,
      footer: AppButton(context.l.broadcastSend, busy: _busy, onTap: ready ? _send : null),
      children: [
        Muted(context.l.broadcastIntro, size: 10),
        Wrap(
          spacing: 5.u,
          runSpacing: 6.u,
          children: [
            Pill(context.l.broadcastKindDua, selected: _kind == 'dua', onTap: () => setState(() => _kind = 'dua')),
            Pill(
              context.l.broadcastKindMessage,
              selected: _kind == 'message',
              onTap: () => setState(() => _kind = 'message'),
            ),
          ],
        ),
        TextField(
          controller: _to,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.broadcastToHint),
        ),
        Muted(context.l.broadcastToNote, size: 9),
        TextField(
          controller: _title,
          maxLength: 80,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.broadcastTitleHint),
        ),
        TextField(
          controller: _body,
          minLines: 3,
          maxLines: 8,
          maxLength: 1200,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.broadcastBodyHint),
        ),
        TextField(
          controller: _source,
          maxLength: 160,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: context.l.broadcastSourceHint),
        ),
        OptionTile(
          context.l.broadcastByEmail,
          sub: context.l.broadcastByEmailSub,
          multi: true,
          selected: _email,
          onTap: () => setState(() => _email = !_email),
        ),
        OptionTile(
          context.l.broadcastSchedule,
          sub: context.l.broadcastScheduleSub,
          multi: true,
          selected: _schedule,
          onTap: () => setState(() => _schedule = !_schedule),
        ),
        SectionLabel(context.l.broadcastPreview),
        _BroadcastCard(item: preview),
      ],
    );
  }
}
