import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// The second step of sign-in: a code from the authenticator app. The form
/// sends itself when the sixth digit arrives.
class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key});

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> {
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
    _code.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _code.text.length,
    );
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) return _fail(GateCopy.codeFormat);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authGatewayProvider).verifyTotp(code);
    } on AuthFailure catch (e) {
      if (mounted) _fail(GateCopy.codeFailure(e));
      return;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return GateScaffold(
      title: 'Enter your code',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GateHeading(
            'Enter your 6-digit code',
            lead:
                'Open your authenticator app and type the code it shows for '
                'VitalTable. The code changes every 30 seconds.',
          ),
          const SizedBox(height: 18),
          AcCodeField(
            label: 'Code from your authenticator app',
            controller: _code,
            focusNode: _focus,
            error: _error,
            autofocus: true,
            onCompleted: (_) => _submit(),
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
              'Use a recovery code instead',
              onPressed: () => context.go(Routes.recovery),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: AcLink(
              'Sign in as someone else',
              onPressed: () async {
                try {
                  await ref.read(sessionProvider).signOut();
                } on AuthFailure {
                  // Signed out on this device all the same.
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
