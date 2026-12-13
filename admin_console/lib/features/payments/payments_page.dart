import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/admin_api.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../provider/provider_format.dart';

/// Payments: the RevenueCat keys and whether its webhook is arriving.
///
/// Anyone with access can look; only the Owner can change anything. A
/// secret is write-only: it is sent once and only its last four characters
/// come back. A new webhook secret is shown once, when it is made.
class PaymentsPage extends ConsumerStatefulWidget {
  const PaymentsPage({super.key});

  static const ownerOnly = 'Only the owner can change this';
  static const ownerOnlyNote =
      'You can look at these, but only the owner can change them.';
  static const appKeyWarning =
      'A wrong key stops everyone buying Pro on that kind of phone. We check '
      'it with RevenueCat before saving, but make sure it belongs to the '
      'VitalTable project.';

  @override
  ConsumerState<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends ConsumerState<PaymentsPage> {
  PaymentsState? _state;
  bool _loading = true;
  bool _failed = false;
  bool _testing = false;

  AdminApi get _api => ref.read(adminApiProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load(first: true));
  }

  void _recheckIfSignedOut(ApiFailure e) {
    if (e.code == 'mfa_required' || e.code == 'unauthenticated') {
      unawaited(ref.read(sessionProvider).recheck(e));
    }
  }

  Future<void> _load({bool first = false}) async {
    if (!first) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final data = await _api.call<Json>('payments.get');
      if (!mounted) return;
      _set(PaymentsState.fromJson(data));
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _set(PaymentsState next) {
    setState(() {
      _state = next;
      _loading = false;
      _failed = false;
    });
  }

  /// A dialog's call. A refusal the server explains is shown in its words,
  /// unless it somehow repeats [secret].
  Future<Json> _write(
    String action, [
    Json params = const {},
    String secret = '',
  ]) async {
    try {
      return await _api.call<Json>(action, params);
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      const explained = {
        'invalid',
        'conflict',
        'provider_rejected',
        'provider_unreachable',
      };
      if (explained.contains(e.code) &&
          e.message.isNotEmpty &&
          (secret.isEmpty || !e.message.contains(secret))) {
        throw AcDialogError(e.message);
      }
      rethrow;
    }
  }

  // --------------------------------------------------------- secret key

  Future<void> _editSecretKey(SecretInfo info) async {
    var key = '';
    final replacing = info.source == 'console';
    final next = await showAcDialog<PaymentsState>(
      context,
      title: replacing ? 'Replace the secret key' : 'Add the secret key',
      okLabel: 'Test and save key',
      failureMessage: "We couldn't save the key.",
      onReload: _load,
      builder: (context, dialog) => _KeyField(
        label: 'RevenueCat secret key',
        hint:
            'In RevenueCat, open your project, then API keys, and make a '
            'secret key that works with API version 1. It starts with sk_. We test it first and '
            'only save it if it works.',
        obscure: true,
        onChanged: (v) => key = v,
        onSubmitted: dialog.submit,
      ),
      onOk: (dialog) async {
        final k = key.trim();
        if (!RegExp(r'^sk_[A-Za-z0-9_-]{12,200}$').hasMatch(k)) {
          dialog.setError(
            "That doesn't look like a RevenueCat secret key. It starts with "
            'sk_ and has no spaces.',
          );
          return null;
        }
        return PaymentsState.fromJson(
          await _write('payments.setSecretKey', {'key': k}, k),
        );
      },
    );
    key = '';
    if (next == null || !mounted) return;
    _set(next);
    showAcSnack('Secret key saved. It passed its test.');
  }

  Future<void> _removeSecretKey() async {
    final next = await showAcDialog<PaymentsState>(
      context,
      title: 'Remove the secret key?',
      okLabel: 'Remove key',
      cancelLabel: 'Keep key',
      danger: true,
      failureMessage: "We couldn't remove the key.",
      onReload: _load,
      builder: (context, dialog) => const Text(
        'VitalTable will no longer be able to ask RevenueCat whether someone '
        'has Pro. People the webhook has already told us about are not '
        'affected. To switch the key off completely, delete it in RevenueCat '
        'as well.',
      ),
      onOk: (dialog) async =>
          PaymentsState.fromJson(await _write('payments.removeSecretKey')),
    );
    if (next == null || !mounted) return;
    _set(next);
    showAcSnack('Secret key removed.');
  }

  Future<void> _testSecretKey() async {
    if (_testing) return;
    setState(() => _testing = true);
    try {
      final next = PaymentsState.fromJson(
        await _api.call<Json>('payments.testSecretKey'),
      );
      if (!mounted) return;
      _set(next);
      showAcSnack(
        next.secretKey.testOk == true
            ? 'RevenueCat accepted the key.'
            : 'The test failed.',
      );
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (mounted) {
        showAcSnack(
          e.code == 'conflict' && e.message.isNotEmpty
              ? e.message
              : 'The test did not run. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  // ------------------------------------------------------------ webhook

  Future<void> _newWebhookSecret(SecretInfo info) async {
    final replacing = info.source != null;
    final header = await showAcDialog<String>(
      context,
      title: replacing
          ? 'Replace the webhook secret?'
          : 'Create the webhook secret?',
      okLabel: replacing ? 'Replace secret' : 'Create secret',
      danger: replacing,
      failureMessage: "We couldn't create the secret.",
      onReload: _load,
      builder: (context, dialog) => Text(
        replacing
            ? 'The old secret stops working at once. RevenueCat will not be '
                  'able to tell us about purchases until you paste the new '
                  'one there. It keeps trying for a little over an hour, so do it '
                  'straight away.'
            : 'We make a secret for you and show it once. Have RevenueCat '
                  'open so you can paste it there.',
      ),
      onOk: (dialog) async {
        final data = await _write('payments.newWebhookSecret');
        final header = data['header'];
        if (header is! String || header.isEmpty) {
          throw const AcDialogError(
            'The secret was made but could not be shown. Make another one.',
          );
        }
        return header;
      },
    );
    if (header == null || !mounted) return;
    await showAcDialog<bool>(
      context,
      title: 'Paste this into RevenueCat now',
      okLabel: 'Done',
      showCancel: false,
      okEnabled: false,
      builder: (context, dialog) => _RevealHeader(
        header: header,
        onConfirmed: (v) => dialog.okEnabled = v,
      ),
      onOk: (dialog) async => true,
    );
    if (mounted) await _load();
  }

  // ----------------------------------------------------------- app keys

  Future<void> _editAppKey(String store, AppKeyInfo info) async {
    final android = store == 'google';
    final phone = android ? 'Android' : 'iPhone';
    final prefix = android ? 'goog_' : 'appl_';
    var key = info.value ?? '';
    final next = await showAcDialog<PaymentsState>(
      context,
      title: 'Change the $phone app key',
      okLabel: 'Check and save key',
      danger: true,
      failureMessage: "We couldn't save the key.",
      onReload: _load,
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const AcBanner(
            PaymentsPage.appKeyWarning,
            kind: AcBannerKind.caution,
          ),
          const SizedBox(height: 14),
          _KeyField(
            label: '$phone app key',
            initial: key,
            hint:
                'The public key for the $phone app, from API keys in '
                'RevenueCat. It starts with $prefix.',
            onChanged: (v) => key = v,
            onSubmitted: dialog.submit,
          ),
        ],
      ),
      onOk: (dialog) async {
        final k = key.trim();
        if (k.startsWith('sk_')) {
          dialog.setError(
            'That is a secret key. Never put it in the app. Use the public '
            'app key instead.',
          );
          return null;
        }
        if (!k.startsWith(prefix) ||
            !RegExp(r'^[A-Za-z0-9_]{15,100}$').hasMatch(k)) {
          dialog.setError(
            'The $phone app key starts with $prefix and has only letters and '
            'numbers after that.',
          );
          return null;
        }
        return PaymentsState.fromJson(
          await _write('payments.setAppKey', {
            'store': store,
            'key': k,
            'version': info.version,
          }),
        );
      },
    );
    if (next == null || !mounted) return;
    _set(next);
    showAcSnack(
      '$phone app key saved. Phones use it the next time the app starts after that.',
    );
  }

  Future<void> _resetAppKey(String store, AppKeyInfo info) async {
    final phone = store == 'google' ? 'Android' : 'iPhone';
    final next = await showAcDialog<PaymentsState>(
      context,
      title: 'Go back to the built-in $phone key?',
      okLabel: 'Use built-in key',
      failureMessage: "We couldn't change the key.",
      onReload: _load,
      builder: (context, dialog) =>
          const Text('Phones go back to the key that came with the app.'),
      onOk: (dialog) async => PaymentsState.fromJson(
        await _write('payments.setAppKey', {
          'store': store,
          'key': '',
          'version': info.version,
        }),
      ),
    );
    if (next == null || !mounted) return;
    _set(next);
    showAcSnack('$phone phones will use the built-in key.');
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads['/payments']!;
    final s = _state;
    final Widget child;
    if (_loading) {
      child = const AcPageState.loading();
    } else if (_failed || s == null) {
      child = AcPageState.error(onRetry: _load);
    } else {
      child = _content(context, s);
    }
    return AcPage(title: title, lead: lead, child: child);
  }

  Widget _content(BuildContext context, PaymentsState s) {
    final owner = ref.watch(isOwnerProvider);
    final canWrite = ref.watch(canWriteProvider);
    const gap = SizedBox(height: VtSpace.x6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A Viewer already has the page's own view-only message.
        if (canWrite && !owner) ...[
          const AcBanner(PaymentsPage.ownerOnlyNote),
          gap,
        ],
        _webhookPanel(context, s, owner: owner),
        gap,
        _secretPanel(context, s.secretKey, owner: owner),
        gap,
        _appKeysPanel(context, s, owner: owner),
        gap,
        _elsewherePanel(context),
      ],
    );
  }

  Widget _muted(BuildContext context, String text) =>
      Text(text, style: VtText.caption.copyWith(color: context.vt.muted));

  Widget _body(BuildContext context, String text) =>
      Text(text, style: VtText.body.copyWith(color: context.vt.ink));

  /// What is saved on the left, buttons on the right, wrapping when narrow.
  Widget _row(List<Widget> text, List<Widget> actions) => Wrap(
    spacing: 12,
    runSpacing: 10,
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: text,
        ),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: actions),
    ],
  );

  String _updated(DateTime? at, String? by) {
    if (at == null) return '';
    return 'Updated ${agoText(at, DateTime.now())}'
        '${by == null || by.isEmpty ? '' : ' by $by'}';
  }

  List<Widget> _secretText(BuildContext context, SecretInfo i, String none) {
    final updated = _updated(i.updatedAt, i.updatedBy);
    return switch (i.source) {
      'console' => [
        _body(context, 'Saved, ends in ••••${i.last4}'),
        if (updated.isNotEmpty) _muted(context, updated),
      ],
      'server' => [
        _body(context, 'Set on the server'),
        _muted(context, 'Saving one here replaces it.'),
      ],
      _ => [_body(context, none)],
    };
  }

  Widget _webhookPanel(
    BuildContext context,
    PaymentsState s, {
    required bool owner,
  }) {
    final hook = s.webhook;
    final last = s.lastEvent;
    final set = hook.source != null;
    // An event that came before the secret was replaced says nothing about
    // the new one.
    final stale =
        last?.at != null &&
        hook.updatedAt != null &&
        last!.at!.isBefore(hook.updatedAt!);
    final waiting = last == null || stale;
    return AcPanel(
      title: 'Webhook',
      lead:
          'How RevenueCat tells VitalTable when someone subscribes, renews or '
          'cancels.',
      trailing: AcPill(
        !set
            ? 'Not set up'
            : waiting
            ? 'Waiting for an event'
            : last.outcome == 'failed'
            ? 'Last event failed'
            : 'Receiving',
        tone: !set || waiting
            ? AcTone.warn
            : last.outcome == 'failed'
            ? AcTone.bad
            : AcTone.ok,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _muted(context, 'Address to paste into RevenueCat'),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SelectableText(
                s.webhookUrl,
                style: VtText.body.copyWith(color: context.vt.ink),
              ),
              AcLink(
                'Copy address',
                small: true,
                onPressed: () => _copy(s.webhookUrl, 'Address copied.'),
              ),
            ],
          ),
          const SizedBox(height: VtSpace.x4),
          _muted(context, 'Secret'),
          const SizedBox(height: 4),
          _row(_secretText(context, hook, 'No secret yet'), [
            AcButton(
              label: set ? 'Replace secret' : 'Create secret',
              kind: set ? AcButtonKind.secondary : AcButtonKind.primary,
              onPressed: owner ? () => _newWebhookSecret(hook) : null,
              disabledReason: PaymentsPage.ownerOnly,
            ),
          ]),
          const SizedBox(height: VtSpace.x4),
          _muted(context, 'Last event received'),
          const SizedBox(height: 4),
          if (last == null)
            _body(
              context,
              'None yet. In RevenueCat, choose "Send test event" to check it.',
            )
          else ...[
            _body(
              context,
              '${eventLabel(last.type)}, '
              '${last.at == null ? 'time not known' : whenText(last.at!, DateTime.now())}',
            ),
            _muted(context, outcomeLabel(last.outcome)),
          ],
          if (owner && set) ...[
            const SizedBox(height: 10),
            AcLink('Refresh', small: true, onPressed: _load),
          ],
        ],
      ),
    );
  }

  Widget _secretPanel(
    BuildContext context,
    SecretInfo i, {
    required bool owner,
  }) {
    final saved = i.source == 'console';
    final when = i.testAt == null
        ? ''
        : ' ${agoText(i.testAt!, DateTime.now())}';
    return AcPanel(
      title: 'Secret key',
      lead:
          "Lets VitalTable ask RevenueCat whether someone has Pro when the "
          "webhook hasn't told us yet.",
      trailing: AcPill(
        i.source == null
            ? 'Not set up'
            : i.testOk == true
            ? 'Working'
            : i.testOk == false
            ? (i.testError == 'unreachable'
                  ? 'Could not check'
                  : 'Not accepted')
            : 'Not tested',
        tone: i.testOk == true
            ? AcTone.ok
            : i.testOk == false && i.testError != 'unreachable'
            ? AcTone.bad
            : AcTone.warn,
      ),
      child: _row(
        [
          ..._secretText(context, i, 'No key saved'),
          if (i.testOk == true) _muted(context, 'Passed its test$when'),
          if (i.testOk == false)
            _muted(
              context,
              i.testError == 'unreachable'
                  ? "We couldn't reach RevenueCat$when. That is a connection "
                        'problem, not a problem with the key.'
                  : 'RevenueCat did not accept it$when. Replace it.',
            ),
        ],
        [
          if (saved)
            AcButton(
              label: 'Test key',
              kind: AcButtonKind.secondary,
              loading: _testing,
              onPressed: owner ? _testSecretKey : null,
              disabledReason: PaymentsPage.ownerOnly,
            ),
          AcButton(
            label: saved ? 'Replace key' : 'Add key',
            kind: saved ? AcButtonKind.secondary : AcButtonKind.primary,
            onPressed: owner ? () => _editSecretKey(i) : null,
            disabledReason: PaymentsPage.ownerOnly,
          ),
          if (saved)
            AcButton(
              label: 'Remove key',
              kind: AcButtonKind.dangerText,
              onPressed: owner ? _removeSecretKey : null,
              disabledReason: PaymentsPage.ownerOnly,
            ),
        ],
      ),
    );
  }

  Widget _appKeysPanel(
    BuildContext context,
    PaymentsState s, {
    required bool owner,
  }) {
    Widget one(String store, String phone, AppKeyInfo info) {
      final updated = _updated(info.updatedAt, info.updatedBy);
      return _row(
        [
          Semantics(
            header: true,
            child: Text(
              phone,
              style: VtText.label.copyWith(color: context.vt.ink),
            ),
          ),
          if (info.value == null)
            _body(context, 'Using the key built into the app')
          else
            SelectableText(
              info.value!,
              style: VtText.body.copyWith(color: context.vt.ink),
            ),
          if (updated.isNotEmpty) _muted(context, updated),
        ],
        [
          AcButton(
            label: 'Change $phone key',
            kind: AcButtonKind.secondary,
            onPressed: owner ? () => _editAppKey(store, info) : null,
            disabledReason: PaymentsPage.ownerOnly,
          ),
          if (info.value != null)
            AcButton(
              label: 'Use built-in $phone key',
              kind: AcButtonKind.text,
              onPressed: owner ? () => _resetAppKey(store, info) : null,
              disabledReason: PaymentsPage.ownerOnly,
            ),
        ],
      );
    }

    return AcPanel(
      title: 'App keys',
      lead:
          'Public keys the phone app uses to show the Pro offer and take '
          'payment. They are not secret. A change reaches each phone the '
          'second time the app is opened, in version 2.0.0 and later.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          one('google', 'Android', s.google),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1, thickness: 1, color: context.vt.line),
          ),
          one('apple', 'iPhone', s.apple),
        ],
      ),
    );
  }

  Widget _elsewherePanel(BuildContext context) => AcPanel(
    title: 'Managed elsewhere',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _body(
          context,
          'Prices and products are set in Google Play, App Store Connect and '
          'RevenueCat. The names that say what counts as Pro are in App '
          'settings.',
        ),
        const SizedBox(height: 10),
        AcLink(
          'Open App settings',
          onPressed: () =>
              GoRouter.maybeOf(context)?.go('/settings?section=subscription'),
        ),
      ],
    ),
  );

  Future<void> _copy(String text, String done) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      showAcSnack(done);
    } catch (_) {
      showAcSnack('Your browser refused to copy. Select the text instead.');
    }
  }
}

/// RevenueCat's event names in plain words.
String eventLabel(String type) => switch (type.toUpperCase()) {
  'TEST' => 'Test event',
  'INITIAL_PURCHASE' => 'New subscription',
  'RENEWAL' => 'Renewal',
  'CANCELLATION' => 'Cancellation',
  'UNCANCELLATION' => 'Cancellation undone',
  'EXPIRATION' => 'Subscription ended',
  'BILLING_ISSUE' => 'Payment problem',
  'PRODUCT_CHANGE' => 'Plan changed',
  'TRANSFER' => 'Purchase moved to another account',
  _ =>
    type.isEmpty
        ? 'Event'
        : '${type[0].toUpperCase()}${type.substring(1).toLowerCase().replaceAll('_', ' ')}',
};

/// What was done with an event.
String outcomeLabel(String outcome) => switch (outcome) {
  'applied' => "The person's Pro status was updated.",
  'test' => 'The connection works. A test changes nothing.',
  'sandbox' => 'Ignored: a test purchase from a store sandbox.',
  'other_entitlement' =>
    'Ignored: about something other than Pro. If this was a Pro purchase, '
        'check the entitlement identifier in App settings.',
  'unknown_user' => 'Ignored: no VitalTable account matches this person.',
  'anonymous_user' => 'Ignored: the person was not signed in to VitalTable.',
  'already_applied' => 'Already up to date.',
  'failed' => "It couldn't be saved. RevenueCat will send it again.",
  _ => 'Ignored: nothing to update.',
};

/// A text field that owns its controller, so nothing typed outlives the
/// dialog it is in.
class _KeyField extends StatefulWidget {
  const _KeyField({
    required this.label,
    required this.hint,
    required this.onChanged,
    required this.onSubmitted,
    this.initial = '',
    this.obscure = false,
  });

  final String label;
  final String hint;
  final String initial;
  final bool obscure;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  State<_KeyField> createState() => _KeyFieldState();
}

class _KeyFieldState extends State<_KeyField> {
  late final _ctl = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctl.clear();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AcTextField(
    label: widget.label,
    hint: widget.hint,
    controller: _ctl,
    obscure: widget.obscure,
    autofocus: true,
    onChanged: widget.onChanged,
    onSubmitted: (_) => widget.onSubmitted(),
  );
}

class _RevealHeader extends StatefulWidget {
  const _RevealHeader({required this.header, required this.onConfirmed});

  final String header;
  final ValueChanged<bool> onConfirmed;

  @override
  State<_RevealHeader> createState() => _RevealHeaderState();
}

class _RevealHeaderState extends State<_RevealHeader> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'In RevenueCat, open Integrations, then Webhooks, and paste this as '
          'the authorization header value, including the word Bearer. It '
          "won't be shown again.",
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.sunken,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(
            widget.header,
            style: VtText.body.copyWith(color: c.ink),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: AcLink(
            'Copy',
            onPressed: () async {
              try {
                await Clipboard.setData(ClipboardData(text: widget.header));
                showAcSnack('Copied.');
              } catch (_) {
                showAcSnack(
                  'Your browser refused to copy. Select the text instead.',
                );
              }
            },
          ),
        ),
        const SizedBox(height: 8),
        AcCheckbox(
          label: "I've pasted it into RevenueCat",
          value: _done,
          onChanged: (v) {
            setState(() => _done = v);
            widget.onConfirmed(v);
          },
        ),
      ],
    );
  }
}
