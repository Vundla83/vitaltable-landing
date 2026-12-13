import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/session.dart';
import 'package:vt_admin/features/account/account_page.dart';
import 'package:vt_admin/features/auth/gate_scaffold.dart';
import 'package:vt_admin/features/auth/sign_in_screen.dart';

import '../../helpers/pump.dart';

const _nothingChanged =
    " Nothing was changed. You're offline. Reconnect and try again.";
const _newPassword = 'four unrelated words here';

Future<Console> _account(
  WidgetTester tester, [
  String email = 'maya@example.com',
]) => pumpConsole(tester, auth: signedInAs(email), at: '/account');

void main() {
  group('your details', () {
    testWidgets('shows name, email (not editable) and role', (tester) async {
      await _account(tester);
      expect(find.text('My account'), findsOneWidget);
      expect(
        find.text('Your own details and how you sign in.'),
        findsOneWidget,
      );
      final name = tester.widget<EditableText>(field('Name'));
      expect(name.controller.text, 'Maya Lindqvist');
      final email = tester.widget<TextField>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => w is AcTextField && w.label == 'Email address',
          ),
          matching: find.byType(TextField),
        ),
      );
      expect(email.enabled, isFalse);
      expect(email.controller!.text, 'maya@example.com');
      expect(
        find.text(
          'As the owner you can do everything, including managing admins.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an empty name is refused', (tester) async {
      final c = await _account(tester);
      await type(tester, 'Name', '   ');
      await tap(tester, button('Save name'));
      expect(find.text('Enter your name'), findsOneWidget);
      expect(c.api.count('me.update'), 0);
    });

    testWidgets('an unchanged name is not sent', (tester) async {
      final c = await _account(tester);
      await tap(tester, button('Save name'));
      expect(find.text('Your name is already saved.'), findsOneWidget);
      expect(c.api.count('me.update'), 0);
    });

    testWidgets('saving updates the navigation too', (tester) async {
      final c = await _account(tester);
      await type(tester, 'Name', 'Maya L');
      await tap(tester, button('Save name'));
      expect(c.api.calls.last.params, {'name': 'Maya L'});
      expect(find.text('Name saved.'), findsOneWidget);
      expect(c.session.me!.name, 'Maya L');
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'My account: Maya L, Owner',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed save keeps the typed name and offers Try again', (
      tester,
    ) async {
      final c = await _account(tester);
      final real = c.api.handlers['me.update']!;
      c.api.handlers['me.update'] = (p) => throw const ApiFailure.notSent();
      await type(tester, 'Name', 'Maya L');
      await tap(tester, button('Save name'));
      expect(
        find.text("We couldn't save your name.$_nothingChanged"),
        findsOneWidget,
      );
      expect(
        tester.widget<EditableText>(field('Name')).controller.text,
        'Maya L',
      );
      expect(c.session.me!.name, 'Maya Lindqvist');

      c.api.handlers['me.update'] = real;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.session.me!.name, 'Maya L');
    });
  });

  group('change password', () {
    Future<Console> open(WidgetTester tester) async {
      final c = await _account(tester);
      await tap(tester, button('Change password'));
      expect(find.text('Change your password'), findsOneWidget);
      return c;
    }

    Future<void> fill(
      WidgetTester tester, {
      String current = 'my current password',
      String a = _newPassword,
      String b = _newPassword,
    }) async {
      await type(tester, 'Current password', current);
      await type(tester, 'New password', a);
      await type(tester, 'Type the new password again', b);
      await tap(tester, button('Change password').last);
    }

    testWidgets('validation, in order', (tester) async {
      final c = await open(tester);
      await tap(tester, button('Change password').last);
      expect(find.text('Enter your current password.'), findsOneWidget);
      await fill(tester, a: 'short', b: 'short');
      expect(
        find.text('Use at least 12 characters for the new password.'),
        findsOneWidget,
      );
      await fill(tester, b: 'a different second entry');
      expect(find.text("The two new passwords don't match."), findsOneWidget);
      expect(c.auth.calls, isEmpty);
    });

    testWidgets('a wrong current password changes nothing', (tester) async {
      final c = await open(tester);
      await fill(tester, current: 'wrong');
      expect(find.text("That isn't your current password."), findsOneWidget);
      expect(c.auth.calls, ['checkPassword']);
    });

    testWidgets('a failed change keeps the dialog and offers Try again', (
      tester,
    ) async {
      final c = await open(tester);
      c.auth.failNext = AuthFailureKind.other;
      await fill(tester);
      expect(
        find.text(
          "We couldn't change your password. Something went wrong. Try "
          'again.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<EditableText>(field('New password')).controller.text,
        _newPassword,
      );
      await tap(tester, button('Try again'));
      expect(find.text('Change your password'), findsNothing);
      expect(c.auth.calls.sublist(1), [
        'checkPassword',
        'updatePassword',
        'signOutOthers',
      ]);
      expect(
        find.text('Password changed. Your other devices have been signed out.'),
        findsOneWidget,
      );
      // Still signed in here, still through two-step.
      expect(c.auth.aal2, isTrue);
    });

    testWidgets('Cancel closes without asking anything', (tester) async {
      final c = await open(tester);
      await tap(tester, button('Cancel'));
      expect(find.text('Change your password'), findsNothing);
      expect(c.auth.calls, isEmpty);
    });
  });

  group('move to a new phone', () {
    testWidgets('needs a code from the current phone first', (tester) async {
      final c = await _account(tester);
      await tap(tester, button('Move to a new phone'));
      await tap(tester, button('Continue'));
      expect(find.text(AccountPage.codeFormat), findsOneWidget);
      await type(tester, 'Current 6-digit code', '000000');
      await tap(tester, button('Continue'));
      expect(find.text(GateCopy.codeWrong), findsOneWidget);
      expect(c.auth.calls, ['verifyTotp current']);
    });

    testWidgets('old code, new QR, new code: the old phone is removed', (
      tester,
    ) async {
      final c = await _account(tester);
      await tap(tester, button('Move to a new phone'));
      await type(tester, 'Current 6-digit code', '123456');
      await tap(tester, button('Continue'));
      expect(find.text('Set up your new phone'), findsOneWidget);
      expect(find.byType(TotpSetupView), findsOneWidget);

      await type(tester, '6-digit code from the new phone', '000000');
      await tap(tester, button('Finish moving'));
      expect(find.text(GateCopy.codeWrong), findsOneWidget);

      await type(tester, '6-digit code from the new phone', '654321');
      await tap(tester, button('Finish moving'));
      expect(find.text('Set up your new phone'), findsNothing);
      expect(c.auth.calls, [
        'verifyTotp current',
        'enrollTotp',
        'verifyTotp factor-1',
        'verifyTotp factor-1',
        'removeOtherFactors factor-1',
      ]);
      expect(
        find.text(
          'Done. Codes from the old phone no longer work. Your recovery '
          'codes are unchanged.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed move says the old phone still works', (tester) async {
      final c = await _account(tester);
      await tap(tester, button('Move to a new phone'));
      await type(tester, 'Current 6-digit code', '123456');
      await tap(tester, button('Continue'));
      await type(tester, '6-digit code from the new phone', '654321');
      c.auth.failNext = AuthFailureKind.other;
      await tap(tester, button('Finish moving'));
      expect(
        find.text(
          "We couldn't move two-step sign-in. Your old phone still works. "
          'Something went wrong. Try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Set up your new phone'), findsOneWidget);
      await tap(tester, button('Cancel and keep the old phone'));
      expect(find.text('Set up your new phone'), findsNothing);
      expect(
        c.auth.calls.any((x) => x.startsWith('removeOtherFactors')),
        isFalse,
      );
    });
  });

  group('new recovery codes', () {
    testWidgets('shows how many are left, and warns when low', (tester) async {
      await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/account',
        handlers: {
          'me.get': (p) => {
            'user_id': 'a',
            'email': 'maya@example.com',
            'name': 'Maya Lindqvist',
            'role': 'owner',
            'status': 'active',
            'two_step_on': true,
            'recovery_left': 2,
          },
        },
      );
      expect(find.text('Recovery codes: 2 of 10 left'), findsOneWidget);
      expect(find.text('Running low'), findsOneWidget);
    });

    testWidgets('a wrong code makes no new codes', (tester) async {
      final c = await _account(tester);
      expect(find.text('Recovery codes: 8 of 10 left'), findsOneWidget);
      expect(find.text('Running low'), findsNothing);
      await tap(tester, button('Get new recovery codes'));
      expect(
        find.textContaining('Your 8 current codes stop working straight away.'),
        findsOneWidget,
      );
      await type(tester, '6-digit code from your authenticator app', '000000');
      await tap(tester, button('Continue'));
      expect(find.text(GateCopy.codeWrong), findsOneWidget);
      expect(c.api.count('me.recovery.regenerate'), 0);
    });

    testWidgets('a failed request says the current codes still work', (
      tester,
    ) async {
      final c = await _account(tester);
      c.api.handlers['me.recovery.regenerate'] = (p) =>
          throw const ApiFailure('server', 'Boom.');
      await tap(tester, button('Get new recovery codes'));
      await type(tester, '6-digit code from your authenticator app', '123456');
      await tap(tester, button('Continue'));
      // Code `server`: the server's own words.
      expect(find.text('Boom.'), findsOneWidget);
      expect(enabled(tester, 'Try again'), isTrue);
    });

    testWidgets('new codes are shown once and must be acknowledged', (
      tester,
    ) async {
      final c = await _account(tester);
      await tap(tester, button('Get new recovery codes'));
      await type(tester, '6-digit code from your authenticator app', '123456');
      await tap(tester, button('Continue'));
      expect(find.text('Your new recovery codes'), findsOneWidget);
      expect(find.byType(RecoveryCodesView), findsOneWidget);
      expect(button('Keep my current codes'), findsNothing);
      expect(enabled(tester, 'Done'), isFalse);
      await tap(tester, find.text("I've saved these codes"));
      expect(enabled(tester, 'Done'), isTrue);
      await tap(tester, button('Done'));
      expect(find.text('Your new recovery codes'), findsNothing);
      expect(find.text('Recovery codes: 10 of 10 left'), findsOneWidget);
      expect(c.api.count('me.recovery.regenerate'), 1);
    });
  });

  group('signing out', () {
    testWidgets('Sign out: this device', (tester) async {
      final c = await _account(tester);
      await tap(tester, button('Sign out'));
      expect(c.path, '/sign-in');
      expect(c.auth.calls, ['signOut']);
      expect(c.session.notice, isNull);
    });

    testWidgets('Sign out of all devices asks first', (tester) async {
      final c = await _account(tester);
      await tap(tester, button('Sign out of all devices'));
      expect(find.text('Sign out of all devices?'), findsOneWidget);
      await tap(tester, button('Stay signed in'));
      expect(c.auth.signedIn, isTrue);

      await tap(tester, button('Sign out of all devices'));
      await tap(tester, button('Sign out everywhere'));
      expect(c.auth.calls, ['signOut everywhere']);
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.signedOutEverywhere]!),
        findsOneWidget,
      );
    });
  });

  group('leaving', () {
    testWidgets('the owner cannot leave; they are pointed to Admins', (
      tester,
    ) async {
      final c = await _account(tester);
      expect(find.text('Leaving the console'), findsOneWidget);
      expect(button('Leave the console'), findsNothing);
      await tap(tester, button('Go to Admins'));
      expect(c.path, '/admins');
    });

    testWidgets('an Admin can leave, after confirming', (tester) async {
      final c = await _account(tester, 'dana.okafor@example.com');
      expect(
        find.text(
          'As an Admin you can change settings, AI providers and users, but '
          'not other admins.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Leave the console'));
      expect(find.text('Leave the console?'), findsOneWidget);
      await tap(tester, button('Stay'));
      expect(c.api.count('me.leave'), 0);

      await tap(tester, button('Leave the console'));
      await tap(tester, button('Leave the console').last);
      expect(c.api.count('me.leave'), 1);
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.leftConsole]!),
        findsOneWidget,
      );
    });

    testWidgets('a failed leave keeps access and says so', (tester) async {
      final c = await _account(tester, 'priya.nair@example.com');
      c.api.handlers['me.leave'] = (p) => throw const ApiFailure.notSent();
      await tap(tester, button('Leave the console'));
      await tap(tester, button('Leave the console').last);
      expect(
        find.text("We couldn't remove your access.$_nothingChanged"),
        findsOneWidget,
      );
      expect(c.auth.signedIn, isTrue);
      expect(c.path, '/account');
    });

    testWidgets('a Viewer can use their own account', (tester) async {
      await _account(tester, 'priya.nair@example.com');
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      for (final label in [
        'Save name',
        'Change password',
        'Move to a new phone',
        'Get new recovery codes',
        'Sign out of all devices',
        'Sign out',
        'Leave the console',
      ]) {
        expect(enabled(tester, label), isTrue, reason: label);
      }
    });
  });
}
