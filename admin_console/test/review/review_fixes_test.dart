import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/data/session.dart';
import 'package:vt_admin/features/auth/sign_in_screen.dart';

import '../helpers/pump.dart';

Future<void> _openDialog(
  WidgetTester tester,
  Future<String?> Function(AcDialogHandle) onOk, {
  VoidCallback? onReload,
  void Function(String?)? onClosed,
}) async {
  await pumpAc(
    tester,
    Builder(
      builder: (context) => AcButton(
        label: 'Open',
        onPressed: () async {
          final result = await showAcDialog<String>(
            context,
            title: 'Delete this account for good?',
            okLabel: 'Delete account',
            failureMessage: "We couldn't delete the account.",
            onReload: onReload,
            builder: (context, dialog) => const Text('Body'),
            onOk: onOk,
          );
          onClosed?.call(result);
        },
      ),
    ),
  );
  await tap(tester, button('Open'));
}

void main() {
  group('a failed write in a dialog', () {
    testWidgets("code server: the server's message, not a guess", (
      tester,
    ) async {
      await _openDialog(
        tester,
        (d) async => throw const ApiFailure(
          'server',
          'The login was removed, but the activity log could not be updated.',
        ),
      );
      await tap(tester, button('Delete account'));
      expect(
        find.text(
          'The login was removed, but the activity log could not be updated.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing was changed'), findsNothing);
      expect(find.textContaining('Check your connection'), findsNothing);
    });

    testWidgets('partly done: reload is offered, not a blind retry', (
      tester,
    ) async {
      var attempts = 0;
      var reloads = 0;
      String? result = 'unset';
      await _openDialog(
        tester,
        (d) async {
          attempts++;
          throw const ApiFailure(
            'server',
            "The account's login was deleted, but some of its data is left.",
            {'partial': true},
          );
        },
        onReload: () => reloads++,
        onClosed: (r) => result = r,
      );
      await tap(tester, button('Delete account'));
      expect(
        find.text(
          "The account's login was deleted, but some of its data is left.",
        ),
        findsOneWidget,
      );
      expect(button('Try again'), findsNothing);
      expect(button('Delete account'), findsNothing);
      await tap(tester, button('Reload'));
      expect(find.text('Delete this account for good?'), findsNothing);
      expect((attempts, reloads, result), (1, 1, null));
    });

    testWidgets('timed out: says the outcome is unknown and offers reload', (
      tester,
    ) async {
      var reloads = 0;
      await _openDialog(
        tester,
        (d) async => throw const ApiFailure.timeout(),
        onReload: () => reloads++,
      );
      await tap(tester, button('Delete account'));
      expect(
        find.textContaining("can't tell whether it went through"),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing was changed'), findsNothing);
      expect(button('Try again'), findsNothing);
      await tap(tester, button('Reload'));
      expect(reloads, 1);
    });

    testWidgets('unreachable part-way: no claim that nothing was changed', (
      tester,
    ) async {
      await _openDialog(tester, (d) async => throw const ApiFailure.offline());
      await tap(tester, button('Delete account'));
      expect(find.textContaining('Nothing was changed'), findsNothing);
      expect(find.textContaining("We couldn't delete the account."), findsOne);
      // With nothing to reload, the dialog can only be closed.
      expect(button('Try again'), findsNothing);
      await tap(tester, button('Close'));
      expect(find.text('Delete this account for good?'), findsNothing);
    });

    testWidgets('never sent: nothing was changed, and Try again', (
      tester,
    ) async {
      var attempts = 0;
      String? result;
      await _openDialog(tester, (d) async {
        if (++attempts == 1) throw const ApiFailure.notSent();
        return 'done';
      }, onClosed: (r) => result = r);
      await tap(tester, button('Delete account'));
      expect(
        find.text(
          "We couldn't delete the account. Nothing was changed. You're "
          'offline. Reconnect and try again.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Try again'));
      expect(result, 'done');
    });
  });

  group('the server ends a sign-in that is more than 12 hours old', () {
    testWidgets('one refused request signs out, says why, and the page is '
        'remembered: no loop', (tester) async {
      var refuse = false;
      final auth = signedInAs('maya@example.com');
      final backend = DemoBackend(auth).handlers;
      final c = await pumpConsole(
        tester,
        auth: auth,
        handlers: {
          for (final action in ['users.list', 'overview.get', 'admins.list'])
            action: (p) {
              if (refuse) {
                throw const ApiFailure('unauthenticated', 'Sign in again.');
              }
              return backend[action]!(p);
            },
        },
      );
      refuse = true;
      c.router.go('/users');
      await settle(tester);

      expect(c.auth.signedIn, isFalse);
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.sessionEnded]!),
        findsOneWidget,
      );
      // It asked once, not over and over.
      expect(c.api.count('users.list'), 1);

      refuse = false;
      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'four unrelated words here');
      await tap(tester, button('Sign in'));
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/users');
    });

    test('recheck with no cause still only re-reads the session', () async {
      final auth = signedInAs('maya@example.com');
      final session = SessionController(
        auth,
        FakeAdminApi(DemoBackend(auth).handlers),
      );
      await session.recheck();
      expect(auth.signedIn, isTrue);
      await session.recheck(const ApiFailure('mfa_required', ''));
      expect(auth.signedIn, isTrue);
      session.dispose();
    });
  });

  group('unsaved changes and the browser Back button', () {
    Future<Console> onSettings(WidgetTester tester) async {
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      c.router.go('/settings');
      await settle(tester);
      return c;
    }

    testWidgets('Back asks first, and staying keeps the page and its address', (
      tester,
    ) async {
      final asked = <LeaveReason>[];
      final c = await onSettings(tester);
      var allow = false;
      c.container
          .read(leaveGuardProvider.notifier)
          .state = (context, reason) async {
        asked.add(reason);
        return allow;
      };

      // What the browser reports when Back is pressed.
      await c.router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse('/overview')),
      );
      await settle(tester);
      expect(asked, [LeaveReason.navigate]);
      expect(c.path, '/settings');
      expect(find.text('App settings'), findsWidgets);

      allow = true;
      await c.router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse('/overview')),
      );
      await settle(tester);
      expect(c.path, '/overview');
    });

    testWidgets('a navigation click asks once, not twice', (tester) async {
      final asked = <LeaveReason>[];
      final c = await onSettings(tester);
      c.container
          .read(leaveGuardProvider.notifier)
          .state = (context, reason) async {
        asked.add(reason);
        return true;
      };
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.label == 'Users',
        ),
      );
      await settle(tester);
      expect(c.path, '/users');
      expect(asked, [LeaveReason.navigate]);
    });

    testWidgets('signing out asks once, as a sign-out', (tester) async {
      final asked = <LeaveReason>[];
      final c = await onSettings(tester);
      c.container
          .read(leaveGuardProvider.notifier)
          .state = (context, reason) async {
        asked.add(reason);
        return true;
      };
      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      expect(c.path, '/sign-in');
      expect(asked, [LeaveReason.signOut]);
    });
  });

  test('the demo backend answers me.get with the new role after ownership '
      'is transferred', () async {
    final auth = signedInAs('maya@example.com');
    final api = FakeAdminApi(DemoBackend(auth).handlers);
    final rows = listOf(
      await api.call<List<Object?>>('admins.list'),
      AdminRow.fromJson,
    );
    final dana = rows.firstWhere((a) => a.email.startsWith('dana.'));
    await api.call<List<Object?>>('admins.transfer', {
      'user_id': dana.userId,
      'email_confirm': dana.email,
    });
    expect(Me.fromJson(await api.call<Json>('me.get')).role, AdminRole.admin);
    // And the old owner can no longer do owner-only things.
    await expectLater(
      api.call<Object?>('admins.invite', {
        'email': 'kit.new@example.com',
        'role': 'viewer',
      }),
      throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'forbidden')),
    );
  });

  test('no font family outside the bundled design system', () {
    final offenders = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (RegExp(r'fontFamily(Fallback)?\s*:').hasMatch(line) ||
            line.contains('GoogleFonts') ||
            RegExp(
              r"'(monospace|serif|sans-serif|Roboto|Courier)'",
            ).hasMatch(line)) {
          offenders.add('${file.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Use VtText styles. A family the bundle lacks makes Flutter fetch '
          'fonts from Google, which the content security policy blocks.',
    );
  });

  group('host configuration (web/vercel.json)', () {
    late Map<String, Object?> config;
    setUpAll(() {
      config =
          jsonDecode(File('web/vercel.json').readAsStringSync())
              as Map<String, Object?>;
    });

    test('pages are rewritten to index.html, real files are not', () {
      final rewrites = (config['rewrites']! as List).cast<Map>();
      expect(rewrites, hasLength(1));
      expect(rewrites.single['destination'], '/index.html');
      final source = RegExp('^${rewrites.single['source']}\$');
      for (final page in [
        '/',
        '/overview',
        '/users/7c2e0a41-1111-2222-3333-444455556666',
        '/set-password',
        '/forgot/sent',
      ]) {
        expect(source.hasMatch(page), isTrue, reason: page);
      }
      for (final file in [
        '/main.dart.js',
        '/flutter_bootstrap.js',
        '/canvaskit/canvaskit.wasm',
        '/assets/fonts/MaterialIcons-Regular.otf',
        '/assets/AssetManifest.bin.json',
        '/favicon.png',
        '/robots.txt',
        '/missing-file.map',
      ]) {
        expect(source.hasMatch(file), isFalse, reason: file);
      }
    });

    test('security headers on everything', () {
      final headers = (config['headers']! as List).cast<Map>();
      final all = {
        for (final h
            in (headers.firstWhere((h) => h['source'] == '/(.*)')['headers']
                    as List)
                .cast<Map>())
          h['key'] as String: h['value'] as String,
      };
      expect(all['X-Frame-Options'], 'DENY');
      expect(
        all['Content-Security-Policy'],
        contains("frame-ancestors 'none'"),
      );
      expect(all['X-Content-Type-Options'], 'nosniff');
      expect(all['Referrer-Policy'], 'no-referrer');
      expect(all['X-Robots-Tag'], contains('noindex'));
      expect(all['Strict-Transport-Security'], contains('max-age='));
    });

    test('the page and the app code are never served stale', () {
      final headers = (config['headers']! as List).cast<Map>();
      String? cacheFor(String path) {
        String? value;
        for (final h in headers) {
          if (!RegExp('^${h['source']}\$').hasMatch(path)) continue;
          for (final kv in (h['headers'] as List).cast<Map>()) {
            if (kv['key'] == 'Cache-Control') value = kv['value'] as String;
          }
        }
        return value;
      }

      for (final path in ['/', '/index.html', '/users', '/overview']) {
        expect(cacheFor(path), 'no-store', reason: path);
      }
      for (final path in [
        '/main.dart.js',
        '/flutter_bootstrap.js',
        '/flutter_service_worker.js',
        '/version.json',
      ]) {
        expect(cacheFor(path), contains('no-cache'), reason: path);
      }
    });
  });

  test('the README never advises a project-wide session limit', () {
    final readme = File('README.md').readAsStringSync();
    expect(readme, isNot(contains('set the session time-box')));
    expect(
      readme,
      contains('Do not set a session time limit or inactivity timeout'),
    );
  });
}
