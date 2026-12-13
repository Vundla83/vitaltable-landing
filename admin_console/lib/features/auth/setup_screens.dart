import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import 'gate_scaffold.dart';

/// Two-step set-up, step 1: scan the QR code and confirm a first code.
/// There is no way past this screen except finishing it or signing out.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  static const wrongCode =
      "That code isn't right. Check you scanned the code above, wait for the "
      'next code in the app and try again.';
  static const lead =
      'Everyone signs in to the console with two steps: a password, then a '
      'code from an authenticator app. An authenticator app is a free app on '
      'your phone that shows a new 6-digit code every 30 seconds. Google '
      'Authenticator, Microsoft Authenticator, 1Password and Authy all work.';
  static const afterRecovery =
      'Your recovery code was accepted and your old authenticator has been '
      'removed. Set up two-step sign-in on the phone you have now.';

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  TotpEnrollment? _enrollment;
  bool _enrollFailed = false;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _enroll();
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _enroll() async {
    setState(() => _enrollFailed = false);
    try {
      final e = await ref.read(authGatewayProvider).enrollTotp();
      if (mounted) setState(() => _enrollment = e);
    } on AuthFailure {
      if (mounted) setState(() => _enrollFailed = true);
    }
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
    final enrollment = _enrollment;
    if (_busy || enrollment == null) return;
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) return _fail(GateCopy.codeFormat);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider)
          .confirmEnrollment(enrollment.factorId, code);
    } on AuthFailure catch (e) {
      if (mounted) {
        _fail(GateCopy.codeFailure(e, wrong: SetupScreen.wrongCode));
      }
      return;
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final session = ref.watch(sessionProvider);
    final enrollment = _enrollment;
    final firstTime = !(session.me?.isActive ?? false);
    final strong = VtText.label.copyWith(color: c.ink, height: 1.5);

    Widget step(int n, Widget child) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 22, child: Text('$n.', style: strong)),
        Expanded(child: child),
      ],
    );

    return GateScaffold(
      title: 'Set up two-step sign-in',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          GateHeading(
            'Set up two-step sign-in',
            lead: '${firstTime ? 'Step 1 of 2. ' : ''}${SetupScreen.lead}',
          ),
          if (session.cameFromRecovery) ...[
            const SizedBox(height: VtSpace.x4),
            const AcBanner(SetupScreen.afterRecovery, icon: Icons.check),
          ],
          const SizedBox(height: 18),
          step(
            1,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Open your authenticator app and scan this code.',
                  style: strong,
                ),
                if (enrollment != null)
                  TotpSetupView(enrollment)
                else if (_enrollFailed) ...[
                  const SizedBox(height: VtSpace.x2),
                  const AcErrorText(
                    "We couldn't start set-up. Check your internet "
                    'connection and try again.',
                  ),
                  AcLink('Try again', onPressed: _enroll),
                ] else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Semantics(
                      label: 'Loading',
                      child: CircularProgressIndicator(color: c.brand),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          step(
            2,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Text(
                    'Type the 6-digit code the app shows.',
                    style: strong,
                  ),
                ),
                const SizedBox(height: VtSpace.x2),
                AcCodeField(
                  label: 'Type the 6-digit code the app shows.',
                  showLabel: false,
                  controller: _code,
                  focusNode: _focus,
                  error: _error,
                  onCompleted: (_) => _submit(),
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
          const SizedBox(height: VtSpace.x6),
          AcButton(
            label: 'Confirm code',
            expand: true,
            loading: _busy,
            onPressed: enrollment == null ? null : _submit,
          ),
          const SizedBox(height: VtSpace.x2),
          Align(
            alignment: Alignment.centerLeft,
            child: AcLink(
              'Sign out and finish later',
              onPressed: () async {
                try {
                  await session.signOut();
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

/// Two-step set-up, step 2: the recovery codes, shown once. The only way
/// on is to tick "I've saved these codes".
class SetupCodesScreen extends ConsumerStatefulWidget {
  const SetupCodesScreen({super.key});

  @override
  ConsumerState<SetupCodesScreen> createState() => _SetupCodesScreenState();
}

class _SetupCodesScreenState extends ConsumerState<SetupCodesScreen> {
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    // Arrived without codes in hand (a reload part-way through set-up):
    // ask the server to finish, which issues them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = ref.read(sessionProvider);
      if (session.pendingCodes == null) session.completeSetup();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final session = ref.watch(sessionProvider);
    final codes = session.pendingCodes;

    if (codes == null) {
      return GateScaffold(
        title: 'Save your recovery codes',
        child: session.setupFailed
            ? AcStateBlock(
                icon: Icons.refresh,
                error: true,
                large: true,
                padded: false,
                title: "We couldn't finish set-up",
                text:
                    'Your authenticator app is connected, but we could not '
                    'get your recovery codes. Check your internet connection '
                    'and try again.',
                action: AcButton(
                  label: 'Try again',
                  icon: Icons.refresh,
                  onPressed: session.completeSetup,
                ),
              )
            : Center(
                child: Semantics(
                  label: 'Loading',
                  liveRegion: true,
                  child: CircularProgressIndicator(color: c.brand),
                ),
              ),
      );
    }

    return GateScaffold(
      title: 'Save your recovery codes',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GateHeading(
            'Save your recovery codes',
            lead:
                'Step 2 of 2. If you lose your phone, one of these codes gets '
                'you in instead. Each works once. We show them only now, so '
                'keep them somewhere safe, such as a password manager or a '
                'printed page.',
          ),
          const SizedBox(height: VtSpace.x4),
          RecoveryCodesView(codes),
          const SizedBox(height: 14),
          const AcBanner(
            'Without your phone and these codes you are locked out for good. '
            'Admins and Viewers who lose both can ask the owner to reset '
            'them.',
            kind: AcBannerKind.caution,
            lead: 'If you are the owner, nobody can reset this for you.',
          ),
          const SizedBox(height: 14),
          AcCheckbox(
            label: "I've saved these codes",
            value: _saved,
            onChanged: (v) => setState(() => _saved = v),
          ),
          const SizedBox(height: VtSpace.x4),
          AcButton(
            label: 'Continue to the console',
            expand: true,
            onPressed: _saved
                ? () {
                    session.acknowledgeCodes();
                    showAcSnack(
                      'Two-step sign-in is on. Welcome to the console.',
                    );
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
