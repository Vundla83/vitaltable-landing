import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// Signing in with a saved recovery code instead of the authenticator.
/// Using one removes the authenticator, so set-up follows straight away.
class RecoveryScreen extends ConsumerStatefulWidget {
  const RecoveryScreen({super.key});

  static const incomplete = 'Enter the whole code, for example k7mp-29xd.';
  static const refused =
      "That code has already been used, or isn't one of yours. Try another "
      'one.';
  static const locked =
      'Too many wrong codes. To keep the account safe, this step is paused '
      'for a few minutes. Try again later.';

  @override
  ConsumerState<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends ConsumerState<RecoveryScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _fail(String message) {
    setState(() {
      _busy = false;
      _error = message;
    });
    acFocus(_focus);
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (code.length < 8) return _fail(RecoveryScreen.incomplete);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider).useRecoveryCode(code);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      return _fail(switch (e.code) {
        'offline' => GateCopy.offline,
        'rate_limited' => RecoveryScreen.locked,
        'server' => GateCopy.generic,
        _ => RecoveryScreen.refused,
      });
    } on AuthFailure catch (e) {
      if (!mounted) return;
      return _fail(
        e.kind == AuthFailureKind.offline ? GateCopy.offline : GateCopy.generic,
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return GateScaffold(
      title: 'Use a recovery code',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GateHeading(
            'Use a recovery code',
            lead:
                'Type one of the recovery codes you saved when you set up '
                'two-step sign-in. Each code works once.',
          ),
          const SizedBox(height: 18),
          AcTextField(
            label: 'Recovery code',
            controller: _code,
            focusNode: _focus,
            error: _error,
            autofocus: true,
            placeholder: 'For example k7mp-29xd',
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Continue',
            expand: true,
            loading: _busy,
            onPressed: _submit,
          ),
          const SizedBox(height: VtSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: AcLink(
              'Use my authenticator app instead',
              onPressed: () => context.go(Routes.code),
            ),
          ),
          const SizedBox(height: 14),
          const AcBanner(
            'Ask the owner to reset your two-step sign-in from the Admins '
            'page. If you are the owner, recovery codes are the only way '
            'back in.',
            lead: 'No phone and no recovery codes?',
          ),
        ],
      ),
    );
  }
}
