/// Email sending: what the server says about the sender, and the owner's
/// unsaved edits to it.
///
/// The server's actions are `email.get`, `email.test` (admin or owner),
/// `email.save` and `email.removeSaved` (owner). The password is only ever
/// held here while it is being typed and tested, then sent once with the
/// save, and never shown again.
library;

import 'package:flutter/widgets.dart';

import '../../data/models.dart';

Json _map(Object? v) => v is Map ? v.cast<String, Object?>() : const {};
String _s(Object? v) => v is String ? v : '';
String? _sn(Object? v) => v is String && v.isNotEmpty ? v : null;
int? _in(Object? v) => v is num ? v.toInt() : null;
DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// What Supabase itself is using now.
@immutable
class EmailLive {
  const EmailLive({
    required this.custom,
    this.host,
    this.port,
    this.senderEmail,
    this.senderName,
    this.hourlyLimit,
  });

  factory EmailLive.fromJson(Json j) => EmailLive(
    custom: j['custom'] == true,
    host: _sn(j['host']),
    port: _in(j['port']),
    senderEmail: _sn(j['sender_email']),
    senderName: _sn(j['sender_name']),
    hourlyLimit: _in(j['hourly_limit']),
  );

  final bool custom;
  final String? host;
  final int? port;
  final String? senderEmail;
  final String? senderName;
  final int? hourlyLimit;
}

/// The provider details kept in the console.
@immutable
class EmailSaved {
  const EmailSaved({
    required this.custom,
    required this.host,
    required this.port,
    required this.user,
    required this.senderName,
    required this.senderEmail,
    required this.hourlyLimit,
    required this.passwordSaved,
    this.updatedAt,
    this.updatedBy,
  });

  factory EmailSaved.fromJson(Json j) => EmailSaved(
    custom: j['mode'] == 'custom',
    host: _s(j['host']),
    port: _in(j['port']) ?? 465,
    user: _s(j['user']),
    senderName: _s(j['sender_name']),
    senderEmail: _s(j['sender_email']),
    hourlyLimit: _in(j['hourly_limit']) ?? EmailDraft.defaultLimit,
    passwordSaved: j['password_saved'] == true,
    updatedAt: _t(j['updated_at']),
    updatedBy: _sn(j['updated_by']),
  );

  final bool custom;
  final String host;
  final int port;
  final String user;
  final String senderName;
  final String senderEmail;
  final int hourlyLimit;
  final bool passwordSaved;
  final DateTime? updatedAt;
  final String? updatedBy;
}

/// The last test the server recorded.
@immutable
class EmailLastTest {
  const EmailLastTest({required this.ok, required this.kind, this.at});

  factory EmailLastTest.fromJson(Json j) =>
      EmailLastTest(ok: j['ok'] == true, kind: _s(j['kind']), at: _t(j['at']));

  final bool ok;
  final String kind;
  final DateTime? at;
}

/// `email.get`.
@immutable
class EmailState {
  const EmailState({
    required this.setup,
    required this.live,
    required this.saved,
    required this.lastTest,
    required this.version,
  });

  factory EmailState.fromJson(Json j) => EmailState(
    setup: _s(j['setup']).isEmpty ? 'ok' : _s(j['setup']),
    live: j['live'] is Map ? EmailLive.fromJson(_map(j['live'])) : null,
    saved: j['saved'] is Map ? EmailSaved.fromJson(_map(j['saved'])) : null,
    lastTest: j['last_test'] is Map
        ? EmailLastTest.fromJson(_map(j['last_test']))
        : null,
    version: _in(j['version']) ?? 0,
  );

  /// `ok`, `missing_token`, `rejected` or `unreachable`.
  final String setup;
  final EmailLive? live;
  final EmailSaved? saved;
  final EmailLastTest? lastTest;
  final int version;

  bool get ready => setup == 'ok' && live != null;

  /// Whether the console's own provider is the one in use.
  bool get customInUse => live?.custom ?? (saved?.custom ?? false);
}

/// A provider's usual SMTP details. Ports are ones the console can test
/// from Supabase, which does not allow outgoing mail on 25 or 587.
@immutable
class EmailPreset {
  const EmailPreset(
    this.id,
    this.name, {
    this.host = '',
    this.port = '',
    this.user,
    this.match,
    this.hostHelp,
    required this.userHelp,
    required this.passHelp,
  });

  final String id;
  final String name;
  final String host;
  final String port;
  final String? user;
  final RegExp? match;
  final String? hostHelp;
  final String userHelp;
  final String passHelp;

  bool matches(String h) =>
      id != 'other' && (match?.hasMatch(h) ?? host == h.trim().toLowerCase());
}

final emailPresets = <EmailPreset>[
  const EmailPreset(
    'resend',
    'Resend',
    host: 'smtp.resend.com',
    port: '465',
    user: 'resend',
    userHelp: 'For Resend this is always "resend".',
    passHelp: 'An API key from Resend, made under API keys.',
  ),
  const EmailPreset(
    'postmark',
    'Postmark',
    host: 'smtp.postmarkapp.com',
    port: '2525',
    userHelp: 'Your Postmark server API token.',
    passHelp: 'The same server API token again.',
  ),
  const EmailPreset(
    'brevo',
    'Brevo',
    host: 'smtp-relay.brevo.com',
    port: '465',
    userHelp: 'Your SMTP login, from the "SMTP and API" page in Brevo.',
    passHelp: 'An SMTP key from that same page. Not your Brevo password.',
  ),
  const EmailPreset(
    'sendgrid',
    'SendGrid',
    host: 'smtp.sendgrid.net',
    port: '465',
    user: 'apikey',
    userHelp: 'For SendGrid this is always "apikey".',
    passHelp: 'An API key from SendGrid.',
  ),
  EmailPreset(
    'ses',
    'Amazon SES',
    host: 'email-smtp.eu-west-2.amazonaws.com',
    port: '465',
    match: RegExp(r'^email-smtp\.[a-z0-9-]+\.amazonaws\.com$'),
    hostHelp: 'Change eu-west-2 to the region your SES account uses.',
    userHelp:
        'Your SES SMTP username, made in the SES console under SMTP '
        'settings. It is not your AWS sign-in.',
    passHelp: 'The SMTP password made with that username.',
  ),
  EmailPreset(
    'mailgun',
    'Mailgun',
    host: 'smtp.mailgun.org',
    port: '465',
    match: RegExp(r'^smtp\.(eu\.)?mailgun\.org$'),
    hostHelp: 'If your Mailgun account is in the EU, use smtp.eu.mailgun.org.',
    userHelp:
        'The SMTP login for your sending domain, like '
        'postmaster@mg.example.com.',
    passHelp: 'The SMTP password for that login.',
  ),
  const EmailPreset(
    'other',
    'Other',
    userHelp: "From your provider's SMTP settings page.",
    passHelp:
        "From your provider's SMTP settings page. Often an API key or SMTP "
        'key, not the password you sign in with.',
  ),
];

EmailPreset presetFor(String host) => emailPresets.firstWhere(
  (p) => p.matches(host),
  orElse: () => emailPresets.last,
);

/// A test the console sent, as it was sent.
@immutable
class EmailTestResult {
  const EmailTestResult({
    required this.ok,
    required this.kind,
    required this.at,
    required this.signature,
    required this.host,
    required this.port,
    required this.sender,
    this.receipt,
  });

  final bool ok;
  final String kind;
  final DateTime at;

  /// The details it tested, to tell when they have changed since.
  final String signature;
  final String host;
  final String port;
  final String sender;
  final String? receipt;
}

final _hostRe = RegExp(
  r'^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$',
);
final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// The ports the server will connect to for a test.
const allowedPorts = [465, 2465, 2525, 2587];

/// The owner's edits, kept while moving between sections.
class EmailDraft extends ChangeNotifier {
  static const defaultLimit = 30;

  bool custom = false;
  final host = TextEditingController();
  final port = TextEditingController();
  final user = TextEditingController();
  final password = TextEditingController();
  final senderName = TextEditingController();
  final senderEmail = TextEditingController();
  final limit = TextEditingController(text: '$defaultLimit');
  final testTo = TextEditingController();

  /// Typing a new password instead of keeping the saved one.
  bool replacingPassword = false;
  EmailTestResult? test;
  EmailSaved? _saved;

  List<TextEditingController> get _fields => [
    host,
    port,
    user,
    password,
    senderName,
    senderEmail,
    limit,
  ];

  EmailDraft() {
    for (final c in _fields) {
      c.addListener(_typed);
    }
    testTo.addListener(notifyListeners);
  }

  /// Whether the owner has changed anything since the last reset.
  bool _touched = false;

  void _typed() {
    _touched = true;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final c in [..._fields, testTo]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Starts again from what the server holds.
  void reset(EmailState? state, {String testAddress = ''}) {
    final s = state?.saved;
    _saved = s;
    custom = state?.customInUse ?? false;
    host.text = s?.host ?? '';
    port.text = s == null ? '' : '${s.port}';
    user.text = s?.user ?? '';
    password.clear();
    senderName.text = s?.senderName ?? '';
    senderEmail.text = s?.senderEmail ?? '';
    limit.text = '${s?.hourlyLimit ?? defaultLimit}';
    if (testTo.text.isEmpty) testTo.text = testAddress;
    replacingPassword = false;
    test = null;
    _touched = false;
    notifyListeners();
  }

  void choose({required bool custom}) {
    this.custom = custom;
    _touched = true;
    notifyListeners();
  }

  void usePreset(EmailPreset p) {
    if (p.id != 'other') {
      host.text = p.host;
      port.text = p.port;
    }
    if (p.user != null) user.text = p.user!;
    _touched = true;
    notifyListeners();
  }

  void replacePassword() {
    replacingPassword = true;
    notifyListeners();
  }

  void tested(EmailTestResult result) {
    test = result;
    notifyListeners();
  }

  /// Whether the saved password is the one in use.
  /// The server reuses the saved password only for the same server and
  /// username.
  bool get keepsSavedPassword =>
      (_saved?.passwordSaved ?? false) &&
      !replacingPassword &&
      password.text.isEmpty &&
      host.text.trim().toLowerCase() == _saved!.host &&
      user.text.trim() == _saved!.user;

  bool get _savedCustom => _saved?.custom ?? false;

  /// The details on the page, as the server takes them.
  Json details({bool withPassword = true}) => {
    'host': host.text.trim().toLowerCase(),
    'port': int.tryParse(port.text.trim()) ?? 0,
    'user': user.text.trim(),
    if (withPassword && !keepsSavedPassword) 'password': password.text,
    'sender_name': senderName.text.trim(),
    'sender_email': senderEmail.text.trim(),
  };

  /// Everything a test covers, password included (never shown).
  String get signature =>
      [...details().values, keepsSavedPassword ? '(saved)' : ''].join('\u0000');

  int? get hourlyLimit => int.tryParse(limit.text.trim());

  bool _detailsChanged() {
    final s = _saved;
    if (s == null) return true;
    return host.text.trim().toLowerCase() != s.host ||
        port.text.trim() != '${s.port}' ||
        user.text.trim() != s.user ||
        senderName.text.trim() != s.senderName ||
        senderEmail.text.trim() != s.senderEmail ||
        !keepsSavedPassword;
  }

  /// Whether there is anything to save.
  bool changedFrom(EmailState? state) {
    if (state == null || !state.ready) return false;
    final inUse = state.customInUse;
    if (custom != inUse) return true;
    if (!custom) return false;
    // Supabase already uses a sender this console has not saved: nothing
    // to save until the owner changes something.
    if (_saved == null) return _touched;
    return _detailsChanged() ||
        hourlyLimit != (_saved?.hourlyLimit ?? defaultLimit);
  }

  /// Problems with the edits, by field (`host`, `port`, `user`,
  /// `password`, `senderName`, `senderEmail`, `limit`) and `test`.
  Map<String, String> problems(EmailState? state) {
    if (!custom || !changedFrom(state)) return const {};
    final out = <String, String>{};
    final h = host.text.trim();
    if (h.isEmpty) {
      out['host'] = 'Enter the server address from your provider.';
    } else if (!_hostRe.hasMatch(h)) {
      out['host'] = 'Enter a server address like smtp.example.com.';
    }
    final p = int.tryParse(port.text.trim());
    if (p == null || p < 1 || p > 65535) {
      out['port'] = 'Enter the port number from your provider.';
    } else if (!allowedPorts.contains(p)) {
      out['port'] =
          'Use port 465, or 2525 for Postmark. Supabase only lets the console '
          'test these: ${allowedPorts.join(', ')}.';
    }
    if (user.text.trim().isEmpty) {
      out['user'] = 'Enter the username from your provider.';
    }
    if (!keepsSavedPassword && password.text.isEmpty) {
      out['password'] = 'Enter the password from your provider.';
    }
    if (senderName.text.trim().isEmpty) {
      out['senderName'] = 'Enter the name people see, like VitalTable.';
    } else if (senderName.text.trim().length > 100) {
      out['senderName'] = 'Use 100 characters or fewer.';
    }
    if (!_emailRe.hasMatch(senderEmail.text.trim())) {
      out['senderEmail'] = 'Enter an email address, like hello@example.com.';
    }
    final l = hourlyLimit;
    if (l == null || l < 1 || l > 1000) {
      out['limit'] = 'Enter a whole number from 1 to 1000.';
    }
    final t = test;
    // The server takes no custom sender without a passing test of
    // exactly what is saved, even when only the limit changed.
    if (out.isEmpty && (t == null || !t.ok || t.signature != signature)) {
      out['test'] = 'Send a test email with these details first.';
    }
    return out;
  }

  /// What a save sends.
  Json saveParams(EmailState state) => custom
      ? {
          'mode': 'custom',
          'version': state.version,
          'details': details(),
          'hourly_limit': hourlyLimit,
          'receipt': test?.receipt,
        }
      : {'mode': 'builtin', 'version': state.version};

  /// The review's lines: (what, before, after).
  List<(String, String, String)> diff(EmailState state) {
    final s = _saved;
    final inUse = state.customInUse;
    String sender(bool c, String h) => c
        ? 'Your own email provider${h.isEmpty ? '' : ' ($h)'}'
        : "Supabase's built-in sender";
    final lines = <(String, String, String)>[];
    final shownHost = host.text.trim().toLowerCase();
    if (custom != inUse) {
      lines.add((
        'Which sender to use',
        sender(inUse, s?.host ?? ''),
        sender(custom, custom ? shownHost : ''),
      ));
    }
    if (!custom) return lines;
    String or(String v) => v.isEmpty ? '(empty)' : v;
    void line(String what, String before, String after) {
      if (before != after) lines.add((what, or(before), or(after)));
    }

    final was = _savedCustom || s != null;
    line('Server address', was ? s?.host ?? '' : '', shownHost);
    line('Port', was && s != null ? '${s.port}' : '', port.text.trim());
    line('Username', s?.user ?? '', user.text.trim());
    if (!keepsSavedPassword) {
      lines.add((
        'Password',
        (s?.passwordSaved ?? false) ? 'The saved password (hidden)' : '(empty)',
        'A new password (hidden)',
      ));
    }
    line('Sender name', s?.senderName ?? '', senderName.text.trim());
    line('Sender address', s?.senderEmail ?? '', senderEmail.text.trim());
    final before = s?.hourlyLimit;
    final after = hourlyLimit;
    if (before != after) {
      lines.add((
        'Most emails in an hour',
        before == null ? '(empty)' : '$before emails an hour',
        '$after emails an hour',
      ));
    }
    return lines;
  }
}
