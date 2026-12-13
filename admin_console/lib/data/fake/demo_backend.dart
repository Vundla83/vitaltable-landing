import 'dart:math';

import '../models.dart';
import 'fake_admin_api.dart';
import 'fake_auth_gateway.dart';

/// Who may call each `admin-api` action, straight from the contract table:
/// `P` before two-step, `R` any admin, `W` owner or admin, `O` owner only.
const adminActionRoles = <String, String>{
  'me.get': 'P',
  'me.update': 'R',
  'me.recovery.use': 'P',
  'me.recovery.regenerate': 'R',
  'me.setup.complete': 'P',
  'me.leave': 'R',
  'overview.get': 'R',
  'analytics.get': 'R',
  'health.get': 'R',
  'users.list': 'R',
  'users.get': 'R',
  'users.grant': 'W',
  'users.delete': 'W',
  'providers.get': 'R',
  'providers.usage': 'R',
  'providers.setKey': 'W',
  'providers.removeKey': 'W',
  'providers.test': 'W',
  'providers.setModel': 'W',
  'providers.setActive': 'W',
  'providers.setFallback': 'W',
  'payments.get': 'R',
  'payments.setSecretKey': 'O',
  'payments.testSecretKey': 'O',
  'payments.removeSecretKey': 'O',
  'payments.newWebhookSecret': 'O',
  'payments.setAppKey': 'O',
  'settings.get': 'R',
  'settings.save': 'W',
  'email.get': 'R',
  'email.test': 'W',
  'email.save': 'O',
  'email.removeSaved': 'O',
  'admins.list': 'R',
  'admins.invite': 'O',
  'admins.resend': 'O',
  'admins.setRole': 'O',
  'admins.remove': 'O',
  'admins.resetTwoStep': 'O',
  'admins.transfer': 'O',
  'activity.list': 'R',
  'activity.export': 'W',
};

/// The whole server, in memory, with example.com data for every page. It
/// backs the `FAKE_API` build (`FakeAdminApi(DemoBackend(auth).handlers)`)
/// and is a ready source of contract-shaped data for tests.
///
/// It enforces the same gate as the real function (`not_admin`,
/// `mfa_required`, `forbidden`), so signing in to the demo as a Viewer
/// behaves like one. Who you are comes from the email you sign in with:
///
/// - `dana.…` or `admin…`: an Admin; `priya.…` or `viewer…`: a Viewer;
/// - `sam.…` or `new.…`: an invited Viewer who has not set up two-step;
/// - `jo.…`: an app account that is not an admin (the no-access screen);
/// - anything else: the Owner.
///
/// Special inputs: a recovery code containing `used` is refused; an API
/// key containing `bad` is rejected by the provider, one containing
/// `offline` cannot be tested.
class DemoBackend {
  DemoBackend(this._auth, {DateTime? now})
    : _now = (now ?? DateTime.now()).toUtc() {
    _seed();
  }

  final FakeAuthGateway _auth;
  final DateTime _now;
  final _rng = Random(7);

  late final List<Json> _users;
  late final List<Json> _admins;
  late final List<Json> _log;
  late final List<Json> _settings;
  late final List<Json> _providers;
  late final List<int> _signups;
  late final List<int> _plans;
  late final List<int> _failed;
  final Map<String, int> _recoveryLeft = {};
  final Set<String> _setupDone = {};
  final Map<String, String> _names = {};
  int _logSeq = 100;
  String? _fallback = 'claude';

  /// One handler per action in the contract.
  late final Map<String, FakeHandler> handlers = {
    for (final action in adminActionRoles.keys)
      action: (params) => _gate(action, params),
  };

  // ---------------------------------------------------------------- who

  String get _email => _auth.email ?? '';

  AdminRole? get _role {
    final e = _email;
    if (e.isEmpty || e.startsWith('jo.')) return null;
    // Someone on the admins list has the role the list says, so a role
    // change or an ownership transfer shows at once.
    for (final a in _admins) {
      if (a['email'] == e) return AdminRole.parse(a['role']);
    }
    if (e.startsWith('dana.') || e.startsWith('admin')) return AdminRole.admin;
    if (e.startsWith('priya.') ||
        e.startsWith('viewer') ||
        e.startsWith('sam.') ||
        e.startsWith('new.')) {
      return AdminRole.viewer;
    }
    return AdminRole.owner;
  }

  bool get _invited =>
      (_email.startsWith('sam.') || _email.startsWith('new.')) &&
      !_setupDone.contains(_email);

  String get _name =>
      _names[_email] ??
      switch (_email) {
        'maya@example.com' => 'Maya Lindqvist',
        'dana.okafor@example.com' => 'Dana Okafor',
        'priya.nair@example.com' => 'Priya Nair',
        _ => _invited ? '' : _email.split('@').first,
      };

  Json _me() => {
    'user_id': 'adm_${_email.hashCode.toRadixString(16)}',
    'email': _email,
    'name': _name,
    'role': _role!.name,
    'status': _invited ? 'invited' : 'active',
    'two_step_on': _auth.hasVerifiedFactor,
    'recovery_left': _recoveryLeft[_email] ?? (_invited ? 0 : 8),
  };

  Object? _gate(String action, Json p) {
    if (!_auth.signedIn) {
      throw const ApiFailure('unauthenticated', 'Sign in first.');
    }
    final role = _role;
    if (role == null) {
      throw const ApiFailure('not_admin', 'This account is not an admin.');
    }
    final need = adminActionRoles[action]!;
    if (need != 'P') {
      // Also refused while two-step is off for this admin, even on a
      // session that passed it earlier (after a reset or a recovery code).
      if (!_auth.aal2 || _invited || !_auth.hasVerifiedFactor) {
        throw const ApiFailure('mfa_required', 'Finish two-step sign-in.');
      }
      if (need == 'W' && role == AdminRole.viewer) {
        throw const ApiFailure('forbidden', 'You have view-only access.');
      }
      if (need == 'O' && role != AdminRole.owner) {
        throw const ApiFailure('forbidden', 'Only the owner can do this.');
      }
    }
    return _run(action, p);
  }

  Object? _run(String action, Json p) => switch (action) {
    'me.get' => _me(),
    'me.update' => _meUpdate(p),
    'me.recovery.use' => _recoveryUse(p),
    'me.recovery.regenerate' => _regenerate(),
    'me.setup.complete' => _setupComplete(),
    'me.leave' => _leave(),
    'overview.get' => _overview(_days(p)),
    'analytics.get' => _analytics(_days(p)),
    'health.get' => _health(p['reason'] as String?),
    'users.list' => _usersList(p),
    'users.get' => _userDetail(_user(p['id'])),
    'users.grant' => _grant(p),
    'users.delete' => _deleteUser(p),
    'providers.get' => _providersState(),
    'providers.usage' => _usage(p),
    'providers.setKey' => _setKey(p),
    'providers.removeKey' => _removeKey(p),
    'providers.test' => _testProvider(p),
    'providers.setModel' => _setModel(p),
    'providers.setActive' => _setActive(p),
    'providers.setFallback' => _setFallback(p),
    'payments.get' => _payments,
    'payments.setSecretKey' => _setSecretKey(p),
    'payments.testSecretKey' => _testSecretKey(),
    'payments.removeSecretKey' => _removeSecretKey(),
    'payments.newWebhookSecret' => _newWebhookSecret(),
    'payments.setAppKey' => _setAppKey(p),
    'settings.get' => _settings,
    'settings.save' => _saveSettings(p),
    'email.get' => _emailGet(),
    'email.test' => _emailTest(p),
    'email.save' => _emailSave(p),
    'email.removeSaved' => _emailRemove(p),
    'admins.list' => _adminRows(),
    'admins.invite' => _invite(p),
    'admins.resend' => _resend(p),
    'admins.setRole' => _setRole(p),
    'admins.remove' => _removeAdmin(p),
    'admins.resetTwoStep' => _resetTwoStep(p),
    'admins.transfer' => _transfer(p),
    'activity.list' => _activity(p),
    'activity.export' => {'csv': _csv(_filterLog(p))},
    _ => throw ApiFailure('invalid', 'Unknown action "$action".'),
  };

  // --------------------------------------------------------------- seed

  String _iso(DateTime t) => t.toIso8601String();
  DateTime _ago({int days = 0, int hours = 0, int minutes = 0}) =>
      _now.subtract(Duration(days: days, hours: hours, minutes: minutes));
  String _day(int daysAgo) => _iso(_ago(days: daysAgo)).substring(0, 10);

  void _seed() {
    _signups = [
      for (var i = 0; i < 180; i++)
        max(0, (9 + i * 0.05 + sin(i / 3.3) * 4 + _rng.nextInt(6)).round()),
    ];
    _plans = [
      for (var i = 0; i < 180; i++)
        max(0, (_signups[i] * 1.7 + _rng.nextInt(8)).round()),
    ];
    _failed = [
      for (var i = 0; i < 180; i++)
        _rng.nextInt(10) < 3 ? _rng.nextInt(3) + (i > 174 ? 1 : 0) : 0,
    ];

    const people = [
      ('amelia.hart@example.com', 0, false, 2, 1, 0, 'email'),
      ('liam.okeke@example.com', 1, false, 2, 3, 0, 'apple'),
      ('sofia.marino@example.com', 2, true, 0, 9, 0, 'apple'),
      ('noah.fischer@example.com', 3, false, 0, 3, 0, 'email'),
      ('hana.kobayashi@example.com', 5, false, 3, 0, 5, 'email'),
      ('oliver.grant@example.com', 8, true, 0, 22, 0, 'email'),
      ('zainab.yusuf@example.com', 11, false, 1, 2, 0, 'apple'),
      ('mateo.alvarez@example.com', 14, false, 0, 3, 1, 'email'),
      ('ingrid.solberg@example.com', 19, true, 0, 31, 1, 'apple'),
      ('callum.reid@example.com', 26, false, 0, 3, 2, 'email'),
      ('yuki.tanaka@example.com', 33, true, 0, 47, 0, 'email'),
      ('fatima.rahman@example.com', 47, false, 2, 1, 1, 'email'),
      ('george.whitlock@example.com', 72, true, 0, 58, 2, 'apple'),
      ('erin.doyle@example.com', 120, true, 0, 12, 3, 'email'),
      (
        'a.very.long.email.address.to.test.the.layout@example.com',
        96,
        false,
        3,
        0,
        96,
        'email',
      ),
    ];
    _users = [
      for (final (i, u) in people.indexed)
        {
          'id': 'usr_${(0x7c2e0a41 + i * 7919).toRadixString(16)}',
          'email': u.$1,
          'joined_at': _iso(_ago(days: u.$2, hours: 3 + i)),
          'is_pro': u.$3,
          'free_left': u.$4,
          'plans': u.$5,
          'last_active_at': _iso(_ago(days: u.$6, minutes: 17 * (i + 1))),
          'signs_in_with': u.$7,
          'store': u.$3 ? (u.$7 == 'apple' ? 'app_store' : 'play') : null,
          'renews_at': u.$3 ? _iso(_now.add(Duration(days: 4 + i))) : null,
          'grants': <Json>[],
          'start_free': 3,
        },
    ];
    (_users[1]['grants']! as List).add({
      'amount': 2,
      'by': 'Tomás Rivera',
      'at': _iso(_ago(hours: 9)),
      'reason': 'Plan failed twice',
    });

    _admins = [
      _admin('Maya Lindqvist', 'maya@example.com', 'owner', seenHours: 0),
      _admin('Dana Okafor', 'dana.okafor@example.com', 'admin', seenHours: 4),
      _admin('Tomás Rivera', 'tomas.rivera@example.com', 'admin', seenHours: 9),
      _admin('Priya Nair', 'priya.nair@example.com', 'viewer', seenHours: 100),
      _admin(
        'Elin Brandt',
        'elin.brandt@example.com',
        'viewer',
        twoStep: 'pending',
      ),
      _admin(
        '',
        'sam.whitfield@example.com',
        'viewer',
        status: 'invited',
        twoStep: 'none',
        invitedHours: 5,
      ),
      _admin(
        '',
        'ravi.menon@example.com',
        'admin',
        status: 'expired',
        twoStep: 'none',
        invitedHours: 14 * 24,
      ),
    ];

    _settings = [
      for (final (i, s) in <(String, Object, String, int)>[
        ('freePlans', 3, 'Maya Lindqvist', 12),
        ('shareProOnly', true, 'Maya Lindqvist', 41),
        ('termsUrl', 'https://example.com/terms', 'Maya Lindqvist', 41),
        ('privacyUrl', 'https://example.com/privacy', 'Maya Lindqvist', 41),
        ('supportEmail', 'help@example.com', 'Maya Lindqvist', 41),
        ('timeout', 60, 'Dana Okafor', 3),
        ('attempts', 2, 'Maya Lindqvist', 41),
        ('dailyCap', 10, 'Maya Lindqvist', 41),
        (
          'dailyCapMsg',
          "You've created a lot of plans today. You can create more tomorrow.",
          'Maya Lindqvist',
          41,
        ),
        ('spendWarn', 15, 'Maya Lindqvist', 41),
        ('maint', false, 'Maya Lindqvist', 6),
        (
          'maintMsg',
          "We're making some improvements. VitalTable will be back shortly.",
          'Maya Lindqvist',
          6,
        ),
        ('minVersion', '1.1.9', 'Maya Lindqvist', 41),
        (
          'updateMsg',
          'Please update VitalTable to keep creating plans.',
          'Maya Lindqvist',
          41,
        ),
        ('annOn', false, 'Dana Okafor', 27),
        ('annMsg', '', 'Dana Okafor', 27),
        ('rcEntitlement', 'premium', 'Maya Lindqvist', 41),
        ('rcPackage', 'rc_monthly', 'Maya Lindqvist', 41),
      ].indexed)
        {
          'key': s.$1,
          'value': s.$2,
          'version': 1 + i % 3,
          'updated_by': s.$3,
          'updated_at': _iso(_ago(days: s.$4)),
          'editable': true,
        },
      {
        'key': 'latestVersion',
        'value': '2.0.0',
        'version': 1,
        'updated_by': null,
        'updated_at': null,
        'editable': false,
      },
    ];

    // The same models, cheapest first, as the server offers
    // (supabase/functions/_shared/pricing.ts, MODELS). Cost per plan is its
    // estimate for a typical plan (500 tokens in, 3,500 out); Cloudflare is
    // counted in neurons, so it has none. Keep the two in step.
    const models = <String, List<(String, String, double?)>>{
      'claude': [
        ('claude-haiku-5-5', 'Claude Haiku 5.5', 0.0018),
        ('claude-sonnet-5-5', 'Claude Sonnet 5.5', 0.036),
        ('claude-opus-5-5', 'Claude Opus 5.5', 0.072),
      ],
      'gemini': [
        ('gemini-2.5-flash-lite', 'Gemini 2.5 Flash-Lite', 0.00145),
        ('gemini-3.5-flash-lite', 'Gemini 3.5 Flash-Lite', 0.0089),
        ('gemini-3.6-flash', 'Gemini 3.6 Flash', 0.027),
      ],
      'openai': [
        ('gpt-6-luna', 'GPT-6 Luna', 0.0018),
        ('gpt-6.1-terra', 'GPT-6.1 Terra', 0.018),
        ('gpt-6.2-sol', 'GPT-6.2 Sol', 0.036),
      ],
      'cloudflare': [
        (
          '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
          'Llama 3.3 70B Fast',
          null,
        ),
        ('@cf/meta/llama-3.1-8b-instruct', 'Llama 3.1 8B', null),
      ],
    };
    Json provider(
      String id,
      String name,
      String maker, {
      String? last4,
      bool active = false,
      String? accountId,
    }) => {
      'id': id,
      'name': name,
      'maker': maker,
      'model': models[id]!.first.$1,
      'models': [
        for (final m in models[id]!)
          {'id': m.$1, 'label': m.$2, 'cost_per_plan': m.$3},
      ],
      'is_active': active,
      'is_fallback': false,
      'key': last4 == null
          ? null
          : {
              'last4': last4,
              'updated_at': _iso(_ago(days: 23)),
              'updated_by': 'Maya Lindqvist',
            },
      'account_id': accountId,
      'test': last4 == null
          ? null
          : {
              'ok': true,
              'at': _iso(_ago(hours: 6)),
              'ms': 820,
              'error_kind': null,
            },
    };
    _providers = [
      provider('claude', 'Claude', 'Anthropic', last4: 'q7Xd'),
      provider('gemini', 'Gemini', 'Google', last4: 'm2Pk', active: true),
      provider('openai', 'OpenAI', 'OpenAI'),
      provider(
        'cloudflare',
        'Cloudflare Workers AI',
        'Cloudflare',
        last4: 'e91a',
        accountId: '0a1b2c3d4e5f60718293a4b5c6d7e8f9',
      ),
    ];

    _log = [];
    const entries = [
      (
        4,
        'Dana Okafor',
        'AI provider',
        'Switched plan creation from Cloudflare Workers AI to Gemini',
        'cloudflare',
        'gemini',
      ),
      (
        9,
        'Tomás Rivera',
        'Users',
        'Gave liam.okeke@example.com 2 free plans',
        null,
        null,
      ),
      (
        30,
        'Maya Lindqvist',
        'Admins',
        'Invited sam.whitfield@example.com as a Viewer',
        null,
        null,
      ),
      (72, 'Dana Okafor', 'Settings', 'Changed "Give up after"', 45, 60),
      (
        150,
        'Maya Lindqvist',
        'Settings',
        'Turned maintenance mode off',
        true,
        false,
      ),
      (
        151,
        'Maya Lindqvist',
        'Settings',
        'Turned maintenance mode on',
        false,
        true,
      ),
      (
        290,
        'Maya Lindqvist',
        'Settings',
        'Changed "Free plans for new users"',
        2,
        3,
      ),
      (
        330,
        'Maya Lindqvist',
        'Admins',
        'Invited ravi.menon@example.com as an Admin',
        null,
        null,
      ),
      (
        552,
        'Maya Lindqvist',
        'AI provider',
        'Replaced the Gemini key',
        null,
        null,
      ),
      (
        640,
        'Dana Okafor',
        'Settings',
        'Turned the announcement off',
        true,
        false,
      ),
      (
        700,
        'Maya Lindqvist',
        'Users',
        'Deleted the account of a deleted account',
        null,
        null,
      ),
      (
        980,
        'Maya Lindqvist',
        'Admins',
        'Changed Priya Nair from Admin to Viewer',
        'admin',
        'viewer',
      ),
    ];
    for (final e in entries) {
      _log.add({
        'id': 'log_${_logSeq++}',
        'at': _iso(_ago(hours: e.$1, minutes: 7)),
        'who': e.$2,
        'area': e.$3,
        'summary': e.$4,
        'before': e.$5,
        'after': e.$6,
      });
    }
    for (var i = 0; i < 16; i++) {
      _log.add({
        'id': 'log_${_logSeq++}',
        'at': _iso(_ago(days: 45 + i * 2, hours: i)),
        'who': i.isEven ? 'Maya Lindqvist' : 'Dana Okafor',
        'area': const ['Settings', 'AI provider', 'Users', 'Admins'][i % 4],
        'summary': const [
          'Changed "Most plans one person can create in a day"',
          'Tested the Claude key',
          'Gave hana.kobayashi@example.com 1 free plan',
          'Signed in with a recovery code',
        ][i % 4],
        'before': i % 4 == 0 ? 8 + i % 3 : null,
        'after': i % 4 == 0 ? 10 : null,
      });
    }
  }

  Json _admin(
    String name,
    String email,
    String role, {
    String status = 'active',
    String twoStep = 'on',
    int? seenHours,
    int? invitedHours,
  }) => {
    'user_id': 'adm_${email.hashCode.toRadixString(16)}',
    'email': email,
    'name': name,
    'role': role,
    'status': status,
    'two_step': twoStep,
    'last_sign_in_at': seenHours == null
        ? null
        : _iso(_ago(hours: seenHours, minutes: 8)),
    'invited_at': _iso(_ago(hours: invitedHours ?? 24 * 60)),
    'accepted_at': status == 'active' ? _iso(_ago(days: 59)) : null,
  };

  void _addLog(String area, String summary, {Object? before, Object? after}) {
    _log.insert(0, {
      'id': 'log_${_logSeq++}',
      'at': _iso(DateTime.now().toUtc()),
      'who': _name.isEmpty ? _email : _name,
      'area': area,
      'summary': summary,
      'before': before,
      'after': after,
    });
  }

  // ----------------------------------------------------------------- me

  List<String> _newCodes() {
    const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
    String part() =>
        List.generate(4, (_) => letters[_rng.nextInt(letters.length)]).join();
    return [for (var i = 0; i < 10; i++) '${part()}-${part()}'];
  }

  Json _meUpdate(Json p) {
    final name = (p['name'] as String? ?? '').trim();
    if (name.isEmpty || name.length > 60) {
      throw const ApiFailure('invalid', 'Enter a name of up to 60 characters.');
    }
    _names[_email] = name;
    for (final a in _admins) {
      if (a['email'] == _email) a['name'] = name;
    }
    return _me();
  }

  Json _recoveryUse(Json p) {
    final code = (p['code'] as String? ?? '').trim().toLowerCase();
    if (code.length < 8 || code.contains('used')) {
      throw const ApiFailure(
        'invalid',
        'That code has already been used, or is not one of yours.',
      );
    }
    final left = _recoveryLeft[_email] ?? 8;
    _recoveryLeft[_email] = max(0, left - 1);
    _addLog('Admins', 'Signed in with a recovery code');
    // As on the real server: the authenticator goes, and with it every
    // session this person has.
    _auth.dropFactor(signOut: true);
    return {'ok': true};
  }

  Json _regenerate() {
    _recoveryLeft[_email] = 10;
    _addLog('Admins', 'Generated new recovery codes');
    return {'codes': _newCodes()};
  }

  Json _setupComplete() {
    if (!_auth.aal2) {
      throw const ApiFailure('mfa_required', 'Confirm a code first.');
    }
    final first = _invited;
    if (!first) return {'codes': <String>[]};
    _setupDone.add(_email);
    _recoveryLeft[_email] = 10;
    _addLog('Admins', 'Set up two-step sign-in');
    return {'codes': _newCodes()};
  }

  Json _leave() {
    if (_role == AdminRole.owner) {
      throw const ApiFailure('forbidden', "The owner can't leave.");
    }
    _addLog('Admins', '$_name left the console');
    _admins.removeWhere((a) => a['email'] == _email);
    return {'ok': true};
  }

  // -------------------------------------------------------------- watch

  int _days(Json p) => switch (p['days']) {
    7 => 7,
    90 => 90,
    _ => 30,
  };

  List<Json> _points(List<num> series, int days) => [
    for (var i = 0; i < days; i++)
      {'day': _day(days - 1 - i), 'v': series[series.length - days + i]},
  ];

  int _sum(List<int> s, int days, {bool previous = false}) {
    final end = s.length - (previous ? days : 0);
    return s.sublist(end - days, end).fold(0, (a, b) => a + b);
  }

  Json _planStatus() {
    final active = _providers.firstWhere((p) => p['is_active'] == true);
    final fb = _fallback == null
        ? null
        : _providers.firstWhere((p) => p['id'] == _fallback);
    final ok = _usable(active);
    final covered = !ok && fb != null && _usable(fb);
    final model = (active['models']! as List).cast<Json>().firstWhere(
      (m) => m['id'] == active['model'],
    );
    return {
      'state': ok ? 'ok' : (covered ? 'covered' : 'down'),
      'headline': ok
          ? 'Plans are being created normally'
          : covered
          ? 'Plans are being created by the fallback'
          : "Plans can't be created right now",
      'detail': ok
          ? 'The last plan was created 4 minutes ago and took 11 seconds.'
          : covered
          ? '${active['name']} is not working, so ${fb['name']} is writing plans instead.'
          : '${active['name']} is not working and there is no fallback to take over.',
      'active': {
        'id': active['id'],
        'name': active['name'],
        'model_label': model['label'],
      },
      'fallback': fb == null ? null : {'id': fb['id'], 'name': fb['name']},
      'first_time_pct': 96.4,
      'last_plan_at': _iso(_ago(minutes: 4)),
      'typical_wait_s': 11,
    };
  }

  List<Json> _attention() {
    final out = <Json>[];
    for (final p in _providers) {
      final test = p['test'] as Json?;
      if (p['key'] != null && test != null && test['ok'] != true) {
        out.add({
          'tone': p['is_active'] == true ? 'bad' : 'warn',
          'text': "${p['name']} did not accept the saved key.",
          'link_label': 'Fix the key',
          'go': 'provider',
          'sel': p['id'],
        });
      }
    }
    out.add({
      'tone': 'warn',
      'text': 'Cloudflare has used 86% of today\'s free allowance.',
      'link_label': 'See usage',
      'go': 'provider',
      'sel': 'cloudflare',
    });
    out.add({
      'tone': 'info',
      'text': 'An invite to ravi.menon@example.com has expired.',
      'link_label': 'Open Admins',
      'go': 'admins',
    });
    return out;
  }

  Json _overview(int days) {
    final plans = _sum(_plans, days);
    final failed = _sum(_failed, days);
    final usedAll = _users.where((u) => u['free_left'] == 0).length * 31;
    return {
      'status': _planStatus(),
      'cells': {
        'signups': {
          'value': _sum(_signups, days),
          'prev': _sum(_signups, days, previous: true),
        },
        'plans': {'value': plans, 'prev': _sum(_plans, days, previous: true)},
        'used_all_free': {'value': usedAll, 'pct': 38.5},
        'pro': {'value': 212, 'joined': (days / 3).round()},
        'failed': {
          'value': failed,
          'pct': plans == 0 ? 0 : (failed / plans * 1000).round() / 10,
        },
        'ai_today': {'requests': _plans.last + _failed.last, 'cost': 0.42},
      },
      'series': {
        'signups': _points(_signups, days),
        'plans': _points(_plans, days),
      },
      'attention': _attention(),
      'latest': _log.take(5).toList(),
    };
  }

  Json _analytics(int days) {
    final signed = _sum(_signups, days);
    return {
      'signups': _points(_signups, days),
      'plans': _points(_plans, days),
      'fail_rate': _points([
        for (var i = 0; i < _plans.length; i++)
          _plans[i] == 0 ? 0 : (_failed[i] / _plans[i] * 1000).round() / 10,
      ], days),
      'funnel': {
        'signed_up': signed,
        'first_plan': (signed * 0.81).round(),
        'used_all_free': (signed * 0.39).round(),
        'subscribed': (signed * 0.11).round(),
      },
      'top': {
        'diets': [
          for (final (i, d) in const [
            'No preference',
            'Vegetarian',
            'Halal',
            'Vegan',
            'Gluten free',
            'Keto',
            'Dairy free',
          ].indexed)
            {'label': d, 'v': (signed * 0.4 / (i + 1)).round()},
        ],
        'goals': [
          for (final (i, d) in const [
            'Eat healthier',
            'Lose weight',
            'Save money',
            'Build muscle',
          ].indexed)
            {'label': d, 'v': (signed * 0.45 / (i + 1)).round()},
        ],
        'households': [
          for (final (i, d) in const [
            '2 people',
            '1 person',
            '4 people',
            '3 people',
            '5 or more',
          ].indexed)
            {'label': d, 'v': (signed * 0.35 / (i + 1)).round()},
        ],
      },
    };
  }

  static const _why = {
    'slow': (
      'Took too long',
      'No reply within the time limit, after every try.',
    ),
    'busy': (
      'Provider was busy',
      'The provider said it had too many requests.',
    ),
    'bad': (
      "Reply wasn't a usable plan",
      'The reply could not be read as a 7-day plan.',
    ),
    'key': (
      'Provider refused the key',
      'The AI provider did not accept the saved key.',
    ),
    'limit': (
      'Daily allowance used up',
      "Cloudflare's free allowance for the day had run out.",
    ),
  };

  Json _health(String? reason) {
    const fails = [
      (0, 27, 3, 'gemini', 'slow'),
      (2, 1, 6, 'gemini', 'busy'),
      (3, 46, 10, 'gemini', 'busy'),
      (9, 34, 1, 'cloudflare', 'slow'),
      (9, 37, 1, 'cloudflare', 'bad'),
      (21, 43, 7, 'cloudflare', 'busy'),
      (30, 18, 11, 'cloudflare', 'bad'),
      (47, 4, 9, 'cloudflare', 'limit'),
      (82, 46, 12, 'cloudflare', 'slow'),
      (107, 33, -1, 'cloudflare', 'slow'),
    ];
    final all = [
      for (final f in fails)
        {
          'at': _iso(_ago(hours: f.$1, minutes: f.$2)),
          'provider': f.$4,
          'reason_kind': f.$5,
          'reason_text': _why[f.$5]!.$2,
          'user_id': f.$3 < 0 ? null : _users[f.$3]['id'],
          'email': f.$3 < 0 ? null : _users[f.$3]['email'],
          'tries': 2,
          'user_gone': f.$3 < 0,
          'was_fallback': f.$1 == 9,
        },
    ];
    final kinds = <String, int>{};
    for (final f in all) {
      kinds.update(
        f['reason_kind']! as String,
        (v) => v + 1,
        ifAbsent: () => 1,
      );
    }
    return {
      'status': _planStatus(),
      'services': [
        {'name': 'App database', 'state': 'ok', 'note': 'Responding normally.'},
        {'name': 'Sign-in', 'state': 'ok', 'note': 'Responding normally.'},
        {
          'name': 'Plan creation',
          'state': _planStatus()['state'] == 'ok' ? 'ok' : 'warn',
          'note': _planStatus()['headline'],
        },
        {
          'name': 'Subscriptions',
          'state': 'ok',
          'note': 'Last update from RevenueCat 12 minutes ago.',
        },
      ],
      'failures': [
        for (final f in all)
          if (reason == null || reason == 'all' || f['reason_kind'] == reason)
            f,
      ],
      'reasons': [
        for (final e in kinds.entries)
          {'kind': e.key, 'label': _why[e.key]!.$1, 'count': e.value},
      ],
    };
  }

  // -------------------------------------------------------------- users

  Json _row(Json u) => {
    for (final k in const [
      'id',
      'email',
      'joined_at',
      'is_pro',
      'free_left',
      'plans',
      'last_active_at',
    ])
      k: u[k],
  };

  Json _user(Object? id) => _users.firstWhere(
    (u) => u['id'] == id,
    orElse: () =>
        throw const ApiFailure('not_found', 'This account no longer exists.'),
  );

  Json _usersList(Json p) {
    final q = (p['q'] as String? ?? '').trim().toLowerCase();
    final filter = p['filter'] as String? ?? 'all';
    final page = max(1, (p['page'] as num? ?? 1).toInt());
    final found = _users.where((u) {
      if (q.isNotEmpty && !(u['email']! as String).contains(q)) return false;
      return switch (filter) {
        'pro' => u['is_pro'] == true,
        'free' => u['is_pro'] != true,
        'out' => u['is_pro'] != true && u['free_left'] == 0,
        _ => true,
      };
    }).toList();
    const size = 8;
    return {
      'rows': found.skip((page - 1) * size).take(size).map(_row).toList(),
      'total': found.length,
      'page': page,
      'page_size': size,
    };
  }

  Json _userDetail(Json u) {
    final count = min(u['plans']! as int, 6);
    final joined = DateTime.parse(u['joined_at']! as String);
    return {
      ...u,
      'plan_list': [
        for (var i = 0; i < count; i++)
          {
            'id': 'plan_${u['id']}_$i',
            'title': '7-day plan ${count - i}',
            'created_at': _iso(
              _now.subtract(
                Duration(
                  hours:
                      (_now.difference(joined).inHours * i / max(1, count))
                          .round() +
                      1,
                ),
              ),
            ),
          },
      ],
    };
  }

  Json _grant(Json p) {
    final u = _user(p['id']);
    final amount = (p['amount'] as num? ?? 0).toInt();
    final reason = (p['reason'] as String? ?? '').trim();
    if (amount < 1 || amount > 10 || reason.isEmpty) {
      throw const ApiFailure('invalid', 'Give 1 to 10 plans, with a reason.');
    }
    u['free_left'] = (u['free_left']! as int) + amount;
    (u['grants']! as List).insert(0, {
      'amount': amount,
      'by': _name,
      'at': _iso(DateTime.now().toUtc()),
      'reason': reason,
    });
    _addLog(
      'Users',
      'Gave ${u['email']} $amount free plan${amount == 1 ? '' : 's'}',
    );
    return _userDetail(u);
  }

  Json _deleteUser(Json p) {
    final u = _user(p['id']);
    final email = u['email']! as String;
    if ((p['email_confirm'] as String? ?? '').trim().toLowerCase() != email ||
        (p['reason'] as String? ?? '').trim().isEmpty) {
      throw const ApiFailure('invalid', 'Type the email address and a reason.');
    }
    _users.remove(u);
    for (final l in _log) {
      l['summary'] = (l['summary']! as String).replaceAll(
        email,
        'a deleted account',
      );
    }
    _addLog('Users', 'Deleted the account of a deleted account');
    return {'ok': true};
  }

  // ---------------------------------------------------------- providers

  bool _usable(Json p) =>
      p['key'] != null && (p['test'] as Json?)?['ok'] == true;

  Json _provider(Object? id) => _providers.firstWhere(
    (p) => p['id'] == id,
    orElse: () => throw const ApiFailure('not_found', 'No such provider.'),
  );

  Json _view(Json p) => {
    ...p,
    'is_fallback': p['id'] == _fallback,
    'usable': _usable(p),
  };

  Json _providersState() {
    const spend = {
      'claude': 1.84,
      'gemini': 6.12,
      'openai': 0.0,
      'cloudflare': 0.0,
    };
    final total = spend.values.fold(0.0, (a, b) => a + b);
    final warn = _settings.firstWhere((s) => s['key'] == 'spendWarn')['value'];
    final midnight = DateTime.utc(_now.year, _now.month, _now.day + 1);
    return {
      'providers': _providers.map(_view).toList(),
      'month': {
        'spend': total,
        'warn_at': warn,
        'projected': (total / max(1, _now.day) * 30 * 100).round() / 100,
        'by_provider': [
          for (final e in spend.entries) {'id': e.key, 'spend': e.value},
        ],
      },
      'neurons': {
        'used': 8640,
        'limit': 10000,
        'resets_at': _iso(midnight),
        'state': 'near',
      },
    };
  }

  Json _usage(Json p) {
    final prov = _provider(p['id']);
    final k = switch (p['period']) {
      'd7' => 7,
      'd30' => 30,
      _ => 1,
    };
    final share = prov['is_active'] == true
        ? 1.0
        : (prov['key'] == null ? 0 : 0.08);
    final requests = (_sum(_plans, k) * share).round();
    return {
      'requests': requests,
      'tokens_in': requests * 1240,
      'tokens_out': requests * 3980,
      'failed': (_sum(_failed, k) * share).round(),
      'cost': (requests * 0.6).round() / 100,
    };
  }

  Json _setKey(Json p) {
    final prov = _provider(p['id']);
    final key = (p['key'] as String? ?? '').trim();
    // The server's lower limit (admin-api/actions/providers.ts).
    if (key.length < 16) {
      throw const ApiFailure('invalid', 'That does not look like a whole key.');
    }
    if (key.contains('offline')) {
      throw ApiFailure(
        'provider_unreachable',
        "We couldn't reach ${prov['maker']} to test the key. The old key is still in use.",
      );
    }
    if (key.contains('bad')) {
      throw ApiFailure(
        'provider_rejected',
        '${prov['maker']} did not accept that key. The old key is still in use.',
      );
    }
    prov['key'] = {
      'last4': key.substring(key.length - 4),
      'updated_at': _iso(DateTime.now().toUtc()),
      'updated_by': _name,
    };
    if (p['account_id'] is String) prov['account_id'] = p['account_id'];
    prov['test'] = {
      'ok': true,
      'at': _iso(DateTime.now().toUtc()),
      'ms': 640,
      'error_kind': null,
    };
    _addLog('AI provider', 'Replaced the ${prov['name']} key');
    return _view(prov);
  }

  Json _removeKey(Json p) {
    final prov = _provider(p['id']);
    if (prov['is_active'] == true) {
      throw const ApiFailure(
        'conflict',
        'Switch to another provider before removing this key.',
      );
    }
    prov['key'] = null;
    prov['test'] = null;
    if (_fallback == prov['id']) _fallback = null;
    _addLog('AI provider', 'Removed the ${prov['name']} key');
    return _providersState();
  }

  Json _testProvider(Json p) {
    final prov = _provider(p['id']);
    if (prov['key'] == null) {
      throw const ApiFailure('invalid', 'Save a key first.');
    }
    prov['test'] = {
      'ok': true,
      'at': _iso(DateTime.now().toUtc()),
      'ms': 500 + _rng.nextInt(600),
      'error_kind': null,
    };
    return _view(prov);
  }

  Json _setModel(Json p) {
    final prov = _provider(p['id']);
    final ids = (prov['models']! as List).map((m) => (m as Json)['id']);
    if (!ids.contains(p['model'])) {
      throw const ApiFailure('invalid', 'No such model.');
    }
    final before = prov['model'];
    prov['model'] = p['model'];
    _addLog(
      'AI provider',
      'Changed the ${prov['name']} model',
      before: before,
      after: p['model'],
    );
    return _view(prov);
  }

  Json _setActive(Json p) {
    final prov = _provider(p['id']);
    if (!_usable(prov)) {
      throw const ApiFailure(
        'conflict',
        'This provider needs a key that passes its test first.',
      );
    }
    final before = _providers.firstWhere((x) => x['is_active'] == true);
    for (final x in _providers) {
      x['is_active'] = x['id'] == prov['id'];
    }
    // As the server does: when the fallback is promoted, the provider it
    // replaces becomes the fallback, if it has a key to fall back on.
    if (_fallback == prov['id']) {
      _fallback = before['key'] == null ? null : before['id'] as String?;
    }
    _addLog(
      'AI provider',
      'Switched plan creation from ${before['name']} to ${prov['name']}',
      before: before['id'],
      after: prov['id'],
    );
    return _providersState();
  }

  Json _setFallback(Json p) {
    final id = p['id'] as String?;
    if (id != null) {
      final prov = _provider(id);
      if (prov['is_active'] == true || !_usable(prov)) {
        throw const ApiFailure(
          'conflict',
          'The fallback must be a different provider with a working key.',
        );
      }
    }
    final before = _fallback;
    _fallback = id;
    _addLog('AI provider', 'Changed the fallback', before: before, after: id);
    return _providersState();
  }

  // ----------------------------------------------------------- settings

  // ----------------------------------------------------------- payments

  static const Json _noSecret = {
    'source': null,
    'last4': null,
    'updated_at': null,
    'updated_by': null,
    'test': null,
  };
  Json _secretKey = _noSecret;
  Json _webhookSecret = _noSecret;
  final Map<String, Json> _appKeys = {
    for (final s in ['google', 'apple'])
      s: {'value': null, 'version': 1, 'updated_at': null, 'updated_by': null},
  };

  String get _nowIso => _iso(DateTime.now().toUtc());

  // ------------------------------------------------------------- email

  /// Saved provider details, or null; and which sender Supabase uses.
  Json? _emailSaved;
  bool _emailCustom = false;
  int _emailVersion = 1;

  Json _emailGet() => {
    'setup': 'ok',
    'live': {
      'custom': _emailCustom,
      'host': _emailCustom ? _emailSaved!['host'] : null,
      'port': _emailCustom ? _emailSaved!['port'] : null,
      'user': _emailCustom ? _emailSaved!['user'] : null,
      'sender_email': _emailCustom ? _emailSaved!['sender_email'] : null,
      'sender_name': _emailCustom ? _emailSaved!['sender_name'] : null,
      'hourly_limit': _emailCustom ? _emailSaved!['hourly_limit'] : null,
    },
    'saved': _emailSaved == null
        ? null
        : {..._emailSaved!, 'mode': _emailCustom ? 'custom' : 'builtin'},
    'last_test': null,
    'version': _emailVersion,
  };

  /// A password containing `bad` is refused; a host containing `offline`
  /// cannot be reached.
  Json _emailTest(Json p) {
    final d = p['details'] is Map
        ? (p['details']! as Map).cast<String, Object?>()
        : null;
    final host = '${d?['host'] ?? _emailSaved?['host'] ?? ''}';
    final pass = '${d?['password'] ?? ''}';
    final port = d?['port'] ?? _emailSaved?['port'];
    final kind = port == 25 || port == 587
        ? 'port_blocked'
        : host.contains('offline')
        ? 'connect'
        : pass.contains('bad')
        ? 'auth'
        : 'sent';
    return {
      'ok': kind == 'sent',
      'kind': kind,
      'at': _nowIso,
      'receipt': kind == 'sent' && d != null ? 'demo-receipt' : null,
    };
  }

  Json _emailSave(Json p) {
    if (p['version'] != _emailVersion) {
      throw const ApiFailure('conflict', 'Changed by someone else.');
    }
    if (p['mode'] == 'custom') {
      final d = (p['details']! as Map).cast<String, Object?>();
      _emailSaved = {
        'host': d['host'],
        'port': d['port'],
        'user': d['user'],
        'sender_name': d['sender_name'],
        'sender_email': d['sender_email'],
        'hourly_limit': p['hourly_limit'],
        'password_saved': true,
        'updated_at': _nowIso,
        'updated_by': _name,
      };
      _emailCustom = true;
    } else {
      _emailCustom = false;
    }
    _emailVersion++;
    return _emailGet();
  }

  Json _emailRemove(Json p) {
    if (_emailCustom) {
      throw const ApiFailure(
        'conflict',
        'Switch back to the built-in sender first.',
      );
    }
    _emailSaved = null;
    _emailVersion++;
    return _emailGet();
  }

  Json get _payments => {
    'secret_key': _secretKey,
    'webhook': {
      ..._webhookSecret,
      'url': 'https://example.com/functions/v1/revenuecat-webhook',
      'last_event': _webhookSecret['source'] == null
          ? null
          : {'at': _nowIso, 'type': 'TEST', 'outcome': 'test'},
    },
    'app_keys': _appKeys,
  };

  Json _savedSecret(String secret) => {
    'source': 'console',
    'last4': secret.substring(secret.length - 4),
    'updated_at': _nowIso,
    'updated_by': _name,
    'test': null,
  };

  void _checkRcKey(String key) {
    if (key.contains('offline')) {
      throw const ApiFailure(
        'provider_unreachable',
        "We couldn't reach RevenueCat to check the key. Nothing was saved. "
            'Try again in a minute.',
      );
    }
    if (key.contains('bad')) {
      throw const ApiFailure(
        'provider_rejected',
        'RevenueCat did not accept that key. Nothing was saved.',
      );
    }
  }

  Json _setSecretKey(Json p) {
    final key = (p['key'] as String? ?? '').trim();
    if (!key.startsWith('sk_') || key.length < 15) {
      throw const ApiFailure('invalid', 'That is not a secret key.');
    }
    _checkRcKey(key);
    _addLog('Settings', 'Saved the RevenueCat secret key');
    _secretKey = {
      ..._savedSecret(key),
      'test': {'ok': true, 'at': _nowIso, 'error_kind': null},
    };
    return _payments;
  }

  Json _testSecretKey() {
    if (_secretKey['source'] == null) {
      throw const ApiFailure('conflict', 'No RevenueCat secret key is saved.');
    }
    return _payments;
  }

  Json _removeSecretKey() {
    _secretKey = _noSecret;
    _addLog('Settings', 'Removed the RevenueCat secret key');
    return _payments;
  }

  Json _newWebhookSecret() {
    const secret = 'demo-only-not-a-real-secret-0000000000-demo';
    _webhookSecret = _savedSecret(secret);
    _addLog('Settings', 'Created the RevenueCat webhook secret');
    return {'header': 'Bearer $secret', 'last4': 'demo'};
  }

  Json _setAppKey(Json p) {
    final store = p['store'] as String? ?? '';
    final old = _appKeys[store];
    if (old == null) throw const ApiFailure('invalid', 'Unknown store.');
    if (old['version'] != p['version']) {
      throw const ApiFailure('conflict', 'Someone else changed this key.');
    }
    final key = (p['key'] as String? ?? '').trim();
    _checkRcKey(key);
    _appKeys[store] = {
      'value': key.isEmpty ? null : key,
      'version': (old['version']! as int) + 1,
      'updated_at': _nowIso,
      'updated_by': _name,
    };
    _addLog('Settings', 'Changed a RevenueCat app key');
    return _payments;
  }

  List<Json> _saveSettings(Json p) {
    final changes = [
      for (final c in (p['changes'] as List? ?? const []))
        (c as Map).cast<String, Object?>(),
    ];
    final conflicts = <Json>[];
    for (final c in changes) {
      final s = _settings.firstWhere(
        (s) => s['key'] == c['key'],
        orElse: () => throw const ApiFailure('invalid', 'Unknown setting.'),
      );
      if (s['editable'] == false) {
        throw const ApiFailure('invalid', 'That setting cannot be changed.');
      }
      if (s['version'] != c['version']) {
        conflicts.add({
          'key': s['key'],
          'theirs': s['value'],
          'theirs_by': s['updated_by'] ?? 'Another admin',
          'version': s['version'],
        });
      }
    }
    if (conflicts.isNotEmpty) {
      throw ApiFailure('conflict', 'Someone else changed a setting.', {
        'conflicts': conflicts,
      });
    }
    for (final c in changes) {
      final s = _settings.firstWhere((s) => s['key'] == c['key']);
      final before = s['value'];
      s
        ..['value'] = c['value']
        ..['version'] = (s['version']! as int) + 1
        ..['updated_by'] = _name
        ..['updated_at'] = _iso(DateTime.now().toUtc());
      _addLog(
        'Settings',
        'Changed "${s['key']}"',
        before: before,
        after: c['value'],
      );
    }
    return _settings;
  }

  // ------------------------------------------------------------- admins

  List<Json> _adminRows() => [
    for (final a in _admins) {...a, 'is_me': a['email'] == _email},
  ];

  Json _adminById(Object? id) => _admins.firstWhere(
    (a) => a['user_id'] == id,
    orElse: () => throw const ApiFailure('not_found', 'No such admin.'),
  );

  List<Json> _invite(Json p) {
    final email = (p['email'] as String? ?? '').trim().toLowerCase();
    final role = p['role'] == 'admin' ? 'admin' : 'viewer';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      throw const ApiFailure('invalid', 'Enter a full email address.');
    }
    if (_admins.any((a) => a['email'] == email)) {
      throw const ApiFailure('conflict', 'That person is already an admin.', {
        'reason': 'admin',
      });
    }
    if (_users.any((u) => u['email'] == email)) {
      throw const ApiFailure(
        'conflict',
        'That address already has a VitalTable app account. Use a different address for the console.',
        {'reason': 'app_account'},
      );
    }
    _admins.add(
      _admin(
        '',
        email,
        role,
        status: 'invited',
        twoStep: 'none',
        invitedHours: 0,
      ),
    );
    _addLog(
      'Admins',
      'Invited $email as ${role == 'admin' ? 'an Admin' : 'a Viewer'}',
    );
    return _adminRows();
  }

  Json _resend(Json p) {
    final a = _adminById(p['user_id']);
    a['status'] = 'invited';
    a['invited_at'] = _iso(DateTime.now().toUtc());
    _addLog('Admins', 'Sent a new invite to ${a['email']}');
    return {'ok': true};
  }

  List<Json> _setRole(Json p) {
    final a = _adminById(p['user_id']);
    if (a['role'] == 'owner' || p['role'] == 'owner') {
      throw const ApiFailure('invalid', 'Use transfer ownership for that.');
    }
    final before = a['role'];
    a['role'] = p['role'] == 'admin' ? 'admin' : 'viewer';
    _addLog(
      'Admins',
      'Changed the role of ${a['email']}',
      before: before,
      after: a['role'],
    );
    return _adminRows();
  }

  List<Json> _removeAdmin(Json p) {
    final a = _adminById(p['user_id']);
    if (a['role'] == 'owner') {
      throw const ApiFailure('forbidden', "The owner can't be removed.");
    }
    _admins.remove(a);
    _addLog('Admins', 'Removed ${a['email']}');
    return _adminRows();
  }

  List<Json> _resetTwoStep(Json p) {
    final a = _adminById(p['user_id']);
    if (a['role'] == 'owner') {
      throw const ApiFailure('forbidden', "Nobody can reset the owner's.");
    }
    a['two_step'] = 'pending';
    _addLog('Admins', 'Reset two-step sign-in for ${a['email']}');
    return _adminRows();
  }

  List<Json> _transfer(Json p) {
    final a = _adminById(p['user_id']);
    if ((p['email_confirm'] as String? ?? '').trim().toLowerCase() !=
            a['email'] ||
        a['status'] != 'active') {
      throw const ApiFailure('invalid', "Type the new owner's email address.");
    }
    for (final x in _admins) {
      if (x['role'] == 'owner') x['role'] = 'admin';
    }
    a['role'] = 'owner';
    _addLog('Admins', 'Transferred ownership to ${a['email']}');
    return _adminRows();
  }

  // ----------------------------------------------------------- activity

  List<Json> _filterLog(Json p) {
    final q = (p['q'] as String? ?? '').trim().toLowerCase();
    final area = p['area'] as String?;
    final who = p['who'] as String?;
    final days = (p['days'] as num?)?.toInt();
    final since = days == null ? null : _now.subtract(Duration(days: days));
    return _log.where((l) {
      if (area != null && area != 'all' && l['area'] != area) return false;
      if (who != null && who != 'all' && l['who'] != who) return false;
      if (since != null && DateTime.parse(l['at']! as String).isBefore(since)) {
        return false;
      }
      if (q.isNotEmpty &&
          !'${l['summary']} ${l['who']}'.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();
  }

  Json _activity(Json p) {
    final rows = _filterLog(p);
    final page = max(1, (p['page'] as num? ?? 1).toInt());
    const size = 20;
    return {
      'rows': rows.skip((page - 1) * size).take(size).toList(),
      'total': rows.length,
      'page': page,
      'page_size': size,
    };
  }

  String _csv(List<Json> rows) {
    String cell(Object? v) {
      var s = v?.toString() ?? '';
      if (RegExp(r'^[=+\-@]').hasMatch(s)) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    }

    return [
      'When,Who,Area,What,Before,After',
      for (final l in rows)
        [
          l['at'],
          l['who'],
          l['area'],
          l['summary'],
          l['before'],
          l['after'],
        ].map(cell).join(','),
    ].join('\r\n');
  }
}
