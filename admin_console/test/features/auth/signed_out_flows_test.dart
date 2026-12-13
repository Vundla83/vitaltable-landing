import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/fake_auth_gateway.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/session.dart';
import 'package:vt_admin/features/auth/gate_scaffold.dart';
import 'package:vt_admin/features/auth/recovery_screen.dart';
import 'package:vt_admin/features/auth/set_password_screen.dart';
import 'package:vt_admin/features/auth/setup_screens.dart';
import 'package:vt_admin/features/auth/sign_in_screen.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../../helpers/pump.dart';

const _goodPassword = 'four unrelated words here';

Future<void> _signIn(
  WidgetTester tester, {
  String email = 'maya@example.com',
  String password = _goodPassword,
}) async {
  await type(tester, 'Email address', email);
  await type(tester, 'Password', password);
  await tap(tester, button('Sign in'));
}

void main() {
  group('sign in', () {
    testWidgets('opens on sign-in with the mockup copy', (tester) async {
      final c = await pumpConsole(tester);
      expect(c.path, '/sign-in');
      expect(find.text('Sign in'), findsWidgets);
      expect(
        find.text('Only people invited by the owner can sign in here.'),
        findsOneWidget,
      );
      expect(find.text('The kitchen behind the app'), findsOneWidget);
    });

    testWidgets('needs an email address and a password', (tester) async {
      final c = await pumpConsole(tester);
      await tap(tester, button('Sign in'));
      expect(find.text('Enter your email address'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);

      await type(tester, 'Email address', 'not-an-email');
      await type(tester, 'Password', 'x');
      await tap(tester, button('Sign in'));
      expect(find.text('Enter your email address'), findsOneWidget);
      expect(find.text('Enter your password'), findsNothing);
      expect(c.auth.calls, isEmpty);
    });

    testWidgets('wrong details: says so and clears the password', (
      tester,
    ) async {
      final c = await pumpConsole(tester);
      await _signIn(tester, password: 'wrong');
      expect(find.text(SignInScreen.wrongDetails), findsOneWidget);
      expect(
        tester.widget<EditableText>(field('Password')).controller.text,
        isEmpty,
      );
      expect(c.path, '/sign-in');
    });

    testWidgets('Enter submits, and keeps working after a failed try', (
      tester,
    ) async {
      final c = await pumpConsole(tester);
      await type(tester, 'Email address', 'maya@example.com');
      await type(tester, 'Password', 'wrong');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(find.text(SignInScreen.wrongDetails), findsOneWidget);
      // The field is still the one being typed in.
      expect(tester.testTextInput.hasAnyClients, isTrue);

      await tester.enterText(field('Password'), _goodPassword);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
      expect(c.path, '/code');
    });

    testWidgets('too many tries', (tester) async {
      await pumpConsole(tester);
      await _signIn(tester, password: 'locked');
      expect(find.text(SignInScreen.locked), findsOneWidget);
    });

    testWidgets('offline: says so and keeps the password', (tester) async {
      await pumpConsole(tester);
      await _signIn(tester, password: 'offline');
      expect(find.text(GateCopy.offline), findsOneWidget);
      expect(
        tester.widget<EditableText>(field('Password')).controller.text,
        'offline',
      );
    });

    testWidgets('password then code reaches Overview', (tester) async {
      final c = await pumpConsole(tester);
      await _signIn(tester);
      expect(c.path, '/code');
      expect(find.text('Enter your 6-digit code'), findsOneWidget);
      // The form sends itself at the sixth digit.
      await type(tester, 'Code from your authenticator app', '123456');
      expect(c.path, '/overview');
      expect(find.text('Overview'), findsWidgets);
    });

    testWidgets('an app account that is not an admin sees No access', (
      tester,
    ) async {
      final c = await pumpConsole(tester);
      await _signIn(tester, email: 'jo.bennett@example.com');
      expect(c.path, '/no-access');
      expect(find.text("You don't have access to the console"), findsOneWidget);
      expect(
        find.textContaining('jo.bennett@example.com', findRichText: true),
        findsOneWidget,
      );
      await tap(tester, button('Sign in with a different account'));
      expect(c.path, '/sign-in');
      expect(c.auth.signedIn, isFalse);
    });

    testWidgets('Forgot your password carries the email across', (
      tester,
    ) async {
      final c = await pumpConsole(tester);
      await type(tester, 'Email address', 'maya@example.com');
      await tap(tester, find.text('Forgot your password?'));
      expect(c.path, '/forgot');
      expect(
        tester.widget<EditableText>(field('Email address')).controller.text,
        'maya@example.com',
      );
    });
  });

  group('code', () {
    Future<Console> atCode(WidgetTester tester) =>
        pumpConsole(tester, auth: FakeAuthGateway(signedIn: true));

    testWidgets('a session without two-step is held on the code screen', (
      tester,
    ) async {
      final c = await atCode(tester);
      expect(c.path, '/code');
      c.router.go('/users');
      await settle(tester);
      expect(c.path, '/code');
    });

    testWidgets('fewer than six digits is refused without asking the server', (
      tester,
    ) async {
      final c = await atCode(tester);
      await type(tester, 'Code from your authenticator app', '123');
      await tap(tester, button('Continue'));
      expect(find.text(GateCopy.codeFormat), findsOneWidget);
      expect(c.auth.calls.where((x) => x.startsWith('verifyTotp')), isEmpty);
    });

    testWidgets('a pasted code with a space is accepted', (tester) async {
      final c = await atCode(tester);
      await type(tester, 'Code from your authenticator app', '123 456');
      expect(c.path, '/overview');
    });

    testWidgets('a wrong code', (tester) async {
      final c = await atCode(tester);
      await type(tester, 'Code from your authenticator app', '000000');
      expect(find.text(GateCopy.codeWrong), findsOneWidget);
      expect(c.path, '/code');
    });

    testWidgets('too many wrong codes', (tester) async {
      final c = await atCode(tester);
      await type(tester, 'Code from your authenticator app', '111111');
      expect(find.text(GateCopy.codeLocked), findsOneWidget);
      expect(c.path, '/code');
    });

    testWidgets('Sign in as someone else signs out', (tester) async {
      final c = await atCode(tester);
      await tap(tester, find.text('Sign in as someone else'));
      expect(c.path, '/sign-in');
    });
  });

  group('recovery code', () {
    Future<Console> atRecovery(WidgetTester tester) async {
      final c = await pumpConsole(
        tester,
        auth: FakeAuthGateway(signedIn: true),
      );
      await tap(tester, find.text('Use a recovery code instead'));
      expect(c.path, '/recovery');
      return c;
    }

    testWidgets('a short code is refused without asking the server', (
      tester,
    ) async {
      final c = await atRecovery(tester);
      await type(tester, 'Recovery code', 'abc');
      await tap(tester, button('Continue'));
      expect(find.text(RecoveryScreen.incomplete), findsOneWidget);
      expect(c.api.count('me.recovery.use'), 0);
    });

    testWidgets('a used code', (tester) async {
      final c = await atRecovery(tester);
      await type(tester, 'Recovery code', 'used-29xd');
      await tap(tester, button('Continue'));
      expect(find.text(RecoveryScreen.refused), findsOneWidget);
      expect(c.path, '/recovery');
    });

    testWidgets('no connection', (tester) async {
      final c = await atRecovery(tester);
      c.api.handlers['me.recovery.use'] = (p) =>
          throw const ApiFailure.offline();
      await type(tester, 'Recovery code', 'k7mp-29xd');
      await tap(tester, button('Continue'));
      expect(find.text(GateCopy.offline), findsOneWidget);
    });

    testWidgets('a good code removes the authenticator, signs out, and '
        'set-up follows the next sign-in', (tester) async {
      final c = await atRecovery(tester);
      await type(tester, 'Recovery code', 'k7mp-29xd');
      await tap(tester, button('Continue'));
      // Supabase ends every session when the authenticator is removed.
      expect(c.path, '/sign-in');
      expect(c.auth.signedIn, isFalse);
      expect(find.text(SignInScreen.recoveryUsed(7)), findsOneWidget);

      await _signIn(tester);
      expect(c.path, '/setup');
      expect(find.text(SetupScreen.afterRecovery), findsOneWidget);
      // The server refuses everything until set-up is done again.
      c.router.go('/users');
      await settle(tester);
      expect(c.path, '/setup');

      // Re-enrolling does not issue new recovery codes: straight in.
      await type(tester, 'Type the 6-digit code the app shows.', '123456');
      expect(c.path, '/overview');
      expect(c.session.cameFromRecovery, isFalse);
    });

    testWidgets('back to the authenticator', (tester) async {
      final c = await atRecovery(tester);
      await tap(tester, find.text('Use my authenticator app instead'));
      expect(c.path, '/code');
    });
  });

  group('forgot password', () {
    testWidgets('needs a full email address', (tester) async {
      final c = await pumpConsole(tester, at: '/forgot');
      await type(tester, 'Email address', 'maya@');
      await tap(tester, button('Send reset link'));
      expect(find.text(GateCopy.emailFormat), findsOneWidget);
      expect(c.auth.calls, isEmpty);
    });

    testWidgets('sends the link and shows Check your inbox', (tester) async {
      final c = await pumpConsole(tester, at: '/forgot');
      await type(tester, 'Email address', 'maya@example.com');
      await tap(tester, button('Send reset link'));
      expect(c.path, '/forgot/sent');
      expect(c.auth.calls, ['sendPasswordReset maya@example.com']);
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(
        find.textContaining(
          'The link works once, for 1 hour.',
          findRichText: true,
        ),
        findsOneWidget,
      );

      await tap(tester, button('Send it again'));
      expect(c.auth.calls, hasLength(2));
      expect(
        find.text('Sent again, if that address belongs to an admin.'),
        findsOneWidget,
      );
      await tap(tester, button('Back to sign in'));
      expect(c.path, '/sign-in');
    });

    testWidgets('offline is shown; an unknown address is not revealed', (
      tester,
    ) async {
      final c = await pumpConsole(tester, at: '/forgot');
      c.auth.failNext = AuthFailureKind.offline;
      await type(tester, 'Email address', 'maya@example.com');
      await tap(tester, button('Send reset link'));
      expect(find.text(GateCopy.offline), findsOneWidget);
      expect(c.path, '/forgot');

      c.auth.failNext = AuthFailureKind.other;
      await tap(tester, button('Send reset link'));
      expect(c.path, '/forgot/sent');
    });
  });

  group('set a new password (reset link)', () {
    Future<Console> fromLink(WidgetTester tester, {bool hasFactor = true}) =>
        pumpConsole(
          tester,
          auth: FakeAuthGateway(
            signedIn: true,
            hasFactor: hasFactor,
            link: LinkKind.recovery,
          ),
        );

    testWidgets('the link lands on the screen and holds the person there', (
      tester,
    ) async {
      final c = await fromLink(tester);
      expect(c.path, '/set-password');
      expect(find.text('Set a new password'), findsOneWidget);
      expect(
        find.textContaining('maya@example.com', findRichText: true),
        findsOneWidget,
      );
      c.router.go('/overview');
      await settle(tester);
      expect(c.path, '/set-password');
    });

    testWidgets('validation: length, then match', (tester) async {
      final c = await fromLink(tester);
      await type(tester, 'New password', 'short');
      await tap(tester, button('Save new password'));
      expect(find.text(SetPasswordScreen.tooShort), findsOneWidget);

      await type(tester, 'New password', _goodPassword);
      await type(tester, 'Type it again', 'something else entirely');
      await tap(tester, button('Save new password'));
      expect(find.text(SetPasswordScreen.mismatch), findsOneWidget);
      expect(c.auth.calls, isEmpty);
    });

    testWidgets('with two-step set up, a code is asked for before saving', (
      tester,
    ) async {
      final c = await fromLink(tester);
      await type(tester, 'New password', _goodPassword);
      await type(tester, 'Type it again', _goodPassword);
      await tap(tester, button('Save new password'));
      expect(find.text('Enter your 6-digit code'), findsOneWidget);
      expect(c.auth.calls, isEmpty);

      await type(tester, 'Code from your authenticator app', '000000');
      expect(find.text(GateCopy.codeWrong), findsOneWidget);
      expect(c.auth.calls.contains('updatePassword'), isFalse);

      await type(tester, 'Code from your authenticator app', '123456');
      expect(
        c.auth.calls,
        containsAllInOrder([
          'verifyTotp current',
          'updatePassword',
          'signOut everywhere',
        ]),
      );
      expect(c.path, '/sign-in');
      expect(
        find.text(SignInScreen.notices[SignInNotice.passwordChanged]!),
        findsOneWidget,
      );
    });

    testWidgets('without two-step it saves straight away', (tester) async {
      final c = await fromLink(tester, hasFactor: false);
      await type(tester, 'New password', _goodPassword);
      await type(tester, 'Type it again', _goodPassword);
      await tap(tester, button('Save new password'));
      expect(c.auth.calls.first, 'updatePassword');
      expect(c.path, '/sign-in');
    });

    testWidgets('a refused or failed save keeps the form', (tester) async {
      final c = await fromLink(tester, hasFactor: false);
      await type(tester, 'New password', _goodPassword);
      await type(tester, 'Type it again', _goodPassword);
      for (final (kind, message) in [
        (AuthFailureKind.weakPassword, SetPasswordScreen.weak),
        (AuthFailureKind.samePassword, SetPasswordScreen.same),
        (AuthFailureKind.sessionGone, SetPasswordScreen.linkGone),
        (AuthFailureKind.offline, GateCopy.offline),
      ]) {
        c.auth.failNext = kind;
        await tap(tester, button('Save new password'));
        expect(find.text(message), findsOneWidget, reason: kind.name);
        expect(c.path, '/set-password');
      }
    });

    testWidgets('Show passwords reveals both fields', (tester) async {
      await fromLink(tester);
      bool hidden(String label) =>
          tester.widget<EditableText>(field(label)).obscureText;
      expect(hidden('New password') && hidden('Type it again'), isTrue);
      await tap(tester, find.text('Show passwords'));
      expect(hidden('New password') || hidden('Type it again'), isFalse);
    });
  });

  group('welcome (invite link)', () {
    Future<Console> fromInvite(WidgetTester tester) => pumpConsole(
      tester,
      auth: FakeAuthGateway(
        signedIn: true,
        email: 'sam.whitfield@example.com',
        hasFactor: false,
        link: LinkKind.invite,
      ),
    );

    testWidgets('asks for a name and a password', (tester) async {
      final c = await fromInvite(tester);
      expect(c.path, '/welcome');
      expect(find.text('Welcome to the VitalTable console'), findsOneWidget);
      expect(
        find.textContaining('as a Viewer', findRichText: true),
        findsOneWidget,
      );
      await tap(tester, button('Continue to two-step set-up'));
      expect(find.text(SetPasswordScreen.nameMissing), findsOneWidget);
      expect(c.auth.calls, isEmpty);
    });

    testWidgets('name and password, then set-up, codes and the console', (
      tester,
    ) async {
      final c = await fromInvite(tester);
      await type(tester, 'Your name', 'Sam Whitfield');
      await type(tester, 'New password', _goodPassword);
      await type(tester, 'Type it again', _goodPassword);
      await tap(tester, button('Continue to two-step set-up'));
      expect(c.auth.metadataName, 'Sam Whitfield');
      expect(c.path, '/setup');
      expect(find.textContaining('Step 1 of 2.'), findsOneWidget);

      await type(tester, 'Type the 6-digit code the app shows.', '123456');
      expect(c.path, '/setup/codes');
      expect(find.text('Save your recovery codes'), findsOneWidget);
      expect(c.session.pendingCodes, hasLength(10));
      // The name typed on Welcome has reached the admin record.
      expect(c.session.me!.name, 'Sam Whitfield');
      expect(c.session.me!.isActive, isTrue);

      // No way on without the tick.
      expect(enabled(tester, 'Continue to the console'), isFalse);
      c.router.go('/overview');
      await settle(tester);
      expect(c.path, '/setup/codes');

      await tap(tester, find.text("I've saved these codes"));
      expect(enabled(tester, 'Continue to the console'), isTrue);
      await tap(tester, button('Continue to the console'));
      expect(c.path, '/overview');
      expect(
        find.text('Two-step sign-in is on. Welcome to the console.'),
        findsOneWidget,
      );
      // A Viewer: the view-only banner is there.
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
    });
  });

  group('link expired', () {
    testWidgets('a dead link shows the screen, with 24-hour invites', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: FakeAuthGateway(link: LinkKind.expired),
        at: '/set-password',
      );
      expect(c.path, '/link-expired');
      expect(find.text('This link no longer works'), findsOneWidget);
      expect(
        find.text(
          'Links to set a password can be used once. Reset links stop '
          'working after 1 hour, and invites after 24 hours.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('7 days'), findsNothing);

      await tap(tester, button('Send me a new reset link'));
      expect(c.path, '/forgot');
    });

    testWidgets('Back to sign in', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: FakeAuthGateway(link: LinkKind.expired),
      );
      await tap(tester, button('Back to sign in'));
      expect(c.path, '/sign-in');
    });

    testWidgets('a password screen opened with no link at all', (tester) async {
      final c = await pumpConsole(tester, at: '/welcome');
      expect(c.path, '/link-expired');
    });
  });

  group('two-step set-up', () {
    Future<Console> atSetup(WidgetTester tester) => pumpConsole(
      tester,
      auth: FakeAuthGateway(
        signedIn: true,
        email: 'new.admin@example.com',
        hasFactor: false,
      ),
    );

    testWidgets('shows the QR code and the key to type instead', (
      tester,
    ) async {
      final c = await atSetup(tester);
      expect(c.path, '/setup');
      expect(find.text('Set up two-step sign-in'), findsOneWidget);
      expect(find.byType(TotpSetupView), findsOneWidget);
      expect(find.text('JBSW Y3DP EHPK 3PXP K4TU MQ2A'), findsNothing);
      await tap(tester, find.text("Can't scan? Type this key instead"));
      expect(find.text('JBSW Y3DP EHPK 3PXP K4TU MQ2A'), findsOneWidget);
    });

    testWidgets('cannot be skipped: every address leads back', (tester) async {
      final c = await atSetup(tester);
      for (final path in ['/overview', '/account', '/code', '/setup/codes']) {
        c.router.go(path);
        await settle(tester);
        expect(c.path, '/setup', reason: path);
      }
      // No server data is served either.
      final failure = await tester.runAsync(() async {
        try {
          await c.api.call<Object?>('overview.get');
          return null;
        } on ApiFailure catch (e) {
          return e;
        }
      });
      expect(failure?.code, 'mfa_required');
    });

    testWidgets('a wrong first code', (tester) async {
      final c = await atSetup(tester);
      await type(tester, 'Type the 6-digit code the app shows.', '000000');
      expect(find.text(SetupScreen.wrongCode), findsOneWidget);
      expect(c.path, '/setup');
      expect(c.api.count('me.setup.complete'), 0);
    });

    testWidgets('too few digits', (tester) async {
      await atSetup(tester);
      await type(tester, 'Type the 6-digit code the app shows.', '12');
      await tap(tester, button('Confirm code'));
      expect(find.text(GateCopy.codeFormat), findsOneWidget);
    });

    testWidgets('set-up that cannot start offers a retry', (tester) async {
      final auth = FakeAuthGateway(
        signedIn: true,
        email: 'new.admin@example.com',
        hasFactor: false,
      )..failNext = AuthFailureKind.offline;
      await pumpConsole(tester, auth: auth);
      expect(find.byType(TotpSetupView), findsNothing);
      expect(enabled(tester, 'Confirm code'), isFalse);
      await tap(tester, find.text('Try again'));
      expect(find.byType(TotpSetupView), findsOneWidget);
    });

    testWidgets('Sign out and finish later', (tester) async {
      final c = await atSetup(tester);
      await tap(tester, find.text('Sign out and finish later'));
      expect(c.path, '/sign-in');
    });

    testWidgets('codes can be copied and downloaded', (tester) async {
      final c = await atSetup(tester);
      await type(tester, 'Type the 6-digit code the app shows.', '123456');
      expect(c.path, '/setup/codes');
      final codes = c.session.pendingCodes!;
      expect(find.text(codes.first), findsOneWidget);

      browser.savedFiles.clear();
      await tap(tester, button('Download as a file'));
      expect(browser.savedFiles.single.name, RecoveryCodesView.fileName);
      expect(browser.savedFiles.single.text, contains(codes.last));
      expect(
        find.text('Recovery codes downloaded. Keep the file somewhere safe.'),
        findsOneWidget,
      );
    });

    testWidgets('a reload at the codes step still ends with codes', (
      tester,
    ) async {
      // Through two-step, but the server was never told: still "invited".
      final c = await pumpConsole(
        tester,
        auth: FakeAuthGateway(
          signedIn: true,
          email: 'new.admin@example.com',
          aal2: true,
        ),
      );
      expect(c.path, '/setup/codes');
      expect(c.session.pendingCodes, hasLength(10));
      expect(find.byType(RecoveryCodesView), findsOneWidget);
    });

    testWidgets('a failed finish offers a retry', (tester) async {
      final c = await atSetup(tester);
      final real = c.api.handlers['me.setup.complete']!;
      c.api.handlers['me.setup.complete'] = (p) =>
          throw const ApiFailure.offline();
      await type(tester, 'Type the 6-digit code the app shows.', '123456');
      expect(c.path, '/setup/codes');
      expect(find.text("We couldn't finish set-up"), findsOneWidget);
      c.api.handlers['me.setup.complete'] = real;
      await tap(tester, button('Try again'));
      expect(find.byType(RecoveryCodesView), findsOneWidget);
    });
  });
}
