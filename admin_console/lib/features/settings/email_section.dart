import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import 'email_sender.dart';

/// The Email sending section of App settings. Its edits live in [draft],
/// which the page owns so they survive moving between sections.
class EmailSection extends StatelessWidget {
  const EmailSection({
    super.key,
    required this.state,
    required this.loading,
    required this.failed,
    required this.draft,
    required this.problems,
    required this.isOwner,
    required this.canTest,
    required this.testing,
    required this.checking,
    required this.stillMissing,
    required this.onReload,
    required this.onCheckAgain,
    required this.onTest,
    required this.onRemove,
  });

  final EmailState? state;
  final bool loading;
  final bool failed;
  final EmailDraft draft;
  final Map<String, String> problems;
  final bool isOwner;

  /// Owner or admin.
  final bool canTest;
  final bool testing;
  final bool checking;

  /// "Check again" found no token.
  final bool stillMissing;
  final VoidCallback onReload;
  final VoidCallback onCheckAgain;
  final VoidCallback onTest;
  final VoidCallback onRemove;

  static const builtinLimit = 2;

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (loading && s == null) {
      return const AcPanel(child: AcPageState.loading());
    }
    if (failed || s == null) {
      return AcPanel(
        child: AcStateBlock(
          icon: Icons.error_outline,
          title: "We couldn't read the email settings",
          text: 'Check your connection and try again.',
          error: true,
          action: AcButton(
            label: 'Try again',
            icon: Icons.refresh,
            kind: AcButtonKind.secondary,
            onPressed: onReload,
          ),
        ),
      );
    }
    switch (s.setup) {
      case 'missing_token':
        return _setup(context);
      case 'rejected':
        return _problemPanel(
          context,
          'Supabase refused the access token',
          'The token saved as MANAGEMENT_API_TOKEN was turned down. It may '
              'have expired or been deleted, or it may not allow changes to '
              'sign-in settings. Make a new one and save it in its place. '
              'Emails keep going out as they do now.',
        );
      case 'unreachable':
        return _problemPanel(
          context,
          "We couldn't reach Supabase",
          'Nothing has changed. Emails keep going out as they do now. Try '
              'again in a minute.',
        );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _inUse(context, s),
        const SizedBox(height: 20),
        _choice(context, s),
        if (draft.custom) ...[
          const SizedBox(height: 20),
          isOwner ? _editor(context, s) : _savedDetails(context, s),
        ] else if (isOwner &&
            s.saved != null &&
            !s.customInUse &&
            !(s.saved?.custom ?? false)) ...[
          const SizedBox(height: 20),
          _kept(context, s.saved!),
        ],
        if (canTest && (isOwner ? draft.custom : s.saved != null)) ...[
          const SizedBox(height: 20),
          _test(context, s),
        ],
        const SizedBox(height: 20),
        _checklist(context),
      ],
    );
  }

  // ----------------------------------------------------------- set-up

  Widget _setup(BuildContext context) {
    final c = context.vt;
    Widget step(int n, String title, String body, [Widget? extra]) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 13,
              backgroundColor: c.sunken,
              child: Text('$n', style: VtText.caption.copyWith(color: c.ink)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: VtText.label.copyWith(color: c.ink)),
                Text(body, style: VtText.body.copyWith(color: c.muted)),
                ?extra,
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AcPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _eyebrow(context, 'In use now'),
              _headline(
                context,
                "We can't see the email settings yet",
                const AcPill(
                  'Needs one-time set-up',
                  tone: AcTone.warn,
                  icon: Icons.warning_amber_rounded,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'To read and change who sends emails, the console needs a '
                'Supabase access token kept on the server. It is a one-time '
                'step for the owner. Until then, emails keep going out '
                'exactly as they do now.',
                style: VtText.body.copyWith(color: c.ink),
              ),
              if (!isOwner) ...[
                const SizedBox(height: 12),
                const AcBanner(
                  'Only the owner can do this. The steps are below so you can '
                  'pass them on.',
                  icon: Icons.lock_outline,
                ),
              ],
              step(
                1,
                'Make a token in Supabase',
                'Open your Supabase account settings, then Access tokens. '
                    'Make a new token named "VitalTable console". If you can, '
                    'limit it to this project and to reading and changing '
                    'Auth settings. Copy it.',
              ),
              step(
                2,
                'Save it as a server secret',
                'In the VitalTable project in Supabase, open Edge Functions, '
                    'then Secrets. Add a secret named MANAGEMENT_API_TOKEN '
                    'and paste the token as its value. Save.',
                Align(
                  alignment: Alignment.centerLeft,
                  child: AcLink(
                    'Copy the secret name',
                    small: true,
                    onPressed: () async {
                      try {
                        await Clipboard.setData(
                          const ClipboardData(text: 'MANAGEMENT_API_TOKEN'),
                        );
                        showAcSnack('Secret name copied.');
                      } catch (_) {
                        showAcSnack("We couldn't copy it.");
                      }
                    },
                  ),
                ),
              ),
              step(3, 'Come back here', 'Choose "Check again" below.'),
              const SizedBox(height: 16),
              const AcBanner(
                "It can change your Supabase project. Paste it only into "
                "Supabase's Secrets page. Never paste it into this console, a "
                'chat or an email.',
                lead: 'Keep the token secret.',
                kind: AcBannerKind.caution,
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: AcButton(
                  label: 'Check again',
                  icon: Icons.refresh,
                  loading: checking,
                  onPressed: checking ? null : onCheckAgain,
                ),
              ),
              if (stillMissing) ...[
                const SizedBox(height: 12),
                const AcBanner(
                  'Check the secret is named exactly MANAGEMENT_API_TOKEN, in '
                  'the VitalTable project, and that the token was copied in '
                  'full. Then wait a minute and check again.',
                  lead: "We still can't find the token.",
                  kind: AcBannerKind.error,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        AcPanel(
          title: 'Why this matters',
          child: Text(
            "Supabase's built-in sender only sends 2 emails an hour, and "
            'only to your Supabase team. Real users need your own email '
            'provider. Setting that up starts here, once the token is saved.',
            style: VtText.body.copyWith(color: c.muted),
          ),
        ),
      ],
    );
  }

  Widget _problemPanel(BuildContext context, String title, String body) =>
      AcPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AcBanner(body, lead: '$title.', kind: AcBannerKind.error),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: AcButton(
                label: 'Check again',
                icon: Icons.refresh,
                kind: AcButtonKind.secondary,
                loading: checking,
                onPressed: checking ? null : onCheckAgain,
              ),
            ),
          ],
        ),
      );

  // ------------------------------------------------------------ in use

  Widget _eyebrow(BuildContext context, String text) =>
      Text(text, style: VtText.caption.copyWith(color: context.vt.muted));

  Widget _headline(BuildContext context, String text, Widget pill) => Wrap(
    spacing: 12,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Semantics(
        header: true,
        child: Text(text, style: VtText.titleS.copyWith(color: context.vt.ink)),
      ),
      pill,
    ],
  );

  Widget _fact(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VtText.caption.copyWith(color: context.vt.muted)),
          Text(value, style: VtText.label.copyWith(color: context.vt.ink)),
        ],
      ),
    ),
  );

  Widget _inUse(BuildContext context, EmailState s) {
    final c = context.vt;
    final saved = s.saved;
    final live = s.live!;
    final drift = saved != null && saved.custom != live.custom;
    if (!live.custom) {
      return AcPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _eyebrow(context, 'In use now'),
            _headline(
              context,
              "Supabase's built-in sender",
              const AcPill(
                'Not for real users',
                tone: AcTone.warn,
                icon: Icons.warning_amber_rounded,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Supabase's free sender is for trying things out. It sends at "
              'most $builtinLimit emails an hour, and only to addresses in '
              'your Supabase team. Real people resetting a password or '
              'invited to this console may not get their email at all.',
              style: VtText.body.copyWith(color: c.ink),
            ),
            Wrap(
              spacing: 40,
              children: [
                _fact(
                  context,
                  'Limit',
                  '$builtinLimit emails an hour, set by Supabase',
                ),
                _fact(context, 'Who gets them', 'Only your Supabase team'),
              ],
            ),
            if (drift) ...[const SizedBox(height: 12), _driftBanner()],
          ],
        ),
      );
    }
    final test = s.lastTest;
    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _eyebrow(context, 'In use now'),
          _headline(
            context,
            'Your own email provider',
            const AcPill('In use', tone: AcTone.ok, icon: Icons.check),
          ),
          const SizedBox(height: 8),
          Text(
            'Every sign-up confirmation, password reset and console invite '
            'comes from your provider.',
            style: VtText.body.copyWith(color: c.ink),
          ),
          Wrap(
            spacing: 40,
            children: [
              _fact(
                context,
                'Sends as',
                '${live.senderName ?? ''}, ${live.senderEmail ?? ''}',
              ),
              _fact(
                context,
                'Through',
                '${live.host ?? ''}, port ${live.port ?? ''}',
              ),
              _fact(
                context,
                'Limit',
                '${live.hourlyLimit ?? saved?.hourlyLimit ?? ''} emails an '
                    'hour',
              ),
              if (test != null)
                _fact(
                  context,
                  'Last test',
                  test.ok ? 'Passed' : _titleOf(test.kind),
                ),
            ],
          ),
          if (saved?.updatedBy != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Switched on by ${saved!.updatedBy}.',
                style: VtText.caption.copyWith(color: c.muted),
              ),
            ),
          if (drift) ...[const SizedBox(height: 12), _driftBanner()],
        ],
      ),
    );
  }

  Widget _driftBanner() => const AcBanner(
    'Supabase is using a different sender from the one saved here. Someone '
    'may have changed it in Supabase. Saving here replaces it.',
    kind: AcBannerKind.caution,
  );

  // ------------------------------------------------------------ choice

  Widget _choice(BuildContext context, EmailState s) {
    final c = context.vt;
    Widget option(bool custom, String title, String body) {
      final on = draft.custom == custom;
      final enabled = isOwner;
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          enabled: enabled,
          button: true,
          child: Material(
            color: on ? c.brandContainer : c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: on ? c.brand : c.lineStrong),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: enabled ? () => draft.choose(custom: custom) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          on
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: on
                              ? c.brand
                              : (enabled ? c.lineStrong : c.line),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: VtText.label.copyWith(color: c.ink),
                            ),
                            Text(
                              body,
                              style: VtText.caption.copyWith(color: c.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return AcPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _headline(
            context,
            'Which sender to use',
            const AcPill(
              'Live, can lock people out',
              tone: AcTone.warn,
              icon: Icons.warning_amber_rounded,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'SMTP is the standard way one system hands email to another. Most '
            'email providers offer it.',
            style: VtText.body.copyWith(color: c.muted),
          ),
          if (!isOwner) ...[
            const SizedBox(height: 12),
            const AcBanner(
              'Only the owner can change who sends emails.',
              icon: Icons.lock_outline,
            ),
          ],
          Semantics(
            container: true,
            label: 'Which sender to use',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                option(
                  false,
                  "Supabase's built-in sender",
                  'For trying things out. $builtinLimit emails an hour, only '
                      'to your Supabase team.',
                ),
                option(
                  true,
                  'Your own email provider',
                  'For real users. Any provider that offers SMTP, such as '
                      'Resend, Postmark, Brevo, SendGrid, Amazon SES or '
                      'Mailgun.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ editor

  Widget _editor(BuildContext context, EmailState s) {
    final c = context.vt;
    final preset = presetFor(draft.host.text);
    final saved = s.saved;
    Widget gap() => const SizedBox(height: 16);
    return AcPanel(
      title: 'Your provider',
      lead: 'Fill these in from the SMTP page of your email provider.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Provider', style: VtText.label.copyWith(color: c.ink)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in emailPresets)
                _Chip(
                  label: p.name,
                  selected: p.id == preset.id && draft.host.text.isNotEmpty,
                  onTap: () => draft.usePreset(p),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Fills in the server address and port. You add the username and '
            'password from your provider.',
            style: VtText.caption.copyWith(color: c.muted),
          ),
          gap(),
          AcTextField(
            label: 'Server address',
            controller: draft.host,
            hint: preset.hostHelp,
            error: problems['host'],
            keyboardType: TextInputType.url,
            placeholder: 'smtp.example.com',
          ),
          gap(),
          AcTextField(
            label: 'Port',
            controller: draft.port,
            hint:
                'Usually 465, or 2525 for Postmark. The console can only test '
                '465, 2465, 2525 and 2587.',
            error: problems['port'],
            keyboardType: TextInputType.number,
            maxLength: 5,
          ),
          gap(),
          AcTextField(
            label: 'Username',
            controller: draft.user,
            hint: preset.userHelp,
            error: problems['user'],
          ),
          gap(),
          if (draft.keepsSavedPassword)
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Password', style: VtText.label.copyWith(color: c.ink)),
                  Text(
                    'Saved${saved?.updatedAt == null ? '' : ' on ${dateText(saved!.updatedAt!)}'}'
                    '${saved?.updatedBy == null ? '' : ' by ${saved!.updatedBy}'}'
                    '. It is never shown.',
                    style: VtText.body.copyWith(color: c.muted),
                  ),
                  AcLink(
                    'Replace password',
                    small: true,
                    onPressed: draft.replacePassword,
                  ),
                ],
              ),
            )
          else
            AcTextField(
              label: 'Password',
              controller: draft.password,
              obscure: true,
              hint: '${preset.passHelp} Once saved it is never shown again.',
              error: problems['password'],
              autofillHints: const [AutofillHints.password],
            ),
          gap(),
          AcTextField(
            label: 'Sender name',
            controller: draft.senderName,
            hint: 'The name people see, like VitalTable.',
            error: problems['senderName'],
            maxLength: 100,
          ),
          gap(),
          AcTextField(
            label: 'Sender address',
            controller: draft.senderEmail,
            hint:
                'An address on a domain your provider has verified, like '
                'hello@example.com.',
            error: problems['senderEmail'],
            keyboardType: TextInputType.emailAddress,
          ),
          gap(),
          AcTextField(
            label: 'Most emails in an hour',
            controller: draft.limit,
            hint:
                "Supabase stops sending above this, to protect your provider "
                'account. 30 suits most apps.',
            error: problems['limit'],
            keyboardType: TextInputType.number,
            maxLength: 4,
          ),
        ],
      ),
    );
  }

  Widget _savedDetails(BuildContext context, EmailState s) {
    final saved = s.saved;
    if (saved == null) return const SizedBox.shrink();
    return AcPanel(
      title: 'Your provider',
      child: Wrap(
        spacing: 40,
        children: [
          _fact(context, 'Server', '${saved.host}, port ${saved.port}'),
          if (saved.user.isNotEmpty) _fact(context, 'Username', saved.user),
          _fact(
            context,
            'Sends as',
            '${saved.senderName}, ${saved.senderEmail}',
          ),
          _fact(context, 'Limit', '${saved.hourlyLimit} emails an hour'),
        ],
      ),
    );
  }

  Widget _kept(BuildContext context, EmailSaved saved) => AcPanel(
    title: 'Saved provider details',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kept for when you switch back: ${saved.host}, sending as '
          '${saved.senderEmail}.',
          style: VtText.body.copyWith(color: context.vt.ink),
        ),
        const SizedBox(height: 12),
        AcButton(
          label: 'Remove saved details',
          kind: AcButtonKind.dangerOutline,
          onPressed: onRemove,
        ),
      ],
    ),
  );

  // -------------------------------------------------------------- test

  Widget _test(BuildContext context, EmailState s) {
    final c = context.vt;
    final result = draft.test;
    final stale =
        result != null && isOwner && result.signature != draft.signature;
    return AcPanel(
      title: 'Send a test email',
      lead: isOwner
          ? 'Sends one email through these details, before anything is '
                'saved. Saving your own provider needs a test that passed.'
          : 'Sends one email through the saved details.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AcTextField(
            label: 'Send it to',
            controller: draft.testTo,
            keyboardType: TextInputType.emailAddress,
            hint: 'Use an inbox you can check, ideally Gmail or Outlook.',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: AcButton(
              label: 'Send test email',
              icon: Icons.send_outlined,
              loading: testing,
              onPressed: testing ? null : onTest,
            ),
          ),
          if (problems['test'] != null && result == null) ...[
            const SizedBox(height: 10),
            AcErrorText(problems['test']!),
          ],
          if (result != null) ...[
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: _resultBox(context, result, stale: stale),
            ),
          ],
          if (stale) ...[
            const SizedBox(height: 8),
            Text(
              'The details have changed since this test. Send another to '
              'check them.',
              style: VtText.body.copyWith(color: c.error),
            ),
          ],
        ],
      ),
    );
  }

  static String _titleOf(String kind) => switch (kind) {
    'sent' => 'Test email sent',
    'auth' => 'Login refused',
    'connect' => 'Could not connect',
    'sender' => 'Sender address not allowed',
    'tls' => 'Secure connection failed',
    'port_blocked' => "This port can't be tested from here",
    'timeout' => 'No answer in time',
    _ => 'The test email was not sent',
  };

  Widget _resultBox(
    BuildContext context,
    EmailTestResult r, {
    required bool stale,
  }) {
    final domain = r.sender.contains('@') ? r.sender.split('@').last : '';
    final body = switch (r.kind) {
      'sent' =>
        'Your provider accepted it at ${timeText(r.at)}. It should arrive '
            'within a few minutes. If it does not, look in the spam folder, '
            "then in your provider's activity log. Accepted means your "
            'provider took it. Only the inbox can tell you it arrived.',
      'auth' =>
        "Your provider refused the username or password. Nothing was sent. "
            "Check both on your provider's SMTP page. Many providers want an "
            'API key or SMTP key as the password, not the password you sign '
            'in with.',
      'connect' =>
        "We couldn't reach ${r.host} on port ${r.port}. Nothing was sent. "
            'Check the server address and port. If they are right, the '
            'provider may be having trouble, so try again in a few minutes.',
      'sender' =>
        'Your provider accepted the login but refused to send from '
            '${r.sender}. Nothing was sent. This usually means '
            '${domain.isEmpty ? 'the domain' : domain} is not verified with '
            'your provider yet. Verify it there, then try again.',
      'tls' =>
        'We reached ${r.host}, but could not set up a secure connection on '
            'port ${r.port}. Nothing was sent. Check the port: most '
            'providers use 465.',
      'port_blocked' =>
        "Supabase doesn't allow outgoing email on ports 25 and 587, so we "
            "can't test it. Nothing was sent. Use port 465, or 2525 for "
            'Postmark.',
      'timeout' =>
        "${r.host} didn't answer in time. Nothing was sent. Try again in a "
            'few minutes.',
      _ =>
        'Your provider refused it for a reason we do not recognise. Nothing '
            "was sent. Check your provider's activity log.",
    };
    final c = context.vt;
    final (bg, fg, icon) = r.ok
        ? (c.brandContainer, c.onBrandContainer, Icons.check_circle_outline)
        : (c.errorContainer, c.error, Icons.error_outline);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, color: fg)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _titleOf(r.kind),
                    style: VtText.label.copyWith(color: fg),
                  ),
                ),
                const SizedBox(height: 4),
                Text(body, style: VtText.body.copyWith(color: c.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------- checklist

  Widget _checklist(BuildContext context) {
    final c = context.vt;
    final address = draft.senderEmail.text.trim().isNotEmpty
        ? draft.senderEmail.text.trim()
        : state?.saved?.senderEmail ?? '';
    final domain = address.contains('@')
        ? address.split('@').last
        : 'your domain';
    final items = [
      (
        'Domain verified with your provider',
        "Your provider's dashboard shows $domain as verified.",
      ),
      (
        'SPF record added',
        'A line in your DNS that says your provider may send email for '
            '$domain.',
      ),
      (
        'DKIM records added',
        'Keys in your DNS that let inboxes check each email really came '
            'from you. Your provider gives you the exact records to copy.',
      ),
      (
        'DMARC record, recommended',
        'Tells inboxes what to do with email that fails those two checks. '
            "Your provider's help pages suggest a safe first value.",
      ),
      (
        'Sender address on that domain',
        domain == 'your domain'
            ? 'The sender address ends in your own domain.'
            : 'The sender address ends in @$domain.',
      ),
    ];
    return AcPanel(
      title: "What the console can't check",
      lead:
          'We can tell whether your provider accepts an email. We cannot tell '
          'whether it reaches inboxes, or whether your provider has verified '
          'your domain. Check these once, in your provider and wherever your '
          "domain's DNS is managed. DNS is the public address book for your "
          'domain.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (title, body)) in items.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: c.sunken,
                        child: Text(
                          '${i + 1}',
                          style: VtText.caption.copyWith(color: c.ink),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: VtText.label.copyWith(color: c.ink),
                          ),
                          Text(
                            body,
                            style: VtText.body.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Then send a test to a Gmail or Outlook address and check it '
            'lands in the inbox, not spam.',
            style: VtText.caption.copyWith(color: c.muted),
          ),
        ],
      ),
    );
  }
}

/// A provider preset.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.brandContainer : c.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? c.brand : c.lineStrong),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check, size: 16, color: c.onBrandContainer),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: VtText.label.copyWith(
                      color: selected ? c.onBrandContainer : c.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "24 November 2026".
String dateText(DateTime t) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final l = t.toLocal();
  return '${l.day} ${months[l.month - 1]} ${l.year}';
}

/// "16:18".
String timeText(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}
