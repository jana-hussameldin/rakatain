import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/data/app_store.dart';
import 'package:rakatain/core/domain/address.dart';
import 'package:rakatain/core/domain/arabic.dart';
import 'package:rakatain/core/domain/prayer_schedule.dart';
import 'package:rakatain/core/platform/reminders.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/format.dart';
import 'package:rakatain/core/ui/ui.dart';

/// The attempts ladder for the fajr alarm.
class AlarmSetupScreen extends ConsumerStatefulWidget {
  const AlarmSetupScreen({this.next, super.key});

  final String? next;

  @override
  ConsumerState<AlarmSetupScreen> createState() => _AlarmSetupScreenState();
}

class _AlarmSetupScreenState extends ConsumerState<AlarmSetupScreen> {
  bool _enabled = true;
  bool _verify = true;
  bool _firm = true;
  String _voice = 'female';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(storeProvider);
    final enabled = await store.flag('fajr_alarm', fallback: true);
    final verify = await store.flag('fajr_verify', fallback: true);
    final firm = await store.flag('fajr_firm', fallback: true);
    final voice = await store.setting('fajr_voice') ?? 'female';
    if (mounted)
      setState(() {
        _enabled = enabled;
        _verify = verify;
        _firm = firm;
        _voice = voice;
      });
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final store = ref.read(storeProvider);
    final l = context.l;
    await store.setFlag('fajr_alarm', _enabled);
    await store.setFlag('fajr_verify', _verify);
    await store.setFlag('fajr_firm', _firm);
    await store.setSetting('fajr_voice', _voice);
    await ref.read(remindersProvider).planFajrAlarm(ref.read(scheduleProvider), l);
    if (!mounted) return;
    setState(() => _busy = false);
    if (widget.next != null) {
      context.pushReplacement(widget.next!);
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedule = ref.watch(scheduleProvider);
    final now = DateTime.now();
    var day = schedule.day(now);
    if (day.fajr.isBefore(now)) day = schedule.day(now.add(const Duration(days: 1)));
    final labels = [
      context.l.attempt1,
      context.l.attempt2,
      context.l.attempt3,
      context.l.attempt4,
      context.l.attempt5,
    ];
    return AppScreen(
      title: context.l.alarmTitle,
      rafiq: false,
      footer: AppButton(context.l.save, busy: _busy, onTap: _save),
      children: [
        if (ref.watch(isWebProvider)) InfoCard(color: context.tone.amberLight, child: Body(context.l.webNoAlarm, size: 10)),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Heading(context.l.fajrAt(clock(day.fajr)))),
            SizedBox(width: 6.u),
            Muted(context.l.sunriseAt(clock(day.sunrise)), size: 10),
          ],
        ),
        AppCard(
          child: Column(
            children: [
              for (var i = 0; i < Reminders.fajrAttempts.length; i++)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3.u),
                  child: Row(
                    children: [
                      Container(
                        width: 7.u,
                        height: 7.u,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == 0 ? context.tone.pine : context.tone.outline,
                        ),
                      ),
                      SizedBox(width: 7.u),
                      SizedBox(
                        width: 34.u,
                        child: Text(
                          clock(day.fajr.add(Duration(minutes: Reminders.fajrAttempts[i]))),
                          style: TextStyle(fontSize: 10.5.u, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(child: Muted(labels[i], size: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        _SwitchRow(
          label: context.l.alarmEnabled,
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        SectionLabel(context.l.alarmVoice),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          children: [
            Pill(
              context.l.voiceFemale,
              selected: _voice == 'female',
              onTap: () => setState(() => _voice = 'female'),
            ),
            Pill(
              context.l.voiceMale,
              selected: _voice == 'male',
              onTap: () => setState(() => _voice = 'male'),
            ),
          ],
        ),
        _SwitchRow(
          label: context.l.alarmVerify,
          value: _verify,
          onChanged: (v) => setState(() => _verify = v),
        ),
        _SwitchRow(label: context.l.alarmFirm, value: _firm, onChanged: (v) => setState(() => _firm = v)),
        Muted(context.l.alarmRotation),
        AppButton(
          context.l.alarmBuddyOpen,
          tone: ButtonTone.soft,
          icon: Ic.users,
          onTap: () => context.push('/alarm/buddy'),
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Body(label, size: 10)),
      Transform.scale(
        scale: 0.85,
        child: Switch(value: value, activeTrackColor: context.tone.pine, onChanged: onChanged),
      ),
    ],
  );
}

String wakeLine(WidgetRef ref, Profile? profile, int seed) {
  final lines = (ref.read(contentProvider).messages['wake'] as List).cast<String>();
  return fillAddress(lines[seed % lines.length], name: profile?.name, female: profile?.isFemale ?? false);
}

/// Shown when the alarm fires, full screen and in night colors.
class AlarmRingScreen extends ConsumerStatefulWidget {
  const AlarmRingScreen({this.alarmId, this.attempt = 0, super.key});

  final int? alarmId;
  final int attempt;

  @override
  ConsumerState<AlarmRingScreen> createState() => _AlarmRingScreenState();
}

class _AlarmRingScreenState extends ConsumerState<AlarmRingScreen> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);
  String? _line;
  late final VoiceService _voice;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(voiceServiceProvider);
    _speak();
  }

  Future<void> _speak() async {
    final profile = await ref.read(storeProvider).activeProfile();
    if (!mounted) return;
    final used = int.tryParse(await ref.read(storeProvider).setting('wake_seed') ?? '') ?? 0;
    final line = wakeLine(ref, profile, used);
    await ref.read(storeProvider).setSetting('wake_seed', '${used + 1}');
    if (!mounted) return;
    setState(() => _line = line);
    await ref.read(voiceServiceProvider).speak(line);
  }

  @override
  void dispose() {
    _pulse.dispose();
    unawaited(_voice.stop());
    super.dispose();
  }

  Future<void> _awake() async {
    if (widget.alarmId != null) await ref.read(alarmServiceProvider).stop(widget.alarmId!);
    final store = ref.read(storeProvider);
    await store.logEvent('fajr_awake');
    final verify = await store.flag('fajr_verify', fallback: true);
    if (!mounted) return;
    final l = context.l;
    if (verify) {
      await ref
          .read(alarmServiceProvider)
          .schedule(
            AlarmRequest(
              id: NoticeIds.fajrAlarm + 9,
              at: store.now.add(const Duration(minutes: 5)),
              title: l.noticeFajrTitle,
              body: l.noticeFajrBody,
            ),
          );
    }
    if (mounted) context.go(verify ? '/alarm/verify' : '/alarm/after');
  }

  Future<void> _snooze() async {
    if (widget.alarmId != null) await ref.read(alarmServiceProvider).stop(widget.alarmId!);
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return AppScreen(
      night: true,
      showBar: false,
      rafiq: false,
      scroll: false,
      children: [
        const Spacer(),
        Text(
          clock(now),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 44.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
        ),
        Muted(context.l.alarmAttempt(widget.attempt + 1), size: 10.5, center: true),
        SizedBox(height: 14.u),
        ScaleTransition(
          scale: Tween(
            begin: 0.96,
            end: 1.04,
          ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
          child: Center(
            child: Container(
              width: 74.u,
              height: 74.u,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.nightSurface,
                border: Border.all(color: context.tone.amber, width: 2),
              ),
              child: Icon(Ic.sunrise, size: 32.u, color: AppColors.amberLight),
            ),
          ),
        ),
        SizedBox(height: 14.u),
        Text(
          _line ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15.u,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: AppColors.nightInk,
          ),
        ),
        const Spacer(),
        AppButton(context.l.imAwake, onTap: _awake),
        SizedBox(height: 4.u),
        AppButton(context.l.snooze, tone: ButtonTone.text, onTap: _snooze),
        SizedBox(height: 10.u),
      ],
    );
  }
}

/// Confirms the user is really up by saying the waking supplication.
class AlarmVerifyScreen extends ConsumerStatefulWidget {
  const AlarmVerifyScreen({super.key});

  @override
  ConsumerState<AlarmVerifyScreen> createState() => _AlarmVerifyScreenState();
}

class _AlarmVerifyScreenState extends ConsumerState<AlarmVerifyScreen> {
  bool _listening = false;

  Future<void> _confirmed() async {
    await ref.read(alarmServiceProvider).cancel(NoticeIds.fajrAlarm + 9);
    if (mounted) context.go('/alarm/after');
  }

  Future<void> _listen() async {
    final speech = ref.read(speechServiceProvider);
    if (!await speech.available()) {
      if (mounted) showNote(context, context.l.micUnavailable);
      return;
    }
    setState(() => _listening = true);
    final target = skeleton(ref.read(contentProvider).hadith['wake']!.text).split(' ').take(2).join(' ');
    await speech.listen(
      onResult: (words, done) {
        if (skeleton(words).contains(target)) {
          unawaited(speech.stop());
          unawaited(_confirmed());
        } else if (done && mounted) {
          setState(() => _listening = false);
          if (words.isEmpty) noteSpeechMiss(context, speech.lastMiss);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeProfileProvider).valueOrNull;
    final name = profile?.name;
    return AppScreen(
      night: true,
      showBar: false,
      rafiq: false,
      scroll: false,
      children: [
        const Spacer(),
        Text(
          name == null ? context.l.stillAwake : context.l.stillAwakeNamed(name),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
        ),
        SizedBox(height: 6.u),
        Muted(context.l.sayDua, size: 10.5, center: true),
        SizedBox(height: 10.u),
        const HadithCard('wake', size: 13),
        SizedBox(height: 8.u),
        Muted(context.l.verifyNote, center: true),
        const Spacer(),
        AppButton(
          _listening ? context.l.listening : context.l.sayItNow,
          icon: Ic.mic,
          onTap: _listening ? null : _listen,
        ),
        SizedBox(height: 4.u),
        AppButton(context.l.cantSpeak, tone: ButtonTone.text, onTap: _confirmed),
        SizedBox(height: 10.u),
      ],
    );
  }
}

/// Short path from waking to logging the prayer.
class AlarmAfterScreen extends ConsumerStatefulWidget {
  const AlarmAfterScreen({super.key});

  @override
  ConsumerState<AlarmAfterScreen> createState() => _AlarmAfterScreenState();
}

class _AlarmAfterScreenState extends ConsumerState<AlarmAfterScreen> {
  final Set<int> _done = {};

  Future<void> _prayed() async {
    final store = ref.read(storeProvider);
    final profile = await store.activeProfile();
    if (profile != null) await store.logPrayer(profile.id, store.now, Prayer.fajr.index, PrayerState.onTime);
    final count = await store.fajrCount();
    if (!mounted) return;
    context.go(count > 0 && count % 3 == 0 ? '/prayer/next-step' : '/home');
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(activeProfileProvider).valueOrNull;
    final schedule = ref.watch(scheduleProvider);
    final now = DateTime.now();
    final left = schedule.day(now).sunrise.difference(now);
    final name = profile?.name;
    final steps = [context.l.afterDhikr, context.l.afterWudu, context.l.afterPrayed];
    return AppScreen(
      night: true,
      showBar: false,
      rafiq: false,
      footer: AppButton(context.l.actionPrayed, onTap: _prayed),
      children: [
        SizedBox(height: 18.u),
        Text(
          name == null ? context.l.aroseGeneric : context.l.aroseNamed(name),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16.u, fontWeight: FontWeight.w700, color: AppColors.nightInk),
        ),
        const HadithCard('dhimma', size: 13),
        Muted(context.l.dhimmaNote, center: true),
        for (var i = 0; i < steps.length; i++)
          OptionTile(
            steps[i],
            multi: true,
            selected: _done.contains(i),
            onTap: () => setState(() => _done.contains(i) ? _done.remove(i) : _done.add(i)),
          ),
        if (!left.isNegative) Muted(context.l.toSunrise(durationText(context, left)), center: true),
      ],
    );
  }
}

/// The contact only ever receives one call-me request.
class AlarmBuddyScreen extends ConsumerStatefulWidget {
  const AlarmBuddyScreen({super.key});

  @override
  ConsumerState<AlarmBuddyScreen> createState() => _AlarmBuddyScreenState();
}

class _AlarmBuddyScreenState extends ConsumerState<AlarmBuddyScreen> {
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    ref.read(storeProvider).setting('buddy_name').then((v) {
      if (v != null && mounted) _name.text = v;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    if (_name.text.trim().isEmpty) return;
    final invitation = context.l.buddyInvite;
    await ref.read(storeProvider).setSetting('buddy_name', _name.text.trim());
    await ref.read(externalServiceProvider).share(invitation);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(activeProfileProvider).valueOrNull?.name ?? context.l.someoneYouKnow;
    return AppScreen(
      title: context.l.alarmBuddyOpen,
      rafiq: false,
      footer: AppButton(context.l.buddySend, onTap: _invite),
      children: [
        Body(context.l.buddyBody),
        TextField(
          controller: _name,
          maxLength: 24,
          decoration: InputDecoration(hintText: context.l.buddyHint, counterText: ''),
        ),
        SectionLabel(context.l.buddyMessageLabel),
        InfoCard(child: Body(context.l.buddyMessage(me), size: 10)),
        SectionLabel(context.l.buddyWhen),
        Body(context.l.buddyAfterLast, size: 10),
        Muted(context.l.buddyPrivacy),
        Muted(context.l.buddyNeedsAccount),
      ],
    );
  }
}
