import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/fake/fake_auth_gateway.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/session.dart' as s;
import 'package:vt_admin/data/supabase.dart';

/// The contract's action table, written out again here on purpose: if the
/// fake drifts from the plan, this list is what catches it.
const _contractActions = [
  'me.get',
  'me.update',
  'me.recovery.use',
  'me.recovery.regenerate',
  'me.setup.complete',
  'me.leave',
  'overview.get',
  'analytics.get',
  'health.get',
  'users.list',
  'users.get',
  'users.grant',
  'users.delete',
  'providers.get',
  'providers.usage',
  'providers.setKey',
  'providers.removeKey',
  'providers.test',
  'providers.setModel',
  'providers.setActive',
  'providers.setFallback',
  'payments.get',
  'payments.setSecretKey',
  'payments.testSecretKey',
  'payments.removeSecretKey',
  'payments.newWebhookSecret',
  'payments.setAppKey',
  'settings.get',
  'settings.save',
  'email.get',
  'email.test',
  'email.save',
  'email.removeSaved',
  'admins.list',
  'admins.invite',
  'admins.resend',
  'admins.setRole',
  'admins.remove',
  'admins.resetTwoStep',
  'admins.transfer',
  'activity.list',
  'activity.export',
];

FakeAdminApi _apiFor(String email, {bool aal2 = true}) {
  final auth = FakeAuthGateway(signedIn: true, email: email, aal2: aal2);
  return FakeAdminApi(DemoBackend(auth).handlers);
}

void main() {
  test('the fake has a handler for every contract action and no others', () {
    expect(adminActionRoles.keys.toSet(), _contractActions.toSet());
    final api = _apiFor('maya@example.com');
    expect(api.handlers.keys.toSet(), _contractActions.toSet());
  });

  group('every action answers in the contract shape (Owner)', () {
    late FakeAdminApi api;
    setUp(() => api = _apiFor('maya@example.com'));

    Future<Json> obj(String action, [Json p = const {}]) =>
        api.call<Json>(action, p);
    Future<List<Object?>> list(String action, [Json p = const {}]) =>
        api.call<List<Object?>>(action, p);

    test('me.*', () async {
      final me = Me.fromJson(await obj('me.get'));
      expect(me.email, 'maya@example.com');
      expect(me.role, AdminRole.owner);
      expect(me.isActive, isTrue);
      expect(me.twoStepOn, isTrue);
      expect(me.recoveryLeft, inInclusiveRange(0, 10));

      final renamed = Me.fromJson(await obj('me.update', {'name': 'Maya L'}));
      expect(renamed.name, 'Maya L');

      expect(codesOf(await obj('me.recovery.regenerate')), hasLength(10));
      expect(codesOf(await obj('me.setup.complete')), isEmpty);
      expect(Me.fromJson(await obj('me.get')).recoveryLeft, 10);
    });

    test('me.recovery.use and me.leave', () async {
      final admin = _apiFor('dana.okafor@example.com', aal2: false);
      expect(await admin.call<Json>('me.recovery.use', {'code': 'k7mp-29xd'}), {
        'ok': true,
      });
      final leaver = _apiFor('dana.okafor@example.com');
      expect(await leaver.call<Json>('me.leave'), {'ok': true});
    });

    test('overview.get', () async {
      for (final days in [7, 30, 90]) {
        final o = Overview.fromJson(await obj('overview.get', {'days': days}));
        expect(o.signups, hasLength(days));
        expect(o.plans, hasLength(days));
        expect(o.signups.first.day, matches(r'^\d{4}-\d{2}-\d{2}$'));
        expect(['ok', 'covered', 'down'], contains(o.status.state));
        expect(o.status.headline, isNotEmpty);
        expect(o.status.active.modelLabel, isNotEmpty);
        expect(o.cells.signups, greaterThan(0));
        expect(o.cells.pro, isNotNull);
        expect(o.latest, hasLength(5));
        expect(o.attention, isNotEmpty);
        for (final a in o.attention) {
          expect(['warn', 'bad', 'info'], contains(a.tone));
          expect(['provider', 'settings', 'admins', 'health'], contains(a.go));
        }
      }
    });

    test('analytics.get', () async {
      final a = Analytics.fromJson(await obj('analytics.get', {'days': 30}));
      expect(a.signups, hasLength(30));
      expect(a.failRate, hasLength(30));
      expect(a.funnel.signedUp, greaterThan(a.funnel.firstPlan));
      expect(a.funnel.subscribed, isNotNull);
      expect(a.diets, isNotEmpty);
      expect(a.goals, isNotEmpty);
      expect(a.households, isNotEmpty);
    });

    test('health.get', () async {
      final h = Health.fromJson(await obj('health.get'));
      expect(h.services, isNotEmpty);
      expect(h.failures, isNotEmpty);
      expect(
        h.failures.any(
          (f) => f.userGone && f.userId == null && f.email == null,
        ),
        isTrue,
      );
      expect(h.failures.first.email, endsWith('@example.com'));
      expect(h.failures.every((f) => f.tries >= 1), isTrue);
      expect(h.reasons.fold<int>(0, (n, r) => n + r.count), h.failures.length);
      final slow = Health.fromJson(await obj('health.get', {'reason': 'slow'}));
      expect(slow.failures.every((f) => f.reasonKind == 'slow'), isTrue);
    });

    test('users.*', () async {
      final page = Page.fromJson(
        await obj('users.list', {'filter': 'all', 'page': 1}),
        UserRow.fromJson,
      );
      expect(page.pageSize, 8);
      expect(page.rows, hasLength(8));
      expect(page.total, greaterThan(8));
      expect(page.rows.first.email, endsWith('@example.com'));
      expect(page.rows.first.joinedAt, isNotNull);

      final pro = Page.fromJson(
        await obj('users.list', {'filter': 'pro', 'page': 1}),
        UserRow.fromJson,
      );
      expect(pro.rows.every((u) => u.isPro == true), isTrue);

      final id = page.rows[1].id;
      final detail = UserDetail.fromJson(await obj('users.get', {'id': id}));
      expect(detail.id, id);
      expect(['apple', 'email'], contains(detail.signsInWith));
      expect(detail.startFree, 3);
      expect(detail.grants, isNotEmpty);
      expect(detail.planList, isNotEmpty);

      final granted = UserDetail.fromJson(
        await obj('users.grant', {'id': id, 'amount': 2, 'reason': 'Test'}),
      );
      expect(granted.freeLeft, detail.freeLeft + 2);
      expect(granted.grants.first.amount, 2);

      expect(
        await obj('users.delete', {
          'id': id,
          'email_confirm': detail.email,
          'reason': 'Asked by the person',
        }),
        {'ok': true},
      );
      await expectLater(
        obj('users.get', {'id': id}),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'not_found')),
      );
    });

    test('providers.*', () async {
      final state = ProvidersState.fromJson(await obj('providers.get'));
      expect(state.providers.map((p) => p.id), [
        'claude',
        'gemini',
        'openai',
        'cloudflare',
      ]);
      expect(state.providers.where((p) => p.isActive), hasLength(1));
      expect(state.providers.where((p) => p.isFallback), hasLength(1));
      expect(state.neurons.limit, 10000);
      expect(['normal', 'near', 'over'], contains(state.neurons.state));
      expect(state.month.byProvider.keys, hasLength(4));
      final gemini = state.providers[1];
      expect(gemini.key!.last4, hasLength(4));
      expect(gemini.test!.ok, isTrue);
      expect(gemini.usable, isTrue);
      expect(gemini.models, isNotEmpty);
      expect(state.providers[2].key, isNull);

      for (final period in ['today', 'd7', 'd30']) {
        final u = Usage.fromJson(
          await obj('providers.usage', {'id': 'gemini', 'period': period}),
        );
        expect(u.requests, greaterThan(0));
      }

      final key = 'sk-${'x' * 30}9z8y';
      final saved = AiProvider.fromJson(
        await obj('providers.setKey', {'id': 'openai', 'key': key}),
      );
      expect(saved.key!.last4, '9z8y');
      expect(saved.usable, isTrue);

      AiProvider.fromJson(await obj('providers.test', {'id': 'openai'}));
      final model = saved.models.first.id;
      expect(
        AiProvider.fromJson(
          await obj('providers.setModel', {'id': 'openai', 'model': model}),
        ).model,
        model,
      );
      var next = ProvidersState.fromJson(
        await obj('providers.setFallback', {'id': 'openai'}),
      );
      expect(next.providers[2].isFallback, isTrue);
      next = ProvidersState.fromJson(
        await obj('providers.setActive', {'id': 'claude'}),
      );
      expect(next.providers[0].isActive, isTrue);
      next = ProvidersState.fromJson(
        await obj('providers.removeKey', {'id': 'openai'}),
      );
      expect(next.providers[2].key, isNull);
      expect(next.providers.any((p) => p.isFallback), isFalse);
    });

    test('providers: failures the pages must handle', () async {
      Matcher fails(String code) =>
          throwsA(isA<ApiFailure>().having((e) => e.code, 'code', code));
      await expectLater(
        obj('providers.setKey', {'id': 'openai', 'key': 'bad-${'x' * 30}'}),
        fails('provider_rejected'),
      );
      await expectLater(
        obj('providers.setKey', {'id': 'openai', 'key': 'offline-${'x' * 30}'}),
        fails('provider_unreachable'),
      );
      await expectLater(
        obj('providers.removeKey', {'id': 'gemini'}),
        fails('conflict'),
      );
      await expectLater(
        obj('providers.setActive', {'id': 'openai'}),
        fails('conflict'),
      );
    });

    test('settings.*', () async {
      final settings = listOf(await list('settings.get'), Setting.fromJson);
      expect(settings.map((s) => s.key), [
        'freePlans',
        'shareProOnly',
        'termsUrl',
        'privacyUrl',
        'supportEmail',
        'timeout',
        'attempts',
        'dailyCap',
        'dailyCapMsg',
        'spendWarn',
        'maint',
        'maintMsg',
        'minVersion',
        'updateMsg',
        'annOn',
        'annMsg',
        'rcEntitlement',
        'rcPackage',
        'latestVersion',
      ]);
      final timeout = settings.firstWhere((s) => s.key == 'timeout');
      expect(timeout.value, 60);
      expect(timeout.updatedBy, isNotNull);
      expect(timeout.editable, isTrue);
      expect(settings.last.editable, isFalse);

      final saved = listOf(
        await list('settings.save', {
          'changes': [
            {'key': 'timeout', 'value': 90, 'version': timeout.version},
          ],
        }),
        Setting.fromJson,
      );
      final after = saved.firstWhere((s) => s.key == 'timeout');
      expect(after.value, 90);
      expect(after.version, timeout.version + 1);

      // The same stale version again: a conflict, and nothing is written.
      try {
        await list('settings.save', {
          'changes': [
            {'key': 'timeout', 'value': 45, 'version': timeout.version},
          ],
        });
        fail('expected a conflict');
      } on ApiFailure catch (e) {
        expect(e.code, 'conflict');
        final c = SettingConflict.of(e).single;
        expect(c.key, 'timeout');
        expect(c.theirs, 90);
        expect(c.theirsBy, isNotEmpty);
        expect(c.version, timeout.version + 1);
      }
      final now = listOf(await list('settings.get'), Setting.fromJson);
      expect(now.firstWhere((s) => s.key == 'timeout').value, 90);
    });

    test('admins.*', () async {
      var rows = listOf(await list('admins.list'), AdminRow.fromJson);
      expect(rows.where((a) => a.role == AdminRole.owner), hasLength(1));
      expect(rows.where((a) => a.isMe).single.email, 'maya@example.com');
      expect(rows.map((a) => a.status).toSet(), {
        'active',
        'invited',
        'expired',
      });
      expect(rows.map((a) => a.twoStep).toSet(), {'on', 'pending', 'none'});

      rows = listOf(
        await list('admins.invite', {
          'email': 'kit.new@example.com',
          'role': 'viewer',
        }),
        AdminRow.fromJson,
      );
      final invited = rows.firstWhere((a) => a.email == 'kit.new@example.com');
      expect(invited.status, 'invited');
      expect(await obj('admins.resend', {'user_id': invited.userId}), {
        'ok': true,
      });

      final dana = rows.firstWhere((a) => a.email.startsWith('dana.'));
      rows = listOf(
        await list('admins.setRole', {
          'user_id': dana.userId,
          'role': 'viewer',
        }),
        AdminRow.fromJson,
      );
      expect(
        rows.firstWhere((a) => a.userId == dana.userId).role,
        AdminRole.viewer,
      );
      rows = listOf(
        await list('admins.resetTwoStep', {'user_id': dana.userId}),
        AdminRow.fromJson,
      );
      expect(
        rows.firstWhere((a) => a.userId == dana.userId).twoStep,
        'pending',
      );
      rows = listOf(
        await list('admins.remove', {'user_id': invited.userId}),
        AdminRow.fromJson,
      );
      expect(rows.any((a) => a.userId == invited.userId), isFalse);
      rows = listOf(
        await list('admins.transfer', {
          'user_id': dana.userId,
          'email_confirm': dana.email,
        }),
        AdminRow.fromJson,
      );
      expect(
        rows.where((a) => a.role == AdminRole.owner).single.email,
        dana.email,
      );
    });

    test('admins.invite refuses an admin and an app account', () async {
      for (final email in [
        'dana.okafor@example.com',
        'amelia.hart@example.com',
      ]) {
        await expectLater(
          list('admins.invite', {'email': email, 'role': 'viewer'}),
          throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'conflict')),
        );
      }
    });

    test('activity.*', () async {
      final page = Page.fromJson(
        await obj('activity.list', {'page': 1}),
        LogRow.fromJson,
      );
      expect(page.pageSize, 20);
      expect(page.rows, hasLength(20));
      expect(page.total, greaterThan(20));
      expect(page.rows.first.at, isNotNull);
      expect([
        'Settings',
        'AI provider',
        'Users',
        'Admins',
      ], contains(page.rows.first.area));
      final settings = Page.fromJson(
        await obj('activity.list', {'area': 'Settings', 'days': 7, 'page': 1}),
        LogRow.fromJson,
      );
      expect(settings.rows.every((r) => r.area == 'Settings'), isTrue);
      expect(settings.rows.any((r) => r.before != null), isTrue);

      final csv = (await obj('activity.export'))['csv']! as String;
      expect(csv.split('\r\n').first, 'When,Who,Area,What,Before,After');
      expect(csv.split('\r\n'), hasLength(page.total + 1));
    });
  });

  group('the fake enforces the gate', () {
    test('before two-step only the three early actions answer', () async {
      final api = _apiFor('maya@example.com', aal2: false);
      for (final action in _contractActions) {
        final early = adminActionRoles[action] == 'P';
        if (early) continue;
        await expectLater(
          api.call<Object?>(action),
          throwsA(
            isA<ApiFailure>().having((e) => e.code, 'code', 'mfa_required'),
          ),
          reason: action,
        );
      }
      expect(Me.fromJson(await api.call<Json>('me.get')).role, AdminRole.owner);
    });

    test('a Viewer is refused every write', () async {
      final api = _apiFor('priya.nair@example.com');
      for (final entry in adminActionRoles.entries) {
        if (entry.value != 'W' && entry.value != 'O') continue;
        await expectLater(
          api.call<Object?>(entry.key),
          throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'forbidden')),
          reason: entry.key,
        );
      }
    });

    test('an Admin is refused owner-only actions', () async {
      final api = _apiFor('dana.okafor@example.com');
      for (final entry in adminActionRoles.entries) {
        if (entry.value != 'O') continue;
        await expectLater(
          api.call<Object?>(entry.key),
          throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'forbidden')),
          reason: entry.key,
        );
      }
    });

    test('an app account is not an admin', () async {
      final api = _apiFor('jo.bennett@example.com');
      await expectLater(
        api.call<Json>('me.get'),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'not_admin')),
      );
    });

    test('a used recovery code is refused', () async {
      final api = _apiFor('maya@example.com', aal2: false);
      await expectLater(
        api.call<Json>('me.recovery.use', {'code': 'used-0000'}),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'invalid')),
      );
    });
  });

  group('FakeAdminApi', () {
    test('records calls and fails for an action with no handler', () async {
      final api = FakeAdminApi({
        'me.get': (p) => {'email': 'a@example.com'},
      });
      await api.call<Json>('me.get');
      expect(api.calls.single.action, 'me.get');
      expect(api.count('me.get'), 1);
      await expectLater(
        api.call<Json>('users.list'),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'server')),
      );
    });

    test('passes a handler failure through', () async {
      final api = FakeAdminApi({
        'me.get': (p) => throw const ApiFailure('forbidden', 'No.'),
      });
      await expectLater(
        api.call<Json>('me.get'),
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'forbidden')),
      );
    });
  });

  group('models', () {
    test('ApiFailure reads the error body', () {
      final f = ApiFailure.fromJson({
        'code': 'conflict',
        'message': 'Changed.',
        'details': {'conflicts': <Object?>[]},
      });
      expect(f.code, 'conflict');
      expect(f.message, 'Changed.');
      expect(f.details, isNotNull);
      expect(const ApiFailure.offline().isOffline, isTrue);
    });

    test('unavailable Pro figures decode as null', () {
      final row = UserRow.fromJson({
        'id': 'u',
        'email': 'a@example.com',
        'is_pro': null,
        'free_left': 1,
        'plans': 0,
      });
      expect(row.isPro, isNull);
      expect(Funnel.fromJson({'signed_up': 3}).subscribed, isNull);
      expect(
        OverviewCells.fromJson({
          'signups': {'value': 1, 'prev': 0},
          'pro': null,
        }).pro,
        isNull,
      );
    });

    test('Me knows what its role may do', () {
      Me me(String role) => Me.fromJson({'role': role, 'status': 'active'});
      expect(me('owner').canWrite && me('owner').isOwner, isTrue);
      expect(me('admin').canWrite, isTrue);
      expect(me('admin').isOwner, isFalse);
      expect(me('viewer').canWrite, isFalse);
    });
  });

  group('email links', () {
    test('a reset link carries a session', () {
      final r = readAuthLink(
        Uri.parse(
          'https://admin.example.com/set-password#access_token=a&refresh_token=b&expires_in=3600&token_type=bearer&type=recovery',
        ),
      );
      expect(r.kind, s.LinkKind.recovery);
      expect(r.hasSession, isTrue);
    });

    test('an invite link carries a session', () {
      final r = readAuthLink(
        Uri.parse(
          'https://admin.example.com/welcome#access_token=a&refresh_token=b&type=invite',
        ),
      );
      expect(r.kind, s.LinkKind.invite);
    });

    test('an old link is expired, with no session', () {
      for (final url in [
        'https://admin.example.com/set-password#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid',
        'https://admin.example.com/welcome?error=access_denied&error_code=otp_expired',
      ]) {
        final r = readAuthLink(Uri.parse(url));
        expect(r.kind, s.LinkKind.expired, reason: url);
        expect(r.hasSession, isFalse);
      }
    });

    test('an ordinary visit is neither', () {
      final r = readAuthLink(Uri.parse('https://admin.example.com/users'));
      expect(r.kind, s.LinkKind.none);
      expect(r.hasSession, isFalse);
    });
  });

  test('Supabase Auth errors map to the console kinds', () {
    s.AuthFailureKind kind(
      String? code, {
      String? status,
      String message = '',
    }) => SupabaseAuthGateway.kindFor(
      AuthException(message, statusCode: status, code: code),
    );
    expect(kind('invalid_credentials'), s.AuthFailureKind.wrongDetails);
    expect(kind('over_request_rate_limit'), s.AuthFailureKind.rateLimited);
    expect(kind(null, status: '429'), s.AuthFailureKind.rateLimited);
    expect(kind('mfa_verification_failed'), s.AuthFailureKind.wrongCode);
    expect(kind('mfa_challenge_expired'), s.AuthFailureKind.wrongCode);
    expect(kind('weak_password'), s.AuthFailureKind.weakPassword);
    expect(kind('same_password'), s.AuthFailureKind.samePassword);
    expect(kind('session_not_found'), s.AuthFailureKind.sessionGone);
    expect(
      kind(null, message: 'Invalid login credentials'),
      s.AuthFailureKind.wrongDetails,
    );
    expect(kind('something_new'), s.AuthFailureKind.other);
    expect(
      SupabaseAuthGateway.kindFor(AuthRetryableFetchException()),
      s.AuthFailureKind.offline,
    );
  });
}
