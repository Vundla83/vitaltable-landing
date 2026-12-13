import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// Email and password. The next step (code, set-up, no access) is chosen
/// by the router once the session exists.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  static const wrongDetails =
      "That email or password isn't right. Check both and try again. If "
      "you've forgotten your password, you can reset it below.";
  static const locked =
      'Too many tries. To keep the account safe, sign-in is paused for a few '
      'minutes. Try again later, or reset your password below.';

  static const notices = {
    SignInNotice.idle:
        "You were signed out because the console wasn't used for 30 minutes. "
        'Sign in to carry on where you were.',
    SignInNotice.passwordChanged:
        'Password changed. Sign in with your new password. You have been '
        'signed out on your other devices.',
    SignInNotice.signedOutEverywhere:
        'You have been signed out on all your devices.',
    SignInNotice.leftConsole:
        'You have left the console. This account can no longer sign in here.',
    SignInNotice.sessionEnded:
        'You were signed out because it has been more than 12 hours since '
        'you signed in. Sign in to carry on where you were.',
    SignInNotice.recoveryUsed:
        'Recovery code used. Your old authenticator has been removed. Sign '
        'in with your password to set up two-step sign-in again.',
  };

  /// The recovery notice, with how many codes are left when that is known.
  static String recoveryUsed(int? left) {
    final base = notices[SignInNotice.recoveryUsed]!;
    if (left == null) return base;
    return '$base You have $left recovery '
        '${left == 1 ? 'code' : 'codes'} left.'
        '${left <= 2 ? ' Get new ones in My account.' : ''}';
  }

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  late final _email = TextEditingController(text: ref.read(gateEmailProvider));
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  String? _emailError;
  String? _passwordError;
  AuthFailureKind? _failure;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    final okEmail = isEmail(email);
    final okPassword = _password.text.isNotEmpty;
    setState(() {
      _emailError = okEmail ? null : 'Enter your email address';
      _passwordError = okPassword ? null : 'Enter your password';
    });
    if (!okEmail) return acFocus(_emailFocus);
    if (!okPassword) return acFocus(_passwordFocus);

    setState(() {
      _busy = true;
      _failure = null;
    });
    ref.read(gateEmailProvider.notifier).state = email;
    try {
      await ref.read(sessionProvider).signIn(email, _password.text);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = e.kind;
      });
      if (e.kind != AuthFailureKind.offline) _password.clear();
      acFocus(
        e.kind == AuthFailureKind.rateLimited ? _emailFocus : _passwordFocus,
      );
      return;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final notice = session.notice;
    final failure = _failure;

    return GateScaffold(
      title: 'Sign in',
      band: true,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const GateHeading(
              'Sign in',
              lead: 'Only people invited by the owner can sign in here.',
            ),
            if (failure != null) ...[
              const SizedBox(height: VtSpace.x4),
              AcBanner(
                switch (failure) {
                  AuthFailureKind.wrongDetails => SignInScreen.wrongDetails,
                  AuthFailureKind.rateLimited => SignInScreen.locked,
                  AuthFailureKind.offline => GateCopy.offline,
                  _ => GateCopy.generic,
                },
                kind: AcBannerKind.error,
                icon: switch (failure) {
                  AuthFailureKind.offline => Icons.refresh,
                  AuthFailureKind.rateLimited => Icons.lock_outline,
                  _ => Icons.warning_amber_rounded,
                },
              ),
            ] else if (notice != null) ...[
              const SizedBox(height: VtSpace.x4),
              Semantics(
                liveRegion: true,
                child: AcBanner(
                  notice == SignInNotice.recoveryUsed
                      ? SignInScreen.recoveryUsed(session.recoveryLeftAfterUse)
                      : SignInScreen.notices[notice]!,
                  icon:
                      notice == SignInNotice.idle ||
                          notice == SignInNotice.sessionEnded
                      ? Icons.schedule
                      : Icons.check,
                ),
              ),
            ],
            const SizedBox(height: 18),
            AcTextField(
              label: 'Email address',
              controller: _email,
              focusNode: _emailFocus,
              error: _emailError,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
            AcTextField(
              label: 'Password',
              controller: _password,
              focusNode: _passwordFocus,
              error: _passwordError,
              obscure: true,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: VtSpace.x6),
            AcButton(
              label: 'Sign in',
              expand: true,
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: VtSpace.x2),
            Align(
              alignment: Alignment.centerLeft,
              child: AcLink(
                'Forgot your password?',
                onPressed: () {
                  ref.read(gateEmailProvider.notifier).state = _email.text
                      .trim();
                  context.go(Routes.forgot);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
