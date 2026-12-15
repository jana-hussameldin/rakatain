import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rakatain/app/providers.dart';
import 'package:rakatain/core/platform/services.dart';
import 'package:rakatain/core/ui/ui.dart';

/// Email sign-in with a one-time code. The address only counts as the user's
/// once the code is confirmed, and repeated wrong codes lock the field briefly
/// on top of the server-side rate limit.
class EmailCodeForm extends ConsumerStatefulWidget {
  const EmailCodeForm({required this.onVerified, this.initialEmail, this.lockEmail = false, super.key});

  final Future<void> Function(String email) onVerified;
  final String? initialEmail;
  final bool lockEmail;

  @override
  ConsumerState<EmailCodeForm> createState() => _EmailCodeFormState();
}

class _EmailCodeFormState extends ConsumerState<EmailCodeForm> {
  static final _validEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  static const _codeLength = 6;
  static const _resendAfter = 60;
  static const _maxWrong = 5;

  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  bool _busy = false;
  String? _sentTo;
  int _wrong = 0;
  int _wait = 0;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    _email.dispose();
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _countdown() {
    _ticker?.cancel();
    setState(() => _wait = _resendAfter);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _wait <= 1) {
        t.cancel();
        if (mounted) setState(() => _wait = 0);
        return;
      }
      setState(() => _wait--);
    });
  }

  Future<void> _send() async {
    final email = _email.text.trim().toLowerCase();
    if (!_validEmail.hasMatch(email)) {
      showNote(context, context.l.emailInvalid);
      return;
    }
    final l = context.l;
    setState(() => _busy = true);
    final result = await ref.read(accountServiceProvider).sendEmailCode(email);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case CodeResult.accepted:
        _code.clear();
        setState(() {
          _sentTo = email;
          _wrong = 0;
        });
        _countdown();
      case CodeResult.tooMany:
        showNote(context, l.codeTooMany);
      case CodeResult.wrong:
        showNote(context, l.emailInvalid);
      case CodeResult.expired || CodeResult.failed:
        showNote(context, l.networkError);
    }
  }

  Future<void> _verify() async {
    final email = _sentTo;
    final code = _code.text;
    if (email == null || _busy || code.length != _codeLength) return;
    if (_wrong >= _maxWrong) {
      showNote(context, context.l.codeTooMany);
      return;
    }
    final l = context.l;
    setState(() => _busy = true);
    final result = await ref.read(accountServiceProvider).verifyEmailCode(email, code);
    if (!mounted) return;
    switch (result) {
      case CodeResult.accepted:
        await widget.onVerified(email);
        if (mounted) setState(() => _busy = false);
        return;
      case CodeResult.wrong:
        _wrong++;
        showNote(context, _wrong >= _maxWrong ? l.codeTooMany : l.codeWrong);
      case CodeResult.expired:
        showNote(context, l.codeExpired);
      case CodeResult.tooMany:
        _wrong = _maxWrong;
        showNote(context, l.codeTooMany);
      case CodeResult.failed:
        showNote(context, l.networkError);
    }
    _code.clear();
    setState(() => _busy = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codeFocus.requestFocus();
    });
  }

  void _changeEmail() {
    _ticker?.cancel();
    _code.clear();
    setState(() {
      _sentTo = null;
      _wait = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sentTo = _sentTo;
    return AnimatedSwitcher(
      duration: Motion.medium,
      switchInCurve: Motion.swapIn,
      switchOutCurve: Motion.swapOut,
      child:
          sentTo == null
              ? Column(
                key: const ValueKey('email'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _email,
                    enabled: !widget.lockEmail && !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    autocorrect: false,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(hintText: 'name@example.com'),
                  ),
                  SizedBox(height: 8.u),
                  AppButton(context.l.sendCode, busy: _busy, onTap: _send),
                ],
              )
              : Column(
                key: const ValueKey('code'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Body(context.l.codeSentTo, size: 11),
                  Text(
                    sentTo,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 12.u, fontWeight: FontWeight.w600, color: context.tone.pineText),
                  ),
                  Muted(context.l.codeSpamHint, size: 10),
                  SizedBox(height: 6.u),
                  TextField(
                    controller: _code,
                    focusNode: _codeFocus,
                    autofocus: true,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(_codeLength),
                    ],
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 18.u, letterSpacing: 6.u, fontWeight: FontWeight.w600),
                    onChanged: (v) {
                      if (v.length == _codeLength) _verify();
                    },
                    decoration: InputDecoration(hintText: context.l.codeHint, hintTextDirection: TextDirection.rtl),
                  ),
                  SizedBox(height: 8.u),
                  AppButton(context.l.confirm, busy: _busy, onTap: _verify),
                  AppButton(
                    _wait > 0 ? context.l.codeResendIn(_wait) : context.l.codeResend,
                    tone: ButtonTone.text,
                    onTap: _wait > 0 || _busy ? null : _send,
                  ),
                  if (!widget.lockEmail)
                    AppButton(context.l.changeEmail, tone: ButtonTone.text, onTap: _busy ? null : _changeEmail),
                ],
              ),
    );
  }
}

/// Email and password sign-in for builds without an outgoing mail service.
/// The first sign-in with an address creates its account.
class EmailPasswordForm extends ConsumerStatefulWidget {
  const EmailPasswordForm({required this.onVerified, this.initialEmail, super.key});

  final Future<void> Function(String email) onVerified;
  final String? initialEmail;

  @override
  ConsumerState<EmailPasswordForm> createState() => _EmailPasswordFormState();
}

class _EmailPasswordFormState extends ConsumerState<EmailPasswordForm> {
  static final _validEmail = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  static const _minLength = 6;

  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim().toLowerCase();
    final password = _password.text;
    final l = context.l;
    if (!_validEmail.hasMatch(email)) {
      showNote(context, l.emailInvalid);
      return;
    }
    if (password.length < _minLength) {
      showNote(context, l.passwordShort);
      return;
    }
    setState(() => _busy = true);
    final result = await ref.read(accountServiceProvider).signInWithPassword(email, password);
    if (!mounted) return;
    switch (result) {
      case CodeResult.accepted:
        await widget.onVerified(email);
      case CodeResult.wrong:
        showNote(context, l.passwordWrong);
      case CodeResult.tooMany:
        showNote(context, l.codeTooMany);
      case CodeResult.expired || CodeResult.failed:
        showNote(context, l.networkError);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgot() async {
    final email = _email.text.trim().toLowerCase();
    final l = context.l;
    if (!_validEmail.hasMatch(email)) {
      showNote(context, l.passwordForgotEmail);
      return;
    }
    setState(() => _busy = true);
    final sent = await ref.read(accountServiceProvider).sendPasswordReset(email);
    if (!mounted) return;
    setState(() => _busy = false);
    showNote(context, sent ? l.passwordResetSent : l.networkError);
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'name@example.com'),
          ),
          SizedBox(height: 6.u),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: _hidden,
            autofillHints: const [AutofillHints.password],
            autocorrect: false,
            enableSuggestions: false,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: context.l.passwordHint,
              hintTextDirection: TextDirection.rtl,
              suffixIcon: IconButton(
                icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            ),
          ),
          SizedBox(height: 8.u),
          AppButton(context.l.signIn, busy: _busy, onTap: _submit),
          AppButton(context.l.passwordForgot, tone: ButtonTone.text, onTap: _busy ? null : _forgot),
        ],
      ),
    );
  }
}

/// Where to go once an account is confirmed: pulls the account's data first,
/// so a returning user lands on their own profiles instead of a fresh setup.
Future<String> landingAfterSignIn(WidgetRef ref) async {
  try {
    await ref.read(syncServiceProvider).run().timeout(const Duration(seconds: 15));
  } on TimeoutException {
    // Slow network: setup continues and sync finishes in the background.
  }
  final store = ref.read(storeProvider);
  if ((await store.profiles()).isEmpty) return '/audience';
  return await store.flag('onboarded') ? '/who' : '/permissions';
}

/// Google and Apple sign-in. The provider page opens outside the app, so the
/// screen waits for the session to arrive before moving on.
class SocialSignIn extends ConsumerStatefulWidget {
  const SocialSignIn({super.key});

  /// Apple sign-in needs a paid Apple developer account behind it, so the
  /// button only shows in builds where it has been set up.
  static const appleEnabled = bool.fromEnvironment('APPLE_SIGN_IN');

  @override
  ConsumerState<SocialSignIn> createState() => _SocialSignInState();
}

class _SocialSignInState extends ConsumerState<SocialSignIn> {
  StreamSubscription<AccountStatus>? _changes;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _changes = ref.read(accountServiceProvider).changes.listen(_onStatus);
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _onStatus(AccountStatus status) async {
    if (status != AccountStatus.signedIn || _done || !mounted) return;
    _done = true;
    final account = ref.read(accountServiceProvider);
    final store = ref.read(storeProvider);
    final email = account.email;
    if (email != null) await store.setSetting('email', email);
    await store.setFlag('email_verified', true);
    final next = await landingAfterSignIn(ref);
    if (mounted) context.go(next);
  }

  Future<void> _start(Future<bool> Function(AccountService) open) async {
    final account = ref.read(accountServiceProvider);
    if (account.status == AccountStatus.offline) {
      showNote(context, context.l.accountOffline);
      return;
    }
    final l = context.l;
    setState(() => _busy = true);
    final shown = await open(account);
    if (!mounted) return;
    if (!shown) {
      setState(() => _busy = false);
      showNote(context, l.signInFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Without a backend these buttons could only fail, so they are not offered.
    if (ref.read(accountServiceProvider).status == AccountStatus.offline) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          context.l.continueGoogle,
          tone: ButtonTone.outline,
          onTap: _busy ? null : () => _start((a) => a.signInWithGoogle()),
        ),
        if (SocialSignIn.appleEnabled) ...[
          SizedBox(height: 6.u),
          AppButton(
            context.l.continueApple,
            tone: ButtonTone.outline,
            onTap: _busy ? null : () => _start((a) => a.signInWithApple()),
          ),
        ],
      ],
    );
  }
}

/// Reached from a password reset link: the reader is signed in and picks a
/// new password.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l;
    if (_password.text.length < 6) {
      showNote(context, l.passwordShort);
      return;
    }
    setState(() => _busy = true);
    final saved = await ref.read(accountServiceProvider).updatePassword(_password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    showNote(context, saved ? l.passwordChanged : l.networkError);
    if (saved) context.go('/home');
  }

  @override
  Widget build(BuildContext context) => AppScreen(
    title: context.l.passwordNewTitle,
    children: [
      Muted(context.l.passwordNewBody, size: 10),
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        textDirection: TextDirection.ltr,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(hintText: context.l.passwordHint, hintTextDirection: TextDirection.rtl),
      ),
      AppButton(context.l.save, busy: _busy, onTap: _save),
    ],
  );
}
