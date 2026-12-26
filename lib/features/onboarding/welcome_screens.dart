import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';
import 'package:rakatain/features/onboarding/sign_in.dart';

class LogoMark extends StatelessWidget {
  const LogoMark({this.size = 64, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size.u * 0.22),
    child: Image.asset('assets/brand/logo.png', width: size.u, height: size.u, semanticLabel: context.l.appName),
  );
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(14.u),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Reveal(child: Center(child: QuranText(ref.watch(contentProvider).quran.ayah(1, 1), size: 13))),
              SizedBox(height: 14.u),
              const Reveal(index: 1, child: Center(child: LogoMark(size: 84))),
              SizedBox(height: 12.u),
              Reveal(index: 2, child: Heading(context.l.appName, size: 24, center: true)),
              SizedBox(height: 4.u),
              Reveal(
                index: 3,
                child: Text(
                  context.l.tagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.u, fontWeight: FontWeight.w600, color: context.tone.amber),
                ),
              ),
              SizedBox(height: 8.u),
              Reveal(index: 4, child: Muted(context.l.welcomeBody, size: 11, center: true)),
              const Spacer(),
              AppButton(context.l.start, onTap: () => context.push('/signup')),
              SizedBox(height: 4.u),
              AppButton(
                context.l.haveAccount,
                tone: ButtonTone.text,
                onTap: () => context.push('/signup/email?existing=1'),
              ),
              // No account, no email: the reader starts at once, and everything
              // they do is kept on this phone under their own name.
              AppButton(
                context.l.continueOnDevice,
                tone: ButtonTone.text,
                onTap: () async {
                  final store = ref.read(storeProvider);
                  await store.setSetting('signup_mode', 'quick');
                  await store.setSetting('next_intake_at', store.now.add(const Duration(hours: 48)).toIso8601String());
                  if (context.mounted) context.push('/audience');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SignupScreen extends ConsumerWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(accountServiceProvider).status == AccountStatus.offline;
    return AppScreen(
      title: context.l.signupTitle,
      rafiq: false,
      gap: 7,
      children: [
        Heading(context.l.signupHow, size: 15),
        AppCard(
          onTap: () => context.push('/signup/email'),
          child: Row(
            children: [
              FeatureArt(Ic.zap, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.signupQuick), Muted(context.l.signupQuickBody)],
                ),
              ),
            ],
          ),
        ),
        AppCard(
          onTap: () async {
            await ref.read(storeProvider).setSetting('signup_mode', 'full');
            if (context.mounted) context.push('/audience');
          },
          child: Row(
            children: [
              FeatureArt(Ic.clipboardList, size: 12),
              SizedBox(width: 8.u),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Heading(context.l.signupFull), Muted(context.l.signupFullBody)],
                ),
              ),
            ],
          ),
        ),
        if (!offline) ...[Center(child: Muted(context.l.or)), const SocialSignIn()],
        Muted(context.l.agreeTerms, size: 9, center: true),
      ],
    );
  }
}

class EmailScreen extends ConsumerWidget {
  const EmailScreen({this.existing = false, super.key});

  final bool existing;

  Future<void> _finish(BuildContext context, WidgetRef ref, String email) async {
    final store = ref.read(storeProvider);
    await store.setSetting('email', email);
    await store.setFlag('email_verified', true);
    final next = await landingAfterSignIn(ref);
    if (next == '/audience') {
      await store.setSetting('signup_mode', 'quick');
      await store.setSetting('next_intake_at', store.now.add(const Duration(hours: 48)).toIso8601String());
    }
    if (context.mounted) context.go(next);
  }

  Future<void> _deviceOnly(BuildContext context, WidgetRef ref) async {
    final store = ref.read(storeProvider);
    await store.setSetting('signup_mode', 'quick');
    await store.setSetting('next_intake_at', store.now.add(const Duration(hours: 48)).toIso8601String());
    if (context.mounted) context.go('/audience');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(accountServiceProvider).status == AccountStatus.offline;
    return AppScreen(
      title: existing ? context.l.signIn : context.l.signupQuick,
      rafiq: false,
      children: [
        Heading(context.l.emailAsk, size: 15),
        if (offline)
          InfoCard(child: Body(context.l.accountOffline, size: 10))
        else ...[
          EmailPasswordForm(onVerified: (email) => _finish(context, ref, email)),
          Muted(context.l.emailWhy),
          if (existing) ...[Center(child: Muted(context.l.or)), const SocialSignIn()],
        ],
        if (!existing) ...[
          InfoCard(child: Body(context.l.emailLater, size: 10)),
          AppButton(
            context.l.continueOnDevice,
            tone: offline ? ButtonTone.primary : ButtonTone.text,
            onTap: () => _deviceOnly(context, ref),
          ),
        ],
      ],
    );
  }
}

class AudienceScreen extends ConsumerStatefulWidget {
  const AudienceScreen({super.key});

  @override
  ConsumerState<AudienceScreen> createState() => _AudienceScreenState();
}

class _AudienceScreenState extends ConsumerState<AudienceScreen> {
  static final _validPhone = RegExp(r'^\+?\d{8,15}$');

  final _name = TextEditingController();
  final _phone = TextEditingController();
  String _gender = 'm';
  bool _withChild = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String get _phoneDigits => _phone.text.replaceAll(RegExp(r'[\s-]'), '');

  /// The phone is optional: someone who starts without an account is not
  /// asked for anything beyond a name.
  bool get _ready => _name.text.trim().isNotEmpty && (_phoneDigits.isEmpty || _validPhone.hasMatch(_phoneDigits));

  Future<void> _next() async {
    final store = ref.read(storeProvider);
    final name = _name.text.trim();
    if (!_ready) return;
    await store.saveAdult(name: name, gender: _gender);
    if (_phoneDigits.isNotEmpty) await store.setSetting('phone', _phoneDigits);
    unawaited(ref.read(accountServiceProvider).saveContact(name: name, phone: _phoneDigits));
    final quick = await store.setting('signup_mode') == 'quick';
    if (!mounted) return;
    if (_withChild) {
      context.push('/child/add?after=${quick ? 'permissions' : 'intake'}');
    } else {
      context.push(quick ? '/permissions' : '/intake');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScreen(
      rafiq: false,
      footer: ListenableBuilder(
        listenable: Listenable.merge([_name, _phone]),
        builder: (context, _) => AppButton(context.l.next, onTap: _ready ? _next : null),
      ),
      children: [
        Heading(context.l.audienceTitle, size: 15),
        Muted(context.l.audienceBody, size: 10),
        OptionTile(context.l.audienceSelf, selected: !_withChild, onTap: () => setState(() => _withChild = false)),
        OptionTile(context.l.audienceFamily, selected: _withChild, onTap: () => setState(() => _withChild = true)),
        Muted(context.l.audienceNote),
        SectionLabel(context.l.audienceNameLabel),
        TextField(
          controller: _name,
          maxLength: 24,
          decoration: InputDecoration(hintText: context.l.audienceNameHint, counterText: ''),
        ),
        Wrap(
          spacing: 6.u,
          runSpacing: 6.u,
          children: [
            Pill(context.l.genderMale, selected: _gender == 'm', onTap: () => setState(() => _gender = 'm')),
            Pill(context.l.genderFemale, selected: _gender == 'f', onTap: () => setState(() => _gender = 'f')),
          ],
        ),
        Muted(context.l.audienceGenderWhy),
        SectionLabel(context.l.audiencePhoneLabel),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textDirection: TextDirection.ltr,
          maxLength: 18,
          decoration: InputDecoration(hintText: '01012345678', counterText: ''),
        ),
        Muted(context.l.audiencePhoneWhy),
      ],
    );
  }
}
