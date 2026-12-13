import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/router.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'list_kit.dart';
import 'users_page.dart';

/// One app user: account facts, membership and free plans, the plans they
/// have made (titles and dates only, never contents), and account
/// deletion.
class UserDetailPage extends ConsumerStatefulWidget {
  const UserDetailPage({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<UserDetailPage> createState() => _UserDetailPageState();
}

class _UserDetailPageState extends ConsumerState<UserDetailPage> {
  UserDetail? _user;
  bool _gone = false;
  bool _failed = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(UserDetailPage old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) {
      _user = null;
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _failed = false;
      _gone = false;
    });
    try {
      final data = await ref.read(adminApiProvider).call<Json>('users.get', {
        'id': widget.userId,
      });
      if (!mounted || seq != _seq) return;
      setState(() => _user = UserDetail.fromJson(data));
    } on ApiFailure catch (e) {
      if (!mounted || seq != _seq) return;
      recheckIfSignedOut(ref, e);
      setState(() {
        _user = null;
        _gone = e.code == 'not_found';
        _failed = !_gone;
      });
    }
  }

  void _back() => context.go(ref.read(usersListLocationProvider));

  Future<void> _copyId(String id) async {
    try {
      await Clipboard.setData(ClipboardData(text: id));
    } catch (_) {
      // The browser may refuse; the ID is on screen to select by hand.
    }
    showAcSnack('User ID copied.');
  }

  /// Runs a write from a dialog, turning the answers that have their own
  /// meaning into in-dialog messages. Anything else becomes the dialog's
  /// "Nothing was changed… Try again".
  Future<T> _write<T>(String action, Map<String, Object?> params) async {
    try {
      return await ref.read(adminApiProvider).call<T>(action, params);
    } on ApiFailure catch (e) {
      recheckIfSignedOut(ref, e);
      if (e.code == 'not_found') {
        throw const AcDialogError(
          'This account no longer exists. Nothing was changed.',
        );
      }
      if (e.code == 'forbidden') {
        throw const AcDialogError(
          'You have view-only access, so this was not saved.',
        );
      }
      if (e.code == 'invalid' && e.message.isNotEmpty) {
        throw AcDialogError(e.message);
      }
      rethrow;
    }
  }

  Future<void> _grant(UserDetail u) async {
    final amount = TextEditingController(text: '1');
    final reason = TextEditingController();
    final amountFocus = FocusNode();
    final reasonFocus = FocusNode();
    int given = 0;
    final updated = await showAcDialog<UserDetail>(
      context,
      title: 'Give free plans',
      okLabel: 'Give free plans',
      failureMessage: "We couldn't give the free plans.",
      onReload: _load,
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _EmailLine(
            before: 'For ',
            email: u.email,
            after: ', who has ${plural(u.freeLeft, 'free plan')} left.',
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 96,
                child: AcTextField(
                  label: 'How many',
                  controller: amount,
                  focusNode: amountFocus,
                  maxLength: 2,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => dialog.submit(),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('plans, from 1 to 10'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AcTextField(
            label: 'Reason',
            controller: reason,
            focusNode: reasonFocus,
            maxLength: 120,
            hint:
                'Saved in the activity log so the team knows why. For '
                'example: plan failed twice.',
            onSubmitted: (_) => dialog.submit(),
          ),
        ],
      ),
      onOk: (dialog) async {
        final raw = amount.text.trim();
        final n = RegExp(r'^\d{1,2}$').hasMatch(raw) ? int.parse(raw) : 0;
        final why = reason.text.trim();
        if (n < 1 || n > 10) {
          acFocus(amountFocus);
          throw const AcDialogError(
            'Enter a whole number from 1 to 10, using digits only.',
          );
        }
        if (why.length < 3) {
          acFocus(reasonFocus);
          throw const AcDialogError('Add a short reason.');
        }
        final data = await _write<Json>('users.grant', {
          'id': u.id,
          'amount': n,
          'reason': why,
        });
        given = n;
        return UserDetail.fromJson(data);
      },
    );
    if (updated == null || !mounted) return;
    setState(() => _user = updated);
    showAcSnack(
      '${plural(given, 'free plan')} given. They now have '
      '${updated.freeLeft}.',
    );
  }

  Future<void> _delete(UserDetail u) async {
    final reason = TextEditingController();
    final typed = TextEditingController();
    final reasonFocus = FocusNode();
    final email = u.email.trim().toLowerCase();
    final deleted = await showAcDialog<bool>(
      context,
      title: 'Delete this account for good?',
      okLabel: 'Delete account for good',
      cancelLabel: 'Keep account',
      danger: true,
      okEnabled: false,
      failureMessage: "We couldn't delete the account.",
      onReload: _load,
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _EmailLine(
            before: 'This removes ',
            email: u.email,
            after: " completely. It can't be undone.",
          ),
          const SizedBox(height: 12),
          for (final line in [
            'Their login',
            'Their profile and preferences',
            u.plans > 0
                ? 'All ${plural(u.plans, 'saved plan')} and shopping lists'
                : 'Any saved plans and shopping lists',
          ])
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ExcludeSemantics(child: Text('•  ')),
                  Expanded(child: Text(line)),
                ],
              ),
            ),
          const SizedBox(height: 14),
          switch (u.isPro) {
            true => const AcBanner(
              'Deleting the account does not cancel it. They must cancel in '
              'the App Store or Google Play, or they will keep being '
              'charged.',
              lead: 'This person has an active Pro subscription.',
              kind: AcBannerKind.caution,
            ),
            false => const AcBanner(
              'Deleting an account does not cancel a store subscription. '
              'This person is not subscribed.',
              kind: AcBannerKind.caution,
            ),
            null => const AcBanner(
              'Deleting an account does not cancel a store subscription. '
              "We can't tell here whether this person is subscribed, so "
              'ask them to check in the App Store or Google Play.',
              kind: AcBannerKind.caution,
            ),
          },
          const SizedBox(height: 18),
          AcTextField(
            label: 'Why are you deleting it?',
            controller: reason,
            focusNode: reasonFocus,
            maxLength: 120,
            placeholder: 'For example: support request 4127',
          ),
          const SizedBox(height: 18),
          AcTextField(
            label: 'Type the email address to confirm',
            controller: typed,
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) =>
                dialog.okEnabled = v.trim().toLowerCase() == email,
            onSubmitted: (_) => dialog.submit(),
          ),
        ],
      ),
      onOk: (dialog) async {
        final why = reason.text.trim();
        if (why.length < 3) {
          acFocus(reasonFocus);
          throw const AcDialogError('Add a short reason for the activity log.');
        }
        await _write<Object?>('users.delete', {
          'id': u.id,
          'email_confirm': typed.text.trim(),
          'reason': why,
        });
        return true;
      },
    );
    if (deleted != true || !mounted) return;
    _back();
    showAcSnack('Account deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final back = _BackLink(onPressed: _back);
    final u = _user;

    if (_gone) {
      return AcPage(
        title: 'Account no longer exists',
        hideTitle: true,
        back: back,
        child: AcPageState.empty(
          icon: Icons.people_outline,
          title: 'This account no longer exists',
          text:
              'It has been deleted, either by the person in the app or by '
              'an admin at their request. Deletions made in this console '
              'are in the activity log, without the email address.',
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              AcButton(label: 'Back to all users', onPressed: _back),
              AcButton(
                label: 'Open the activity log',
                kind: AcButtonKind.secondary,
                onPressed: () => context.go(Routes.activity),
              ),
            ],
          ),
        ),
      );
    }
    if (u == null) {
      return AcPage(
        title: 'User',
        hideTitle: true,
        back: back,
        child: _failed
            ? AcPageState.error(onRetry: _load)
            : const AcPageState.loading(),
      );
    }

    final c = context.vt;
    final canWrite = ref.watch(canWriteProvider);
    final wide = MediaQuery.sizeOf(context).width >= AcBreakpoints.drawer;
    final caption = VtText.caption.copyWith(color: c.muted);
    final strong = VtText.label.copyWith(color: c.ink, height: 1.5);
    final pro = u.isPro == true;

    final account = AcPanel(
      title: 'Account',
      child: Facts([
        ('Joined', Text(dateFull(u.joinedAt))),
        ('Last active', Text(capitalised(agoText(u.lastActiveAt)))),
        (
          'Signs in with',
          Text(u.signsInWith == 'apple' ? 'Apple' : 'Email and password'),
        ),
        (
          'User ID',
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              SelectableText(
                u.id,
                style: strong.copyWith(
                  fontSize: 14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              AcLink('Copy', small: true, onPressed: () => _copyId(u.id)),
            ],
          ),
        ),
      ]),
    );

    final String memberTitle;
    final String memberText;
    switch (u.isPro) {
      case true:
        memberTitle = 'Pro member';
        final store = switch (u.store) {
          'app_store' => ' through the App Store',
          'play' => ' through Google Play',
          _ => '',
        };
        final renews = u.renewsAt == null
            ? ''
            : ' Renews ${dateFull(u.renewsAt)}.';
        memberText = 'Subscribed$store.$renews From RevenueCat.';
      case false:
        memberTitle = 'Free';
        memberText =
            "Not subscribed. Pro status comes from RevenueCat and can't be "
            'changed here.';
      case null:
        memberTitle = MembershipPill.unavailable;
        memberText =
            "${MembershipPill.unavailableWhy} It can't be changed here.";
    }

    final membership = AcPanel(
      title: 'Membership and free plans',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(memberTitle, style: strong),
          Text(memberText, style: caption),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1, color: c.line),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pro
                          ? 'Unlimited plans'
                          : '${plural(u.freeLeft, 'free plan')} left',
                      style: strong,
                    ),
                    Text(
                      pro
                          ? "Pro members don't use free plans."
                          : 'New users start with ${u.startFree}. They have '
                                'created ${u.plans}.',
                      style: caption,
                    ),
                  ],
                ),
              ),
              if (!pro)
                AcButton(
                  label: 'Give free plans',
                  kind: AcButtonKind.secondary,
                  onPressed: canWrite ? () => _grant(u) : null,
                  disabledReason: viewOnlyReason,
                ),
            ],
          ),
          if (u.grants.isNotEmpty) const SizedBox(height: 8),
          for (final (i, g) in u.grants.indexed) ...[
            if (i > 0) Divider(height: 1, color: c.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(Icons.add, size: 22, color: c.brand),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${plural(g.amount, 'free plan')} given by ${g.by}',
                          style: VtText.body.copyWith(color: c.ink),
                        ),
                        Text(
                          '${whenText(g.at)}. Reason: ${g.reason}',
                          style: caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    final plans = AcPanel(
      title: 'Plans (${u.plans})',
      flush: true,
      footer: u.planList.isEmpty
          ? null
          : Text(
              '${u.plans > u.planList.length ? 'Showing the newest '
                        '${u.planList.length} of ${u.plans}. ' : ''}'
              'You can see that a plan exists, not what is in it.',
            ),
      child: u.planList.isEmpty
          ? Padding(
              padding: EdgeInsets.fromLTRB(
                AcBreakpoints.stacked(context) ? 18 : 24,
                0,
                24,
                20,
              ),
              child: Text(
                "This person hasn't created a plan yet.",
                style: VtText.body.copyWith(color: c.muted),
              ),
            )
          : AcDataTable(
              columns: const [
                AcColumn('Plan', flex: 3, primary: true),
                AcColumn('Created'),
              ],
              rows: [
                for (final p in u.planList)
                  AcTableRow(
                    cells: [Text(p.title), Text(dateFull(p.createdAt))],
                  ),
              ],
            ),
    );

    final danger = AcPanel(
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
                    'Delete this account',
                    style: VtText.titleS.copyWith(color: c.ink),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Only when the person has asked. Removes their login, '
                  'profile and saved plans for good. It does not cancel a '
                  'subscription.',
                  style: VtText.body.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          AcButton(
            label: 'Delete account',
            icon: Icons.delete_outline,
            kind: AcButtonKind.dangerOutline,
            onPressed: canWrite ? () => _delete(u) : null,
            disabledReason: viewOnlyReason,
          ),
        ],
      ),
    );

    return AcPage(
      title: u.email,
      lead:
          'Joined ${dateFull(u.joinedAt)}. Last active '
          '${agoText(u.lastActiveAt)}.',
      back: back,
      actions: [MembershipPill(u.isPro)],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: account),
                const SizedBox(width: VtSpace.x6),
                Expanded(child: membership),
              ],
            )
          else ...[
            account,
            const SizedBox(height: VtSpace.x6),
            membership,
          ],
          const SizedBox(height: VtSpace.x6),
          plans,
          const SizedBox(height: VtSpace.x6),
          danger,
        ],
      ),
    );
  }
}

/// "All users", with the back arrow, above the title.
class _BackLink extends StatelessWidget {
  const _BackLink({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back, size: 18),
        label: const Text('All users'),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, kAcControl)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 8),
          ),
          foregroundColor: WidgetStatePropertyAll(c.brand),
          iconColor: WidgetStatePropertyAll(c.brand),
          textStyle: WidgetStatePropertyAll(
            VtText.label.copyWith(
              decoration: TextDecoration.underline,
              decorationColor: c.brand,
            ),
          ),
          overlayColor: WidgetStatePropertyAll(c.brand.withValues(alpha: 0.08)),
          side: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused)
                ? BorderSide(color: c.brand, width: 2)
                : BorderSide.none,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(VtRadius.s),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sentence with the email address in bold, which may break anywhere.
class _EmailLine extends StatelessWidget {
  const _EmailLine({
    required this.before,
    required this.email,
    required this.after,
  });

  final String before;
  final String email;
  final String after;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: before),
        TextSpan(
          text: email,
          style: TextStyle(
            color: context.vt.ink,
            fontWeight: FontWeight.w600,
            fontVariations: const [FontVariation('wght', 600)],
          ),
        ),
        TextSpan(text: after),
      ],
    ),
  );
}
