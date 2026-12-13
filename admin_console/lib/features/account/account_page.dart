import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/config.dart';
import '../../app/nav.dart';
import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../auth/gate_scaffold.dart';

/// My account: the signed-in admin's own name and how they sign in. Every
/// role, Viewer included, can use everything here.
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  static const codeFormat = 'Enter the 6-digit code, using numbers only.';

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _nameFocus = FocusNode();
  String? _nameError;
  bool _savingName = false;
  String? _loadedName;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  SessionController get _session => ref.read(sessionProvider);

  Future<void> _saveName() async {
    final me = _session.me;
    if (me == null || _savingName) return;
    final name = _name.text.trim();
    setState(() => _nameError = name.isEmpty ? 'Enter your name' : null);
    if (name.isEmpty) return acFocus(_nameFocus);
    if (name == me.name) return showAcSnack('Your name is already saved.');
    setState(() => _savingName = true);
    try {
      final data = await ref.read(adminApiProvider).call<Json>('me.update', {
        'name': name,
      });
      _loadedName = name;
      _session.setMe(Me.fromJson(data));
      showAcSnack('Name saved.');
    } on ApiFailure catch (e) {
      final reload = failureNeedsReload(e);
      showAcSnack(
        failureText(e, "We couldn't save your name."),
        actionLabel: reload ? 'Reload' : 'Try again',
        onAction: reload ? _session.reloadMe : _saveName,
      );
    }
    if (mounted) setState(() => _savingName = false);
  }

  /// Checks a typed code against the working authenticator, turning every
  /// problem into an in-dialog message.
  Future<void> _checkCode(String raw) async {
    final code = raw.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const AcDialogError(AccountPage.codeFormat);
    }
    try {
      await ref.read(authGatewayProvider).verifyTotp(code);
    } on AuthFailure catch (e) {
      throw AcDialogError(GateCopy.codeFailure(e));
    }
  }

  Future<void> _changePassword() async {
    final auth = ref.read(authGatewayProvider);
    final old = TextEditingController();
    final a = TextEditingController();
    final b = TextEditingController();
    final done = await showAcDialog<bool>(
      context,
      title: 'Change your password',
      okLabel: 'Change password',
      failureMessage: "We couldn't change your password.",
      builder: (context, dialog) => AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AcTextField(
              label: 'Current password',
              controller: old,
              obscure: true,
              autofocus: true,
              autofillHints: const [AutofillHints.password],
            ),
            const SizedBox(height: 18),
            AcTextField(
              label: 'New password',
              controller: a,
              obscure: true,
              hint: 'At least 12 characters.',
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 18),
            AcTextField(
              label: 'Type the new password again',
              controller: b,
              obscure: true,
              autofillHints: const [AutofillHints.newPassword],
              onSubmitted: (_) => dialog.submit(),
            ),
          ],
        ),
      ),
      onOk: (dialog) async {
        if (old.text.isEmpty) {
          throw const AcDialogError('Enter your current password.');
        }
        if (a.text.length < ConsoleConfig.minPasswordLength) {
          throw const AcDialogError(
            'Use at least 12 characters for the new password.',
          );
        }
        if (a.text != b.text) {
          throw const AcDialogError("The two new passwords don't match.");
        }
        try {
          await auth.checkPassword(old.text);
        } on AuthFailure catch (e) {
          if (e.kind == AuthFailureKind.wrongDetails) {
            throw const AcDialogError("That isn't your current password.");
          }
          if (e.kind == AuthFailureKind.rateLimited) {
            throw const AcDialogError(
              'Too many tries. Wait a few minutes and try again.',
            );
          }
          rethrow;
        }
        try {
          await auth.updatePassword(a.text);
        } on AuthFailure catch (e) {
          if (e.kind == AuthFailureKind.weakPassword) {
            throw const AcDialogError(
              'Choose a stronger password. A few unrelated words is a good '
              'choice.',
            );
          }
          if (e.kind == AuthFailureKind.samePassword) {
            throw const AcDialogError(
              'That is the password you already have. Choose a different '
              'one.',
            );
          }
          rethrow;
        }
        try {
          await auth.signOutOthers();
        } on AuthFailure {
          // The password is changed; other sessions end when they expire.
        }
        return true;
      },
    );
    if (done == true) {
      showAcSnack('Password changed. Your other devices have been signed out.');
    }
  }

  Future<void> _movePhone() async {
    final auth = ref.read(authGatewayProvider);
    final oldCode = TextEditingController();
    final enrollment = await showAcDialog<TotpEnrollment>(
      context,
      title: 'Move to a new phone',
      okLabel: 'Continue',
      failureMessage: "We couldn't start the move. Your old phone still works.",
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "First, show it's you. Type the code from the authenticator app "
            'on your current phone.',
          ),
          const SizedBox(height: 18),
          AcCodeField(
            label: 'Current 6-digit code',
            controller: oldCode,
            autofocus: true,
            onSubmitted: (_) => dialog.submit(),
          ),
          const SizedBox(height: VtSpace.x3),
          Text(
            "Don't have the old phone? Sign out, then choose \"Use a "
            'recovery code instead" when you sign in.',
            style: VtText.caption,
          ),
        ],
      ),
      onOk: (dialog) async {
        await _checkCode(oldCode.text);
        return auth.enrollTotp();
      },
    );
    if (enrollment == null || !mounted) return;

    final newCode = TextEditingController();
    final moved = await showAcDialog<bool>(
      context,
      title: 'Set up your new phone',
      okLabel: 'Finish moving',
      cancelLabel: 'Cancel and keep the old phone',
      failureMessage:
          "We couldn't move two-step sign-in. Your old phone still works.",
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'On the new phone, open your authenticator app and scan this '
            'code. Then type the code it shows.',
          ),
          TotpSetupView(enrollment, showHint: false),
          const SizedBox(height: 18),
          AcCodeField(
            label: '6-digit code from the new phone',
            controller: newCode,
            onSubmitted: (_) => dialog.submit(),
          ),
        ],
      ),
      onOk: (dialog) async {
        final code = newCode.text.trim();
        if (!RegExp(r'^\d{6}$').hasMatch(code)) {
          throw const AcDialogError(AccountPage.codeFormat);
        }
        try {
          await auth.verifyTotp(code, factorId: enrollment.factorId);
        } on AuthFailure catch (e) {
          if (e.kind == AuthFailureKind.wrongCode ||
              e.kind == AuthFailureKind.rateLimited) {
            throw AcDialogError(GateCopy.codeFailure(e));
          }
          rethrow;
        }
        await auth.removeOtherFactors(enrollment.factorId);
        return true;
      },
    );
    if (moved == true) {
      showAcSnack(
        'Done. Codes from the old phone no longer work. Your recovery codes '
        'are unchanged.',
      );
    }
  }

  Future<void> _newCodes() async {
    final left = _session.me?.recoveryLeft ?? 0;
    final code = TextEditingController();
    final codes = await showAcDialog<List<String>>(
      context,
      title: 'Get new recovery codes?',
      okLabel: 'Continue',
      cancelLabel: 'Keep my current codes',
      failureMessage:
          "We couldn't make new codes. Your current codes still work.",
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'You get 10 new codes. Your $left current '
            '${left == 1 ? 'code stops' : 'codes stop'} working straight '
            'away.',
          ),
          const SizedBox(height: 18),
          AcCodeField(
            label: '6-digit code from your authenticator app',
            controller: code,
            autofocus: true,
            onSubmitted: (_) => dialog.submit(),
          ),
        ],
      ),
      onOk: (dialog) async {
        await _checkCode(code.text);
        final data = await ref
            .read(adminApiProvider)
            .call<Object?>('me.recovery.regenerate');
        return codesOf(data);
      },
    );
    if (codes == null || !mounted) return;
    _session.reloadMe();

    var saved = false;
    await showAcDialog<bool>(
      context,
      title: 'Your new recovery codes',
      okLabel: 'Done',
      showCancel: false,
      okEnabled: false,
      builder: (context, dialog) => StatefulBuilder(
        builder: (context, setState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Each code works once. We show them only now, so save them '
              'somewhere safe. Your old codes no longer work.',
            ),
            const SizedBox(height: VtSpace.x4),
            RecoveryCodesView(codes),
            const SizedBox(height: 14),
            AcCheckbox(
              label: "I've saved these codes",
              value: saved,
              onChanged: (v) {
                setState(() => saved = v);
                dialog.okEnabled = v;
              },
            ),
          ],
        ),
      ),
      onOk: (dialog) async => true,
    );
  }

  Future<void> _signOutAll() => showAcDialog<bool>(
    context,
    title: 'Sign out of all devices?',
    okLabel: 'Sign out everywhere',
    cancelLabel: 'Stay signed in',
    failureMessage: "We couldn't sign you out everywhere.",
    builder: (context, dialog) => const Text(
      'You will be signed out on this computer and everywhere else you use '
      'the console. You can sign back in straight away.',
    ),
    onOk: (dialog) async {
      await _session.signOut(
        notice: SignInNotice.signedOutEverywhere,
        everywhere: true,
      );
      return true;
    },
  );

  Future<void> _leave() => showAcDialog<bool>(
    context,
    title: 'Leave the console?',
    okLabel: 'Leave the console',
    cancelLabel: 'Stay',
    danger: true,
    failureMessage: "We couldn't remove your access.",
    builder: (context, dialog) => const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Your access ends straight away and you will be signed out. Only '
          'the owner can invite you back.',
        ),
        SizedBox(height: 10),
        Text('What you changed stays in the activity log.'),
      ],
    ),
    onOk: (dialog) async {
      await ref.read(adminApiProvider).call<Object?>('me.leave');
      try {
        await _session.signOut(notice: SignInNotice.leftConsole);
      } on AuthFailure {
        // Access is gone on the server; this device is signed out too.
      }
      return true;
    },
  );

  Future<void> _signOut() async {
    try {
      await _session.signOut();
    } on AuthFailure {
      // Signed out on this device all the same.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final (title, lead) = pageHeads[Routes.account]!;
    final me = ref.watch(sessionProvider).me;
    if (me == null) {
      return AcPage(
        title: title,
        lead: lead,
        child: const AcPageState.loading(),
      );
    }
    if (_loadedName != me.name) {
      _loadedName = me.name;
      _name.text = me.name;
    }
    if (_email.text != me.email) _email.text = me.email;
    final owner = me.isOwner;
    final caption = VtText.caption.copyWith(color: c.muted);
    final wide = MediaQuery.sizeOf(context).width >= AcBreakpoints.drawer;

    Widget row(String heading, String text, Widget button, {Widget? pill}) {
      final words = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                heading,
                style: VtText.label.copyWith(color: c.ink, height: 1.5),
              ),
              ?pill,
            ],
          ),
          Text(text, style: caption),
        ],
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        // As in the mockup: words on the left, the button on the right;
        // the button drops below when the panel is too narrow for both.
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 420
              ? Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: VtSpace.x4),
                    button,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    words,
                    const SizedBox(height: VtSpace.x3),
                    button,
                  ],
                ),
        ),
      );
    }

    final details = AcPanel(
      title: 'Your details',
      trailing: AcPill(me.role.label, tone: owner ? AcTone.ok : AcTone.neutral),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AcTextField(
            label: 'Name',
            controller: _name,
            focusNode: _nameFocus,
            error: _nameError,
            maxLength: 60,
            autofillHints: const [AutofillHints.name],
            onSubmitted: (_) => _saveName(),
          ),
          const SizedBox(height: 18),
          AcTextField(
            label: 'Email address',
            controller: _email,
            enabled: false,
            hint:
                "This is what you sign in with. It can't be changed here. To "
                'use a different address, the owner invites the new one.',
          ),
          const SizedBox(height: 18),
          AcButton(
            label: 'Save name',
            kind: AcButtonKind.secondary,
            loading: _savingName,
            onPressed: _saveName,
          ),
          const SizedBox(height: VtSpace.x4),
          Text(switch (me.role) {
            AdminRole.viewer =>
              'As a Viewer you can see everything and change nothing, apart '
                  'from your own account.',
            AdminRole.owner =>
              'As the owner you can do everything, including managing admins.',
            AdminRole.admin =>
              'As an Admin you can change settings, AI providers and users, '
                  'but not other admins.',
          }, style: caption),
        ],
      ),
    );

    final divider = Divider(height: 1, color: c.line);
    final signingIn = AcPanel(
      title: 'Signing in',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          row(
            'Password',
            'Changing it signs you out on your other devices.',
            AcButton(
              label: 'Change password',
              kind: AcButtonKind.secondary,
              onPressed: _changePassword,
            ),
          ),
          divider,
          row(
            'Two-step sign-in',
            "Authenticator app. Everyone uses it; it can't be turned off.",
            AcButton(
              label: 'Move to a new phone',
              kind: AcButtonKind.secondary,
              onPressed: _movePhone,
            ),
            pill: const AcPill('On', tone: AcTone.ok, icon: Icons.check),
          ),
          divider,
          row(
            'Recovery codes: ${me.recoveryLeft} of 10 left',
            owner
                ? 'As the owner, these are your only way back in if you lose '
                      'your phone. Nobody can reset it for you.'
                : "For when you don't have your phone. If you lose these "
                      'too, the owner can reset your two-step sign-in.',
            AcButton(
              label: 'Get new recovery codes',
              kind: AcButtonKind.secondary,
              onPressed: _newCodes,
            ),
            pill: me.recoveryLeft <= 2
                ? const AcPill(
                    'Running low',
                    tone: AcTone.warn,
                    icon: Icons.warning_amber_rounded,
                  )
                : null,
          ),
          divider,
          row(
            'Other devices',
            'Signs you out here and everywhere else you use the console.',
            AcButton(
              label: 'Sign out of all devices',
              kind: AcButtonKind.secondary,
              onPressed: _signOutAll,
            ),
          ),
          divider,
          row(
            'Sign out',
            'This device only.',
            AcButton(
              label: 'Sign out',
              icon: Icons.logout,
              kind: AcButtonKind.secondary,
              onPressed: _signOut,
            ),
          ),
        ],
      ),
    );

    final leaving = AcPanel(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    owner ? 'Leaving the console' : 'Leave the console',
                    style: VtText.titleS.copyWith(color: c.ink),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  owner
                      ? "The owner can't leave, because the console must "
                            'always have one. To step away, transfer '
                            'ownership to an Admin first.'
                      : "Removes your own access. You won't be able to sign "
                            'in here again unless the owner invites you. '
                            'Your VitalTable app account, if you have one, '
                            "isn't affected.",
                  style: VtText.body.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          owner
              ? AcButton(
                  label: 'Go to Admins',
                  kind: AcButtonKind.secondary,
                  onPressed: () => context.go(Routes.admins),
                )
              : AcButton(
                  label: 'Leave the console',
                  kind: AcButtonKind.dangerOutline,
                  onPressed: _leave,
                ),
        ],
      ),
    );

    return AcPage(
      title: title,
      lead: lead,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: details),
                const SizedBox(width: VtSpace.x6),
                Expanded(child: signingIn),
              ],
            )
          else ...[
            details,
            const SizedBox(height: VtSpace.x6),
            signingIn,
          ],
          const SizedBox(height: VtSpace.x6),
          leaving,
        ],
      ),
    );
  }
}
