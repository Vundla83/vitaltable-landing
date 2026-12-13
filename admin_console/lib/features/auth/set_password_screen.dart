import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/config.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// Where the link in a reset email ("Set a new password") or an invite
/// email ("Welcome") lands. The person is already signed in by the link.
///
/// A reset for someone who has two-step sign-in asks for a code before the
/// new password is saved.
class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({super.key, required this.invite});

  final bool invite;

  static const nameMissing = 'Enter your name.';
  static const tooShort = 'Use at least 12 characters.';
  static const mismatch =
      "The two passwords don't match. Type the same password in both boxes.";
  static const weak =
      'Choose a stronger password. A few unrelated words is a good choice.';
  static const same =
      'That is the password you already have. Choose a different one.';
  static const linkGone =
      'This link has already been used or is too old. Go back to sign in '
      'and ask for a new one.';
  static const failed = "We couldn't save your password. Try again.";

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  final _name = TextEditingController();
  final _a = TextEditingController();
  final _b = TextEditingController();
  final _code = TextEditingController();
  final _nameFocus = FocusNode();
  final _aFocus = FocusNode();
  final _bFocus = FocusNode();
  final _codeFocus = FocusNode();
  bool _show = false;
  bool _busy = false;
  bool _codeStep = false;
  String? _error;
  int _bad = -1;

  @override
  void dispose() {
    for (final c in [_name, _a, _b, _code]) {
      c.dispose();
    }
    for (final f in [_nameFocus, _aFocus, _bFocus, _codeFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  void _fail(String message, {int field = -1, FocusNode? focus}) {
    setState(() {
      _busy = false;
      _error = message;
      _bad = field;
    });
    acFocus(focus);
  }

  /// The message under the form refers to what was typed before.
  void _edited(String _) {
    if (_error != null || _bad != -1) {
      setState(() {
        _error = null;
        _bad = -1;
      });
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final session = ref.read(sessionProvider);
    final auth = ref.read(authGatewayProvider);

    if (widget.invite && _name.text.trim().isEmpty) {
      return _fail(SetPasswordScreen.nameMissing, field: 0, focus: _nameFocus);
    }
    if (_a.text.length < ConsoleConfig.minPasswordLength) {
      return _fail(SetPasswordScreen.tooShort, field: 1, focus: _aFocus);
    }
    if (_a.text != _b.text) {
      return _fail(SetPasswordScreen.mismatch, field: 2, focus: _bFocus);
    }

    // Supabase will not change the password of someone with two-step
    // sign-in until this session has passed it.
    if (auth.hasVerifiedFactor && !auth.aal2) {
      if (!_codeStep) {
        setState(() {
          _codeStep = true;
          _error = null;
          _bad = -1;
        });
        acFocus(_codeFocus);
        return;
      }
      final code = _code.text.replaceAll(RegExp(r'\D'), '');
      if (code.length != 6) {
        return _fail(GateCopy.codeFormat, field: 3, focus: _codeFocus);
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await auth.verifyTotp(code);
      } on AuthFailure catch (e) {
        if (mounted) {
          _fail(GateCopy.codeFailure(e), field: 3, focus: _codeFocus);
        }
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _bad = -1;
    });
    try {
      await auth.updatePassword(
        _a.text,
        name: widget.invite ? _name.text.trim() : null,
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      return _fail(switch (e.kind) {
        AuthFailureKind.weakPassword => SetPasswordScreen.weak,
        AuthFailureKind.samePassword => SetPasswordScreen.same,
        AuthFailureKind.sessionGone => SetPasswordScreen.linkGone,
        AuthFailureKind.offline => GateCopy.offline,
        _ => SetPasswordScreen.failed,
      }, focus: _aFocus);
    }

    if (widget.invite) {
      // On to two-step set-up; the router takes it from here.
      session.clearLink();
    } else {
      try {
        await session.signOut(
          notice: SignInNotice.passwordChanged,
          everywhere: true,
        );
      } on AuthFailure {
        // Signed out on this device all the same.
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _backToSignIn() async {
    try {
      await ref.read(sessionProvider).signOut();
    } on AuthFailure {
      // Signed out on this device all the same.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final session = ref.watch(sessionProvider);
    final invite = widget.invite;
    final email = session.email ?? '';
    final role = session.me?.role ?? AdminRole.viewer;
    final error = _error;
    final muted = VtText.body.copyWith(color: c.muted);
    TextSpan bold(String text) => TextSpan(
      text: text,
      style: TextStyle(
        color: c.ink,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
      ),
    );

    if (_codeStep) {
      return GateScaffold(
        title: 'Enter your code',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const GateHeading(
              'Enter your 6-digit code',
              lead:
                  'To save your new password, type the code your '
                  'authenticator app shows for VitalTable.',
            ),
            const SizedBox(height: 18),
            AcCodeField(
              label: 'Code from your authenticator app',
              controller: _code,
              focusNode: _codeFocus,
              error: error,
              autofocus: true,
              onCompleted: (_) => _submit(),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: VtSpace.x6),
            AcButton(
              label: 'Save new password',
              expand: true,
              loading: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: VtSpace.x2),
            Align(
              alignment: Alignment.centerLeft,
              child: AcLink('Back to sign in', onPressed: _backToSignIn),
            ),
          ],
        ),
      );
    }

    return GateScaffold(
      title: invite ? 'Welcome' : 'Set a new password',
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            GateHeading(
              invite
                  ? 'Welcome to the VitalTable console'
                  : 'Set a new password',
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: invite
                    ? [
                        const TextSpan(text: 'You were invited as '),
                        bold(email),
                        TextSpan(
                          text:
                              ', as ${role == AdminRole.viewer ? 'a Viewer' : 'an ${role.label}'}. '
                              'Add your name and choose a password. Next you '
                              'will set up two-step sign-in, which everyone '
                              'uses.',
                        ),
                      ]
                    : [
                        const TextSpan(text: 'For '),
                        bold(email),
                        const TextSpan(
                          text:
                              '. Choosing a new password signs you out on '
                              'your other devices. Your two-step sign-in '
                              'stays as it is.',
                        ),
                      ],
              ),
              style: muted,
            ),
            if (invite) ...[
              const SizedBox(height: 18),
              AcTextField(
                label: 'Your name',
                onChanged: _edited,
                controller: _name,
                focusNode: _nameFocus,
                invalid: _bad == 0,
                maxLength: 60,
                autofillHints: const [AutofillHints.name],
                onSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: 18),
            AcTextField(
              label: 'New password',
              onChanged: _edited,
              controller: _a,
              focusNode: _aFocus,
              invalid: _bad == 1,
              obscure: !_show,
              hint:
                  'At least 12 characters. A few unrelated words is a good '
                  'choice.',
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
            AcTextField(
              label: 'Type it again',
              onChanged: _edited,
              controller: _b,
              focusNode: _bFocus,
              invalid: _bad == 2,
              obscure: !_show,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 6),
            AcCheckbox(
              label: 'Show passwords',
              value: _show,
              onChanged: (v) => setState(() => _show = v),
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              AcErrorText(error),
            ],
            const SizedBox(height: VtSpace.x6),
            AcButton(
              label: invite
                  ? 'Continue to two-step set-up'
                  : 'Save new password',
              expand: true,
              loading: _busy,
              onPressed: _submit,
            ),
            if (!invite) ...[
              const SizedBox(height: VtSpace.x2),
              Align(
                alignment: Alignment.centerLeft,
                child: AcLink('Back to sign in', onPressed: _backToSignIn),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
