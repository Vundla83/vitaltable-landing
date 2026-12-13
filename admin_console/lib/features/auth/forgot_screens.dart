import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

const _tooMany = 'Too many tries. Wait a few minutes and try again.';

/// Asks for the email address to send a reset link to.
class ForgotScreen extends ConsumerStatefulWidget {
  const ForgotScreen({super.key});

  @override
  ConsumerState<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends ConsumerState<ForgotScreen> {
  late final _email = TextEditingController(text: ref.read(gateEmailProvider));
  final _focus = FocusNode();
  String? _error;
  String? _failure;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (!isEmail(email)) {
      setState(() => _error = GateCopy.emailFormat);
      return acFocus(_focus);
    }
    setState(() {
      _busy = true;
      _error = null;
      _failure = null;
    });
    try {
      await ref.read(authGatewayProvider).sendPasswordReset(email);
    } on AuthFailure catch (e) {
      // Only problems that are not about the address are shown; whether an
      // address belongs to an admin is never revealed.
      final message = switch (e.kind) {
        AuthFailureKind.offline => GateCopy.offline,
        AuthFailureKind.rateLimited => _tooMany,
        _ => null,
      };
      if (message != null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _failure = message;
          });
        }
        return;
      }
    }
    if (!mounted) return;
    ref.read(gateEmailProvider.notifier).state = email;
    context.go(Routes.forgotSent);
  }

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    return GateScaffold(
      title: 'Reset your password',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GateHeading(
            'Reset your password',
            lead:
                "Enter the email address you sign in with. We'll send a link "
                'to set a new password.',
          ),
          if (failure != null) ...[
            const SizedBox(height: VtSpace.x4),
            AcBanner(failure, kind: AcBannerKind.error, icon: Icons.refresh),
          ],
          const SizedBox(height: 18),
          AcTextField(
            label: 'Email address',
            controller: _email,
            focusNode: _focus,
            error: _error,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.username],
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Send reset link',
            expand: true,
            loading: _busy,
            onPressed: _submit,
          ),
          const SizedBox(height: VtSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: AcLink(
              'Back to sign in',
              onPressed: () => context.go(Routes.signIn),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Check your inbox", after a reset link was requested.
class ForgotSentScreen extends ConsumerStatefulWidget {
  const ForgotSentScreen({super.key});

  @override
  ConsumerState<ForgotSentScreen> createState() => _ForgotSentScreenState();
}

class _ForgotSentScreenState extends ConsumerState<ForgotSentScreen> {
  bool _busy = false;

  Future<void> _again() async {
    final email = ref.read(gateEmailProvider);
    if (email.isEmpty) return context.go(Routes.forgot);
    setState(() => _busy = true);
    var message = 'Sent again, if that address belongs to an admin.';
    try {
      await ref.read(authGatewayProvider).sendPasswordReset(email);
    } on AuthFailure catch (e) {
      if (e.kind == AuthFailureKind.offline) message = GateCopy.offline;
      if (e.kind == AuthFailureKind.rateLimited) message = _tooMany;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showAcSnack(message);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final email = ref.watch(gateEmailProvider);
    final body = VtText.body.copyWith(color: c.muted);
    return GateScaffold(
      title: 'Check your inbox',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AcStateBlock(
            icon: Icons.mail_outline,
            title: 'Check your inbox',
            large: true,
            padded: false,
          ),
          const SizedBox(height: VtSpace.x2),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'If '),
                TextSpan(
                  text: email.isEmpty ? 'that address' : email,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                    fontVariations: const [FontVariation('wght', 600)],
                  ),
                ),
                const TextSpan(
                  text:
                      " belongs to an admin, we've sent it a link to set a "
                      'new password. The link works once, for 1 hour.',
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: body,
          ),
          const SizedBox(height: VtSpace.x2),
          Text(
            'Nothing after a few minutes? Check your spam folder, or send it '
            'again.',
            textAlign: TextAlign.center,
            style: body,
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Back to sign in',
            expand: true,
            onPressed: () => context.go(Routes.signIn),
          ),
          const SizedBox(height: VtSpace.x2),
          AcButton(
            label: 'Send it again',
            kind: AcButtonKind.text,
            expand: true,
            loading: _busy,
            onPressed: _again,
          ),
        ],
      ),
    );
  }
}
