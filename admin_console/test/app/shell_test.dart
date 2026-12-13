import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/fake_auth_gateway.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/data/session.dart';
import 'package:vt_admin/features/auth/sign_in_screen.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../helpers/pump.dart';

/// A destination in the side navigation, by its accessible name.
Finder nav(String label) => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.button == true &&
      // A page may have put an attention dot on the item, which is read out
      // after its name.
      (w.properties.label == label ||
          w.properties.label == '$label, needs attention' ||
          w.properties.label == '$label, has a problem'),
);

void main() {
  group('navigation', () {
    testWidgets('groups, labels and the account block, as in the mockup', (
      tester,
    ) async {
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      expect(c.path, '/overview');
      for (final label in [
        'Watch',
        'Manage',
        'Access',
        'Analytics',
        'Plan health',
        'Users',
        'AI provider',
        'App settings',
        'Admins',
        'Activity log',
        'Maya Lindqvist',
        'Owner',
      ]) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byTooltip('Sign out'), findsOneWidget);
      expect(find.byTooltip('Switch to dark appearance'), findsOneWidget);
    });

    testWidgets('every destination opens its page with the mockup title', (
      tester,
    ) async {
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      const pages = {
        'Analytics': '/analytics',
        'Plan health': '/health',
        'Users': '/users',
        'AI provider': '/provider',
        'Payments': '/payments',
        'App settings': '/settings',
        'Admins': '/admins',
        'Activity log': '/activity',
        'Overview': '/overview',
      };
      for (final e in pages.entries) {
        await tester.tap(nav(e.key));
        await settle(tester);
        expect(c.path, e.value);
        // Once in the navigation, once as the page heading.
        expect(find.text(e.key), findsNWidgets(2), reason: e.key);
      }
      await tester.tap(nav('My account: Maya Lindqvist, Owner'));
      await settle(tester);
      expect(c.path, '/account');
      expect(find.text('My account'), findsOneWidget);
    });

    testWidgets('a user page keeps Users highlighted', (tester) async {
      await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/users/usr_1',
      );
      final shell = tester.widget<AcNavShell>(find.byType(AcNavShell));
      expect(shell.location, '/users/usr_1');
      expect(tester.getSemantics(nav('Users')), isSemantics(isSelected: true));
    });

    testWidgets('an unknown address shows Page not found inside the console', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/nothing/here',
      );
      expect(c.path, '/nothing/here');
      expect(find.byType(AcNavShell), findsOneWidget);
      expect(find.text("We can't find that page"), findsOneWidget);
      await tap(tester, button('Go to Overview'));
      expect(c.path, '/overview');
    });

    testWidgets('attention dots come from navAttentionProvider', (
      tester,
    ) async {
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      expect(find.byKey(const ValueKey('dot-/health')), findsNothing);
      c.container.read(navAttentionProvider.notifier).state = {
        '/health': 'bad',
        '/provider': 'warn',
      };
      await settle(tester);
      expect(find.byKey(const ValueKey('dot-/health')), findsOneWidget);
      expect(find.byKey(const ValueKey('dot-/provider')), findsOneWidget);
      expect(
        find.bySemanticsLabel('Plan health, has a problem'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('AI provider, needs attention'),
        findsOneWidget,
      );
    });

    testWidgets('a registered leave guard can keep the person on the page', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/settings',
      );
      final asked = <LeaveReason>[];
      var allow = false;
      c.container
          .read(leaveGuardProvider.notifier)
          .state = (context, reason) async {
        asked.add(reason);
        return allow;
      };
      await tester.tap(nav('Users'));
      await settle(tester);
      expect(c.path, '/settings');
      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      expect(c.auth.signedIn, isTrue);
      expect(asked, [LeaveReason.navigate, LeaveReason.signOut]);

      allow = true;
      await tester.tap(nav('Users'));
      await settle(tester);
      expect(c.path, '/users');
    });

    testWidgets('sign out goes to sign-in', (tester) async {
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      expect(c.path, '/sign-in');
      expect(c.auth.signedIn, isFalse);
    });
  });

  group('roles', () {
    testWidgets('a Viewer sees the view-only banner on every page', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('priya.nair@example.com'),
      );
      expect(find.text('Viewer'), findsOneWidget);
      for (final path in ['/overview', '/users', '/settings', '/account']) {
        c.router.go(path);
        await settle(tester);
        expect(find.text(AcPage.viewOnlyText), findsOneWidget, reason: path);
      }
      expect(c.container.read(canWriteProvider), isFalse);
      expect(c.container.read(isOwnerProvider), isFalse);
    });

    testWidgets('an Admin and the Owner do not', (tester) async {
      for (final (email, owner) in [
        ('dana.okafor@example.com', false),
        ('maya@example.com', true),
      ]) {
        final c = await pumpConsole(tester, auth: signedInAs(email));
        expect(find.text(AcPage.viewOnlyText), findsNothing);
        expect(c.container.read(canWriteProvider), isTrue);
        expect(c.container.read(isOwnerProvider), owner);
        expect(c.container.read(meProvider).value!.email, email);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('layout', () {
    testWidgets('side navigation at desktop width, no menu button', (
      tester,
    ) async {
      await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      expect(find.byTooltip('Open menu'), findsNothing);
      expect(find.text('Analytics'), findsOneWidget);
    });

    for (final width in [375.0, 768.0]) {
      testWidgets('a drawer at $width wide', (tester) async {
        final c = await pumpConsole(
          tester,
          auth: signedInAs('maya@example.com'),
          size: Size(width, 800),
        );
        expect(find.text('Analytics'), findsNothing);
        await tester.tap(find.byTooltip('Open menu'));
        await settle(tester);
        expect(find.text('Analytics'), findsOneWidget);
        await tester.tap(nav('Analytics'));
        await settle(tester);
        expect(c.path, '/analytics');
        // The drawer has closed; only the page heading says Analytics.
        expect(find.text('Analytics'), findsOneWidget);
      });
    }

    testWidgets('the account page fits a phone without overflowing', (
      tester,
    ) async {
      await pumpConsole(
        tester,
        auth: signedInAs('dana.okafor@example.com'),
        at: '/account',
        size: const Size(375, 800),
      );
      expect(find.text('My account'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the signed-out screens fit a phone without overflowing', (
      tester,
    ) async {
      final c = await pumpConsole(tester, size: const Size(375, 700));
      for (final path in ['/sign-in', '/forgot', '/forgot/sent']) {
        c.router.go(path);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: path);
      }
    });
  });

  group('accessibility', () {
    testWidgets('Skip to content is the first Tab stop', (tester) async {
      await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      final skip = find.text('Skip to content');
      expect(tester.getTopLeft(skip).dy, lessThan(0));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await settle(tester);
      expect(tester.getTopLeft(skip).dy, greaterThan(0));
    });

    testWidgets('inputs are labelled and controls are at least 44 high', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpConsole(tester);
      expect(find.bySemanticsLabel('Email address'), findsOneWidget);
      expect(find.bySemanticsLabel('Password'), findsOneWidget);
      expect(
        tester.getSize(button('Sign in')).height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getSize(find.byTooltip('Switch between light and dark')).height,
        greaterThanOrEqualTo(44),
      );
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('light and dark', () {
    testWidgets('the switch changes the theme and remembers the choice', (
      tester,
    ) async {
      browser.storageClear();
      final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
      Brightness showing() =>
          Theme.of(tester.element(find.byType(AcNavShell))).brightness;
      expect(showing(), Brightness.light);
      await tester.tap(find.byTooltip('Switch to dark appearance'));
      await settle(tester);
      expect(showing(), Brightness.dark);
      expect(c.container.read(themeModeProvider), ThemeMode.dark);
      expect(browser.storageRead('vt-admin-theme'), 'dark');
      expect(ThemeModeController().state, ThemeMode.dark);
      browser.storageClear();
    });
  });

  group('idle sign-out', () {
    const idle = Duration(minutes: 30);

    testWidgets('after 30 minutes: signed out, told why, and returned to the '
        'same page after signing back in', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/users/usr_7',
        idle: idle,
      );
      expect(c.path, '/users/usr_7');
      await tester.pump(idle + const Duration(seconds: 1));
      await settle(tester);
      expect(c.auth.signedIn, isFalse);
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.idle]!),
        findsOneWidget,
      );

      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'four unrelated words here');
      await tap(tester, button('Sign in'));
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/users/usr_7');
    });

    testWidgets('activity keeps the session alive', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        idle: idle,
      );
      await tester.pump(const Duration(minutes: 20));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(700, 400));
      await mouse.moveTo(const Offset(720, 420));
      await tester.pump(const Duration(minutes: 20));
      expect(c.auth.signedIn, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.shift);
      await tester.pump(const Duration(minutes: 20));
      expect(c.auth.signedIn, isTrue);
      await tester.pump(const Duration(minutes: 11));
      await settle(tester);
      expect(c.auth.signedIn, isFalse);
      await mouse.removePointer();
    });

    testWidgets('nothing happens on the signed-out screens', (tester) async {
      final c = await pumpConsole(tester, idle: idle);
      await tester.pump(idle * 3);
      await settle(tester);
      expect(c.path, '/sign-in');
      expect(c.session.notice, isNull);
    });
  });

  group('starting up', () {
    testWidgets('a signed-out visit to a page is remembered through sign-in', (
      tester,
    ) async {
      final c = await pumpConsole(tester, at: '/activity');
      expect(c.path, '/sign-in');
      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'four unrelated words here');
      await tap(tester, button('Sign in'));
      expect(c.path, '/code');
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/activity');
      // Used once: signing out and in again lands on Overview.
      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'four unrelated words here');
      await tap(tester, button('Sign in'));
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/overview');
    });

    testWidgets('when the admin record cannot be loaded: retry or sign out', (
      tester,
    ) async {
      final auth = FakeAuthGateway(signedIn: true);
      var fail = true;
      final c = await pumpConsole(
        tester,
        auth: auth,
        handlers: {
          'me.get': (p) {
            if (fail) throw const ApiFailure.offline();
            return {
              'user_id': 'a',
              'email': 'maya@example.com',
              'name': 'Maya Lindqvist',
              'role': 'owner',
              'status': 'active',
              'two_step_on': true,
              'recovery_left': 8,
            };
          },
        },
      );
      expect(find.text("We couldn't reach VitalTable"), findsOneWidget);
      expect(c.session.meStatus, MeStatus.failed);
      fail = false;
      await tap(tester, button('Try again'));
      expect(c.path, '/code');
    });

    testWidgets('no console page builds before two-step is passed', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: FakeAuthGateway(signedIn: true),
        at: '/account',
      );
      expect(c.path, '/code');
      expect(find.byType(AcNavShell), findsNothing);
      expect(c.api.calls.map((x) => x.action).toSet(), {'me.get'});
    });
  });
}
