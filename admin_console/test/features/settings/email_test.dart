import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// App settings, Email sending: who sends the sign-up, reset and invite
/// emails. Only the owner changes it; admins may send a test with the
/// saved details; a custom sender is saved only after a test of exactly
/// those details passed.
void main() {
  const secret = 're_example_not_real_1234';

  Json emailJson({
    String setup = 'ok',
    bool custom = false,
    Json? saved,
    Json? lastTest,
    int version = 3,
  }) => {
    'setup': setup,
    'live': setup != 'ok'
        ? null
        : {
            'custom': custom,
            'host': custom ? 'smtp.resend.com' : null,
            'port': custom ? 465 : null,
            'user': custom ? 'resend' : null,
            'sender_email': custom ? 'hello@example.com' : null,
            'sender_name': custom ? 'VitalTable' : null,
            'hourly_limit': custom ? 30 : null,
          },
    'saved': saved,
    'last_test': lastTest,
    'version': version,
  };

  const savedCustom = <String, Object?>{
    'mode': 'custom',
    'host': 'smtp.resend.com',
    'port': 465,
    'user': 'resend',
    'sender_name': 'VitalTable',
    'sender_email': 'hello@example.com',
    'hourly_limit': 30,
    'password_saved': true,
    'updated_at': '2026-11-20T10:00:00Z',
    'updated_by': 'Maya Lindqvist',
  };

  Future<SettingsConsole> open(
    WidgetTester tester, {
    String email = owner,
    Json? state,
    Map<String, FakeHandler> handlers = const {},
    Size size = const Size(1366, 900),
  }) async {
    final s = await pumpSettings(
      tester,
      email: email,
      size: size,
      handlers: {'email.get': (p) => state ?? emailJson(), ...handlers},
    );
    s.console.router.go('/settings?section=email');
    await settle(tester);
    return s;
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await settle(tester);
    await tester.tap(f);
    await settle(tester);
  }

  /// Chooses "Your own email provider", Resend, and fills the rest.
  Future<void> fillResend(WidgetTester tester) async {
    await press(tester, find.text('Your own email provider'));
    await press(tester, find.text('Resend'));
    await type(tester, 'Password', secret);
    await type(tester, 'Sender name', 'VitalTable');
    await type(tester, 'Sender address', 'hello@example.com');
  }

  Json passed(Json p) => {
    'ok': true,
    'kind': 'sent',
    'at': DateTime.now().toUtc().toIso8601String(),
    'receipt': 'receipt-1',
  };

  testWidgets('the built-in sender is in use, with a warning in the list', (
    tester,
  ) async {
    await open(tester);
    expect(find.text("Supabase's built-in sender"), findsWidgets);
    expect(find.text('Not for real users'), findsOneWidget);
    expect(textHas('2 emails an hour'), findsWidgets);
    expect(textHas('Built-in sender, 2 an hour'), findsOneWidget);
    expect(find.text("What the console can't check"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no token on the server: the steps, and "Check again"', (
    tester,
  ) async {
    var calls = 0;
    final s = await open(
      tester,
      handlers: {
        'email.get': (p) {
          calls++;
          return emailJson(setup: 'missing_token');
        },
      },
    );
    expect(find.text("We can't see the email settings yet"), findsOneWidget);
    expect(textHas('MANAGEMENT_API_TOKEN'), findsWidgets);
    expect(find.text('Your own email provider'), findsNothing);
    await press(tester, button('Check again'));
    expect(calls, 2);
    expect(textHas("We still can't find the token"), findsOneWidget);
    expect(s.api.count('email.save'), 0);
  });

  testWidgets('an admin is told only the owner can set it up', (tester) async {
    await open(
      tester,
      email: admin,
      state: emailJson(setup: 'missing_token'),
    );
    expect(textHas('Only the owner can do this'), findsOneWidget);
  });

  testWidgets('a token Supabase refuses', (tester) async {
    await open(tester, state: emailJson(setup: 'rejected'));
    expect(textHas('Supabase refused the access token'), findsOneWidget);
  });

  testWidgets('a Supabase it cannot reach', (tester) async {
    await open(tester, state: emailJson(setup: 'unreachable'));
    expect(textHas("We couldn't reach Supabase"), findsOneWidget);
  });

  testWidgets('a failed read offers Try again', (tester) async {
    await open(
      tester,
      handlers: {'email.get': (p) => throw const ApiFailure.notSent()},
    );
    expect(textHas("We couldn't read the email settings"), findsOneWidget);
    expect(button('Try again'), findsOneWidget);
  });

  testWidgets('owner: a preset fills the server; the change is counted; '
      'saving waits for a passing test of exactly these details', (
    tester,
  ) async {
    Json? tested;
    Json? saved;
    final s = await open(
      tester,
      handlers: {
        'email.test': (p) {
          tested = p;
          return passed(p);
        },
        'email.save': (p) {
          saved = p;
          return emailJson(custom: true, saved: savedCustom, version: 4);
        },
      },
    );
    await fillResend(tester);
    expect(
      tester.widget<EditableText>(field('Server address')).controller.text,
      'smtp.resend.com',
    );
    expect(tester.widget<EditableText>(field('Port')).controller.text, '465');
    expect(
      tester.widget<EditableText>(field('Username')).controller.text,
      'resend',
    );
    expect(textHas('unsaved'), findsWidgets);

    // Not yet tested: the review is refused and says why.
    await review(tester);
    expect(find.textContaining('Save '), findsNothing);
    expect(textHas('Send a test email with these details first'), findsWidgets);

    await type(tester, 'Send it to', 'maya@example.com');
    await press(tester, button('Send test email'));
    expect(tested!['to'], 'maya@example.com');
    expect(tested!['details'], {
      'host': 'smtp.resend.com',
      'port': 465,
      'user': 'resend',
      'password': secret,
      'sender_name': 'VitalTable',
      'sender_email': 'hello@example.com',
    });
    expect(find.text('Test email sent'), findsOneWidget);

    await review(tester);
    expect(textHas('A new password (hidden)'), findsOneWidget);
    // Nowhere in the text shown (the password box shows only dots).
    expect(
      find.byWidgetPredicate(
        (w) =>
            (w is Text && (w.data ?? '').contains(secret)) ||
            (w is RichText && w.text.toPlainText().contains(secret)),
      ),
      findsNothing,
    );
    expect(textHas('changes sign-in emails for everyone'), findsOneWidget);
    await press(tester, button('Save 1 change'));
    expect(saved!['mode'], 'custom');
    expect(saved!['receipt'], 'receipt-1');
    expect(saved!['version'], 3);
    expect(saved!['hourly_limit'], 30);
    expect((saved!['details'] as Map)['password'], secret);

    // Saved: the password is gone from the page.
    expect(find.text('Your own email provider'), findsWidgets);
    expect(textHas('VitalTable, hello@example.com'), findsOneWidget);
    for (final e in tester.widgetList<EditableText>(
      find.byType(EditableText),
    )) {
      expect(e.controller.text, isNot(secret));
    }
    expect(s.api.count('settings.save'), 0);
  });

  testWidgets('changing a detail after the test asks for another test', (
    tester,
  ) async {
    await open(tester, handlers: {'email.test': passed});
    await fillResend(tester);
    await press(tester, button('Send test email'));
    await type(tester, 'Sender name', 'VitalTable team');
    expect(textHas('The details have changed since this test'), findsOneWidget);
    await review(tester);
    expect(find.textContaining('Save '), findsNothing);
  });

  for (final (kind, title) in [
    ('auth', 'Login refused'),
    ('connect', 'Could not connect'),
    ('sender', 'Sender address not allowed'),
    ('tls', 'Secure connection failed'),
    ('port_blocked', "This port can't be tested from here"),
    ('timeout', 'No answer in time'),
    ('other', 'The test email was not sent'),
  ]) {
    testWidgets('a test that fails with $kind says so', (tester) async {
      await open(
        tester,
        handlers: {
          'email.test': (p) => {
            'ok': false,
            'kind': kind,
            'at': DateTime.now().toUtc().toIso8601String(),
            'receipt': null,
          },
        },
      );
      await fillResend(tester);
      await press(tester, button('Send test email'));
      expect(find.text(title), findsOneWidget);
      expect(textHas('Nothing was sent'), findsWidgets);
    });
  }

  testWidgets('an app setting and the email are saved together; if only the '
      'email fails, the rest is saved and the email edit is kept', (
    tester,
  ) async {
    final s = await open(
      tester,
      handlers: {
        'email.test': passed,
        'settings.save': (p) =>
            settingsJson(values: {'timeout': 75}, versions: {'timeout': 2}),
        'email.save': (p) => throw const ApiFailure(
          'provider_failed',
          "Supabase didn't accept the change. Nothing was changed.",
        ),
      },
    );
    await fillResend(tester);
    await press(tester, button('Send test email'));
    await setText(tester, 'timeout', '75');
    await review(tester);
    expect(find.text('Save 2 changes?'), findsOneWidget);
    await press(tester, button('Save 2 changes'));
    expect(s.api.count('settings.save'), 1);
    expect(s.api.count('email.save'), 1);
    expect(textHas("The email change wasn't saved"), findsWidgets);
    expect(textHas("Supabase didn't accept the change"), findsWidgets);
    expect(find.text('1 unsaved change'), findsOneWidget);
  });

  testWidgets('switching back to the built-in sender keeps the details', (
    tester,
  ) async {
    Json? saved;
    await open(
      tester,
      state: emailJson(custom: true, saved: savedCustom),
      handlers: {
        'email.save': (p) {
          saved = p;
          return emailJson(saved: {...savedCustom, 'mode': 'builtin'});
        },
      },
    );
    expect(textHas('VitalTable, hello@example.com'), findsOneWidget);
    await press(tester, find.text("Supabase's built-in sender").last);
    await review(tester);
    expect(
      textHas(
        "Your own email provider (smtp.resend.com) becomes Supabase's "
        'built-in sender',
      ),
      findsOneWidget,
    );
    await press(tester, button('Save 1 change'));
    expect(saved, {'mode': 'builtin', 'version': 3});
    expect(button('Remove saved details'), findsOneWidget);
  });

  testWidgets('changing only the hourly limit still needs a test, and the '
      'save carries its receipt', (tester) async {
    Json? saved;
    await open(
      tester,
      state: emailJson(custom: true, saved: savedCustom),
      handlers: {
        'email.test': passed,
        'email.save': (p) {
          saved = p;
          return emailJson(custom: true, saved: savedCustom, version: 4);
        },
      },
    );
    await type(tester, 'Most emails in an hour', '60');
    await review(tester);
    expect(find.text('Save 1 change?'), findsNothing);
    expect(textHas('Send a test email with these details first'), findsWidgets);
    await press(tester, button('Send test email'));
    await review(tester);
    await press(tester, button('Save 1 change'));
    expect(saved!['receipt'], 'receipt-1');
    expect(saved!['hourly_limit'], 60);
    expect((saved!['details'] as Map).containsKey('password'), isFalse);
  });

  testWidgets('a sender Supabase already uses, with nothing saved here, is '
      'not an unsaved change', (tester) async {
    await open(tester, state: emailJson(custom: true));
    expect(find.text('1 unsaved change'), findsNothing);
    expect(button('Review and save'), findsNothing);
  });

  testWidgets('another server or username needs the password again', (
    tester,
  ) async {
    await open(tester, state: emailJson(custom: true, saved: savedCustom));
    expect(field('Password'), findsNothing);
    await press(tester, find.text('Brevo'));
    expect(field('Password'), findsOneWidget);
  });

  testWidgets('a port the server cannot use is refused before testing', (
    tester,
  ) async {
    await open(tester);
    await fillResend(tester);
    await type(tester, 'Port', '8080');
    expect(textHas('Use port 465'), findsWidgets);
  });

  testWidgets('saved but not recorded: says so as the server put it, and '
      'reads the settings again', (tester) async {
    var reads = 0;
    final s = await open(
      tester,
      handlers: {
        'email.get': (p) {
          reads++;
          return emailJson();
        },
        'email.test': passed,
        'email.save': (p) => throw const ApiFailure(
          'partial',
          "The new sender is in use, but we couldn't record it here. Reload "
              'before changing it again.',
        ),
      },
    );
    await fillResend(tester);
    await press(tester, button('Send test email'));
    await review(tester);
    await press(tester, button('Save 1 change'));
    expect(find.text('Save 1 change?'), findsNothing);
    expect(textHas('The new sender is in use'), findsWidgets);
    expect(textHas("wasn't saved"), findsNothing);
    expect(reads, 2);
    expect(s.api.count('email.save'), 1);
  });

  testWidgets('without the username from the server, none is shown', (
    tester,
  ) async {
    await open(
      tester,
      email: admin,
      state: emailJson(custom: true, saved: {...savedCustom, 'user': null}),
    );
    expect(find.text('Username'), findsNothing);
    expect(textHas('smtp.resend.com, port 465'), findsWidgets);
  });

  testWidgets('removing saved details asks first', (tester) async {
    var removed = 0;
    await open(
      tester,
      state: emailJson(saved: {...savedCustom, 'mode': 'builtin'}),
      handlers: {
        'email.removeSaved': (p) {
          removed++;
          return emailJson();
        },
      },
    );
    await press(tester, button('Remove saved details'));
    expect(find.text('Remove the saved provider details?'), findsOneWidget);
    await press(tester, button('Remove details'));
    expect(removed, 1);
    expect(button('Remove saved details'), findsNothing);
  });

  testWidgets('the hourly limit must be 1 to 1000', (tester) async {
    await open(tester);
    await fillResend(tester);
    await type(tester, 'Most emails in an hour', '0');
    expect(textHas('Enter a whole number from 1 to 1000'), findsOneWidget);
    expect(textHas('1 problem'), findsWidgets);
  });

  testWidgets('an admin sees the saved sender, cannot change it, and can '
      'test it as saved', (tester) async {
    Json? tested;
    await open(
      tester,
      email: admin,
      state: emailJson(custom: true, saved: savedCustom),
      handlers: {
        'email.test': (p) {
          tested = p;
          return passed(p);
        },
      },
    );
    expect(
      textHas('Only the owner can change who sends emails'),
      findsOneWidget,
    );
    expect(field('Password'), findsNothing);
    await press(tester, button('Send test email'));
    expect(tested!.containsKey('details'), isFalse);
    expect(find.text('Test email sent'), findsOneWidget);
  });

  testWidgets('a viewer can only look', (tester) async {
    await open(
      tester,
      email: viewer,
      state: emailJson(custom: true, saved: savedCustom),
    );
    expect(button('Send test email'), findsNothing);
    expect(button('Remove saved details'), findsNothing);
  });

  for (final size in sizes) {
    for (final dark in [false, true]) {
      testWidgets('fits at ${size.width.toInt()} wide, '
          '${dark ? 'dark' : 'light'}', (tester) async {
        final s = await open(
          tester,
          size: size,
          handlers: {
            'email.test': (p) => {
              'ok': false,
              'kind': 'sender',
              'at': DateTime.now().toUtc().toIso8601String(),
              'receipt': null,
            },
          },
        );
        if (dark) await goDark(tester, s.console);
        await fillResend(tester);
        await press(tester, button('Send test email'));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
