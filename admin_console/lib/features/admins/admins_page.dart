import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/admin_api.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admins_widgets.dart';

/// How a dialog's write ended: with the new list of admins, or with the
/// server no longer accepting this session.
class _Done {
  const _Done(this.data) : session = false, cause = null;
  const _Done.session(this.cause) : data = null, session = true;

  final Object? data;
  final bool session;

  /// The refusal that showed the session is no longer good.
  final ApiFailure? cause;
}

/// Admins: who can sign in to the console and what they can do. Everyone
/// can read it; only the Owner can change anything.
///
/// Opening `/admins?transfer=1` as the Owner opens "Transfer ownership"
/// once the list has loaded.
class AdminsPage extends ConsumerStatefulWidget {
  const AdminsPage({super.key});

  /// Add to the route to open the transfer dialog: `/admins?transfer=1`.
  static const transferQuery = 'transfer';

  static const viewOnly = 'You have view-only access';
  static const ownerOnly = 'Only the owner can do this';
  static const ownerOnlyBanner =
      'Only the owner can invite, remove or change admins.';
  static const emailHint =
      "Use an address they don't already use for the VitalTable app. "
      'Console accounts are kept separate, so someone who uses the app needs '
      'a different address here (a +admin variant of the same mailbox '
      'works).';

  @override
  ConsumerState<AdminsPage> createState() => _AdminsPageState();
}

class _AdminsPageState extends ConsumerState<AdminsPage> {
  List<AdminRow>? _rows;
  bool _failed = false;
  bool _autoOpened = false;

  /// Role changes on their way to the server, by admin.
  final Map<String, AdminRole> _changing = {};

  /// Invites being sent again, by admin.
  final Set<String> _sending = {};

  AdminApi get _api => ref.read(adminApiProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  static bool _sessionProblem(ApiFailure e) =>
      e.code == 'mfa_required' || e.code == 'unauthenticated';

  /// Refusals the server explains in words worth showing as they are.
  static bool _saidByServer(ApiFailure e) =>
      const {'conflict', 'invalid', 'forbidden', 'not_found'}.contains(e.code);

  void _recheck([ApiFailure? e]) =>
      unawaited(ref.read(sessionProvider).recheck(e));

  /// Loads the list. [quiet] keeps what is on screen while it loads and if
  /// it fails.
  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _rows = null;
        _failed = false;
      });
    }
    try {
      final rows = listOf(
        await _api.call<Object?>('admins.list'),
        AdminRow.fromJson,
      );
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _failed = false;
      });
      _maybeAutoTransfer();
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (_sessionProblem(e)) _recheck(e);
      if (!quiet) setState(() => _failed = true);
    }
  }

  void _maybeAutoTransfer() {
    if (_autoOpened) return;
    final uri = GoRouter.maybeOf(
      context,
    )?.routerDelegate.currentConfiguration.uri;
    if (uri?.queryParameters[AdminsPage.transferQuery] != '1') return;
    _autoOpened = true;
    if (!ref.read(isOwnerProvider)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _transfer();
    });
  }

  /// A write made from inside a dialog.
  Future<_Done> _write(String action, Json params) async {
    try {
      return _Done(await _api.call<Object?>(action, params));
    } on ApiFailure catch (e) {
      if (_sessionProblem(e)) return _Done.session(e);
      if (_saidByServer(e)) {
        if (e.code == 'not_found') unawaited(_load(quiet: true));
        throw AcDialogError(e.message);
      }
      rethrow;
    }
  }

  /// Takes a dialog's result. True when the list was replaced.
  bool _apply(_Done? done) {
    if (done == null || !mounted) return false;
    if (done.session) {
      _recheck(done.cause);
      return false;
    }
    setState(() => _rows = listOf(done.data, AdminRow.fromJson));
    return true;
  }

  // -------------------------------------------------------------- invite

  Future<void> _invite() async {
    final email = TextEditingController();
    final focus = FocusNode();
    var role = AdminRole.viewer;
    var sentTo = '';
    final done = await showAcDialog<_Done>(
      context,
      title: 'Invite an admin',
      okLabel: 'Send invite',
      failureMessage: "We couldn't send the invite.",
      onReload: () => _load(quiet: true),
      builder: (context, dialog) => StatefulBuilder(
        builder: (context, setState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'They get an email with a link to set a password. The link '
              'works for 24 hours.',
            ),
            const SizedBox(height: 18),
            AcTextField(
              label: 'Email address',
              controller: email,
              focusNode: focus,
              autofocus: true,
              maxLength: 254,
              keyboardType: TextInputType.emailAddress,
              hint: AdminsPage.emailHint,
              onSubmitted: (_) => dialog.submit(),
            ),
            const SizedBox(height: 18),
            Semantics(
              container: true,
              label: 'Role',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      'Role',
                      style: VtText.label.copyWith(color: context.vt.ink),
                    ),
                  ),
                  const SizedBox(height: 8),
                  AdminRoleOption(
                    key: const ValueKey('invite-role-viewer'),
                    title: 'Viewer',
                    text:
                        'Can see everything, change nothing. A safe place '
                        'to start.',
                    selected: role == AdminRole.viewer,
                    onTap: () => setState(() => role = AdminRole.viewer),
                  ),
                  const SizedBox(height: 8),
                  AdminRoleOption(
                    key: const ValueKey('invite-role-admin'),
                    title: 'Admin',
                    text:
                        'Can change settings, switch AI provider, replace '
                        'keys, give free plans and delete accounts.',
                    selected: role == AdminRole.admin,
                    onTap: () => setState(() => role = AdminRole.admin),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      onOk: (dialog) async {
        final em = email.text.trim().toLowerCase();
        if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(em)) {
          acFocus(focus);
          throw const AcDialogError('Enter a full email address.');
        }
        if ((_rows ?? const []).any((a) => a.email.toLowerCase() == em)) {
          acFocus(focus);
          throw const AcDialogError(
            'That person is already an admin or has been invited.',
          );
        }
        sentTo = em;
        return _write('admins.invite', {'email': em, 'role': role.name});
      },
    );
    if (_apply(done)) showAcSnack('Invite sent to $sentTo.');
  }

  Future<void> _resend(AdminRow a) async {
    if (_sending.contains(a.userId)) return;
    final expired = a.status == 'expired';
    setState(() => _sending.add(a.userId));
    try {
      await _api.call<Object?>('admins.resend', {'user_id': a.userId});
      showAcSnack(
        expired
            ? 'New invite sent to ${a.email}. The link works for 24 hours.'
            : 'Invite sent again to ${a.email}.',
      );
      if (mounted) await _load(quiet: true);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (_sessionProblem(e)) {
        _recheck(e);
      } else if (_saidByServer(e)) {
        showAcSnack(e.message);
        unawaited(_load(quiet: true));
      } else {
        final reload = failureNeedsReload(e);
        showAcSnack(
          failureText(e, "We couldn't send the invite to ${a.email}."),
          actionLabel: reload ? 'Reload' : 'Try again',
          onAction: reload ? () => _load(quiet: true) : () => _resend(a),
        );
      }
    } finally {
      if (mounted) setState(() => _sending.remove(a.userId));
    }
  }

  // ---------------------------------------------------------------- role

  Future<void> _setRole(
    String userId,
    AdminRole role, {
    bool undo = false,
  }) async {
    final a = _rows?.where((r) => r.userId == userId).firstOrNull;
    if (a == null || a.role == role || _changing.containsKey(userId)) return;
    final old = a.role;
    final nm = adminName(a);
    setState(() => _changing[userId] = role);
    try {
      final data = await _api.call<Object?>('admins.setRole', {
        'user_id': userId,
        'role': role.name,
      });
      if (!mounted) return;
      setState(() {
        _changing.remove(userId);
        _rows = listOf(data, AdminRow.fromJson);
      });
      final as = role == AdminRole.admin ? 'an Admin' : 'a Viewer';
      final now = '$nm is now $as.';
      if (undo) {
        showAcSnack(now);
      } else {
        showAcSnack(
          now,
          actionLabel: 'Undo',
          onAction: () => _setRole(userId, old, undo: true),
        );
      }
    } on ApiFailure catch (e) {
      if (!mounted) return;
      // The select goes back to the saved role.
      setState(() => _changing.remove(userId));
      if (_sessionProblem(e)) {
        _recheck(e);
      } else if (_saidByServer(e)) {
        showAcSnack(e.message);
        unawaited(_load(quiet: true));
      } else {
        final reload = failureNeedsReload(e);
        showAcSnack(
          failureText(e, "We couldn't change $nm's role."),
          actionLabel: reload ? 'Reload' : 'Try again',
          onAction: reload
              ? () => _load(quiet: true)
              : () => _setRole(userId, role, undo: undo),
        );
      }
    }
  }

  // -------------------------------------------------------------- remove

  Future<void> _remove(AdminRow a) async {
    final pending = a.status != 'active';
    final nm = adminName(a);
    final done = await showAcDialog<_Done>(
      context,
      title: pending ? 'Cancel this invite?' : 'Remove $nm as an admin?',
      okLabel: pending ? 'Cancel invite' : 'Remove admin',
      cancelLabel: pending ? 'Keep invite' : 'Keep admin',
      danger: true,
      failureMessage: pending
          ? "We couldn't cancel the invite."
          : "We couldn't remove $nm.",
      onReload: () => _load(quiet: true),
      builder: (context, dialog) => pending
          ? Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'The link sent to '),
                  TextSpan(
                    text: a.email,
                    style: TextStyle(
                      color: context.vt.ink,
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                  const TextSpan(text: ' will stop working.'),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$nm will be signed out of the console straight away and '
                  "won't be able to sign back in.",
                ),
                const SizedBox(height: 10),
                const Text(
                  "Their own VitalTable app account, if they have one, isn't "
                  'affected. What they changed stays in the activity log.',
                ),
              ],
            ),
      onOk: (dialog) => _write('admins.remove', {'user_id': a.userId}),
    );
    if (_apply(done)) {
      showAcSnack(pending ? 'Invite cancelled.' : '$nm removed.');
    }
  }

  // ------------------------------------------------------ reset two-step

  Future<void> _resetTwoStep(AdminRow a) async {
    final nm = adminName(a);
    final done = await showAcDialog<_Done>(
      context,
      title: 'Reset two-step sign-in for $nm?',
      okLabel: 'Reset two-step sign-in',
      danger: true,
      failureMessage: "We couldn't reset two-step sign-in.",
      onReload: () => _load(quiet: true),
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Use this when $nm has lost their phone and their recovery '
            'codes. First make sure it really is them asking, for example '
            'by calling them.',
          ),
          const SizedBox(height: 8),
          const AdminBullets([
            'Their authenticator app and recovery codes stop working now.',
            'They sign in with their password, then set up two-step sign-in '
                'again before they can get in.',
            'It is recorded in the activity log.',
          ]),
        ],
      ),
      onOk: (dialog) => _write('admins.resetTwoStep', {'user_id': a.userId}),
    );
    if (_apply(done)) {
      showAcSnack(
        'Reset. $nm sets up two-step sign-in the next time they sign in.',
      );
    }
  }

  // ------------------------------------------------------------ transfer

  Future<void> _transfer() async {
    final candidates = [
      for (final a in _rows ?? const <AdminRow>[])
        if (a.role == AdminRole.admin &&
            a.status == 'active' &&
            a.twoStep == 'on')
          a,
    ];
    if (candidates.isEmpty) {
      await showAcDialog<bool>(
        context,
        title: 'No one to transfer to yet',
        okLabel: 'OK',
        showCancel: false,
        builder: (context, dialog) => const Text(
          'Ownership can only go to someone who is already an Admin and has '
          'finished setting up their sign-in. Invite an Admin first, or '
          'change a Viewer to Admin.',
        ),
        onOk: (dialog) async => true,
      );
      return;
    }
    var who = candidates.first;
    final typed = TextEditingController();
    final done = await showAcDialog<_Done>(
      context,
      title: 'Transfer ownership',
      okLabel: 'Transfer ownership',
      cancelLabel: 'Stay as owner',
      danger: true,
      okEnabled: false,
      failureMessage: "We couldn't transfer ownership.",
      onReload: () => _load(quiet: true),
      builder: (context, dialog) => StatefulBuilder(
        builder: (context, setState) {
          void check() => dialog.okEnabled =
              typed.text.trim().toLowerCase() == who.email.toLowerCase();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'The new owner can do everything, including removing you. '
                'You become an Admin straight away, and only the new owner '
                'can give ownership back.',
              ),
              const SizedBox(height: 18),
              AdminSelect<String>(
                key: const ValueKey('transfer-who'),
                label: 'New owner',
                showLabel: true,
                options: [
                  for (final a in candidates)
                    (a.userId, '${adminName(a)} (${a.email})'),
                ],
                value: who.userId,
                onChanged: (id) {
                  setState(
                    () => who = candidates.firstWhere((a) => a.userId == id),
                  );
                  check();
                },
              ),
              const SizedBox(height: 18),
              AcTextField(
                label: "Type the new owner's email address to confirm",
                controller: typed,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => check(),
                onSubmitted: (_) => dialog.submit(),
              ),
            ],
          );
        },
      ),
      onOk: (dialog) => _write('admins.transfer', {
        'user_id': who.userId,
        'email_confirm': typed.text.trim(),
      }),
    );
    if (!_apply(done)) return;
    // The caller is an Admin from here on.
    await ref.read(sessionProvider).reloadMe();
    showAcSnack('${adminName(who)} is now the owner. You are an Admin.');
  }

  // --------------------------------------------------------------- build

  Widget _person(AdminRow a) {
    final c = context.vt;
    final title = a.name.trim().isNotEmpty
        ? a.name
        : (a.status == 'expired' ? 'Invite expired' : 'Invite sent');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: title),
              if (a.isMe)
                TextSpan(
                  text: ' (you)',
                  style: TextStyle(
                    color: c.muted,
                    fontWeight: FontWeight.w500,
                    fontVariations: const [FontVariation('wght', 500)],
                  ),
                ),
            ],
          ),
        ),
        Text(a.email, style: VtText.caption.copyWith(color: c.muted)),
      ],
    );
  }

  Widget _role(AdminRow a, bool owner) {
    if (a.role == AdminRole.owner || !owner) {
      return AcPill(
        a.role.label,
        tone: a.role == AdminRole.owner ? AcTone.ok : AcTone.neutral,
      );
    }
    final changing = _changing[a.userId];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: AdminSelect<AdminRole>(
        key: ValueKey('role:${a.email}'),
        label: 'Role for ${adminName(a)}',
        options: const [
          (AdminRole.admin, 'Admin'),
          (AdminRole.viewer, 'Viewer'),
        ],
        value: changing ?? a.role,
        onChanged: changing != null ? null : (v) => _setRole(a.userId, v),
      ),
    );
  }

  Widget _twoStep(AdminRow a) {
    if (a.status != 'active') {
      return Text('Not set up yet', style: TextStyle(color: context.vt.muted));
    }
    return a.twoStep == 'on'
        ? const AcPill('On', tone: AcTone.ok, icon: Icons.check)
        : const AcPill(
            'Set-up pending',
            tone: AcTone.warn,
            icon: Icons.schedule,
          );
  }

  Widget _seen(AdminRow a, bool stacked) {
    final c = context.vt;
    final invited = a.invitedAt;
    if (a.status == 'expired') {
      return AcPill(
        invited == null ? 'Expired' : 'Expired, sent ${adminDay(invited)}',
        tone: AcTone.bad,
        icon: Icons.error_outline,
      );
    }
    if (a.status != 'active') {
      return AcPill(
        invited == null ? 'Invited' : 'Invited ${adminDay(invited)}',
        tone: AcTone.warn,
        icon: Icons.mail_outline,
      );
    }
    final seen = a.lastSignInAt;
    if (seen != null) return Text(adminSeen(seen));
    final accepted = a.acceptedAt;
    return Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Never signed in', style: TextStyle(color: c.muted)),
        Text(
          'Accepted the invite '
          '${accepted == null ? 'recently' : adminDay(accepted)}',
          style: VtText.caption.copyWith(color: c.muted),
        ),
      ],
    );
  }

  Widget _actions(AdminRow a, bool owner, String reason) {
    if (a.role == AdminRole.owner) {
      return Text(
        "The owner can't be removed",
        style: VtText.caption.copyWith(color: context.vt.muted),
      );
    }
    final pending = a.status != 'active';
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      children: [
        if (pending)
          AcButton(
            key: ValueKey('resend:${a.email}'),
            label: a.status == 'expired' ? 'Send a new invite' : 'Send again',
            kind: AcButtonKind.text,
            small: true,
            loading: _sending.contains(a.userId),
            onPressed: owner ? () => _resend(a) : null,
            disabledReason: reason,
          )
        else if (a.twoStep == 'on')
          AcButton(
            key: ValueKey('reset:${a.email}'),
            label: 'Reset two-step',
            kind: AcButtonKind.text,
            small: true,
            onPressed: owner ? () => _resetTwoStep(a) : null,
            disabledReason: reason,
          ),
        AcButton(
          key: ValueKey('remove:${a.email}'),
          label: pending ? 'Cancel invite' : 'Remove',
          kind: AcButtonKind.dangerText,
          small: true,
          onPressed: owner ? () => _remove(a) : null,
          disabledReason: reason,
        ),
      ],
    );
  }

  /// Under this width the five columns no longer fit side by side, so the
  /// table scrolls sideways (as the mockup's does) until it stacks at 720.
  static const double _tableMin = 960;

  Widget _table(List<AdminRow> rows, bool owner, String reason) {
    final stacked = AcBreakpoints.stacked(context);
    final table = AcDataTable(
      columns: const [
        AcColumn('Person', flex: 7, primary: true),
        AcColumn('Role', flex: 4),
        AcColumn('Two-step sign-in', flex: 6),
        AcColumn('Last signed in', flex: 6),
        AcColumn('Actions', flex: 6, numeric: true),
      ],
      rows: [
        for (final a in rows)
          AcTableRow(
            cells: [
              _person(a),
              _role(a, owner),
              _twoStep(a),
              _seen(a, stacked),
              _actions(a, owner, reason),
            ],
          ),
      ],
    );
    return AcPanel(
      flush: true,
      child: stacked
          ? table
          : LayoutBuilder(
              builder: (context, box) => box.maxWidth >= _tableMin
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: _tableMin, child: table),
                    ),
            ),
    );
  }

  Widget _transferPanel() {
    final c = context.vt;
    return AcPanel(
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
                    'Transfer ownership',
                    style: VtText.titleS.copyWith(color: c.ink),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Hand the owner role to an Admin. You become an Admin. '
                  'There is always exactly one owner.',
                  style: VtText.body.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          AcButton(
            key: const ValueKey('transfer-open'),
            label: 'Transfer ownership',
            kind: AcButtonKind.secondary,
            onPressed: _transfer,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final (title, lead) = pageHeads[Routes.admins]!;
    final me = ref.watch(meProvider).valueOrNull;
    final owner = me?.isOwner ?? false;
    final reason = me?.role == AdminRole.viewer
        ? AdminsPage.viewOnly
        : AdminsPage.ownerOnly;
    final rows = _rows;

    return AcPage(
      title: title,
      lead: lead,
      actions: [
        AcButton(
          label: 'Invite an admin',
          icon: Icons.add,
          onPressed: owner && rows != null ? _invite : null,
          disabledReason: owner ? null : reason,
        ),
      ],
      child: rows == null
          ? (_failed
                ? AcPageState.error(onRetry: _load)
                : const AcPageState.loading())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (me?.role == AdminRole.admin) ...[
                  const AcBanner(
                    AdminsPage.ownerOnlyBanner,
                    icon: Icons.lock_outline,
                  ),
                  const SizedBox(height: VtSpace.x5),
                ],
                _table(rows, owner, reason),
                if (owner) ...[
                  const SizedBox(height: VtSpace.x6),
                  _transferPanel(),
                ],
                const SizedBox(height: 36),
                Semantics(
                  header: true,
                  child: Text(
                    'What each role can do',
                    style: VtText.titleS.copyWith(color: c.ink),
                  ),
                ),
                Text(
                  'There is always exactly one owner.',
                  style: VtText.body.copyWith(color: c.muted),
                ),
                const SizedBox(height: 12),
                const RoleMatrix(),
              ],
            ),
    );
  }
}
