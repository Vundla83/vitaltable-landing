import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/users/users_page.dart';

import '../../helpers/pump.dart';
import 'support.dart';

const _liam = 'liam.okeke@example.com'; // free, 2 left, 3 plans, one grant
const _sofia = 'sofia.marino@example.com'; // Pro through the App Store

Future<Console> _detail(
  WidgetTester tester,
  int user, {
  String email = owner,
  Map<String, Object? Function(Map<String, Object?>)> handlers = const {},
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: '/users/${uid(user)}',
  handlers: handlers,
  size: size,
);

Map<String, Object?> _user({Object? isPro = false, int plans = 0}) => {
  'id': 'u1',
  'email': 'jo.bloggs@example.com',
  'joined_at': '2026-11-20T10:00:00Z',
  'is_pro': isPro,
  'free_left': 1,
  'plans': plans,
  'last_active_at': '2026-11-21T10:00:00Z',
  'signs_in_with': 'email',
  'store': null,
  'renews_at': null,
  'grants': [],
  'plan_list': [],
  'start_free': 3,
};

Finder _rich(String text) => find.textContaining(text, findRichText: true);

/// The dialog's confirm button (the page has one with the same label).
Finder _confirm(String label) => button(label).last;

bool _confirmEnabled(WidgetTester tester, String label) =>
    tester.widget<AcButton>(_confirm(label)).onPressed != null;

Future<void> _openGrant(WidgetTester tester) async {
  await tap(tester, button('Give free plans'));
  expect(find.text('How many'), findsOneWidget);
}

Future<void> _openDelete(WidgetTester tester) async {
  await tap(tester, button('Delete account'));
  expect(find.text('Delete this account for good?'), findsOneWidget);
}

void main() {
  group('the page', () {
    testWidgets('shows a free user as the mockup does', (tester) async {
      final c = await _detail(tester, 1);
      expectLast(c, 'users.get', {'id': uid(1)});
      expect(find.text(_liam), findsOneWidget);
      expect(find.text('All users'), findsOneWidget);
      expect(find.textContaining('Joined '), findsOneWidget);
      expect(find.textContaining('. Last active '), findsOneWidget);

      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Joined'), findsOneWidget);
      expect(find.text('Last active'), findsOneWidget);
      expect(find.text('Signs in with'), findsOneWidget);
      expect(find.text('Apple'), findsOneWidget);
      expect(find.text('User ID'), findsOneWidget);
      expect(find.text(uid(1)), findsOneWidget);

      expect(find.text('Membership and free plans'), findsOneWidget);
      expect(find.text('Free'), findsNWidgets(2)); // the pill and the heading
      expect(
        find.text(
          "Not subscribed. Pro status comes from RevenueCat and can't be "
          'changed here.',
        ),
        findsOneWidget,
      );
      expect(find.text('2 free plans left'), findsOneWidget);
      expect(
        find.text('New users start with 3. They have created 3.'),
        findsOneWidget,
      );
      expect(enabled(tester, 'Give free plans'), isTrue);
      expect(find.text('2 free plans given by Tomás Rivera'), findsOneWidget);
      expect(
        find.textContaining('. Reason: Plan failed twice'),
        findsOneWidget,
      );

      expect(find.text('Plans (3)'), findsOneWidget);
      expect(find.text('7-day plan 3'), findsOneWidget);
      expect(find.text('7-day plan 1'), findsOneWidget);
      expect(
        find.text('You can see that a plan exists, not what is in it.'),
        findsOneWidget,
      );
      // Titles and dates only: nothing about what is in a plan.
      expect(find.text('Diet'), findsNothing);
      expect(find.text('For'), findsNothing);

      expect(find.text('Delete this account'), findsOneWidget);
      expect(
        find.text(
          'Only when the person has asked. Removes their login, profile '
          'and saved plans for good. It does not cancel a subscription.',
        ),
        findsOneWidget,
      );
      expect(enabled(tester, 'Delete account'), isTrue);
    });

    testWidgets('shows a Pro member with store and renewal date', (
      tester,
    ) async {
      await _detail(tester, 2);
      expect(find.text(_sofia), findsOneWidget);
      expect(find.text('Pro'), findsOneWidget);
      expect(find.text('Pro member'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(
            r'^Subscribed through the App Store\. Renews \d{1,2} \w{3} '
            r'\d{4}\. From RevenueCat\.$',
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Unlimited plans'), findsOneWidget);
      expect(find.text("Pro members don't use free plans."), findsOneWidget);
      expect(button('Give free plans'), findsNothing);
      expect(find.text('Plans (9)'), findsOneWidget);
      expect(
        find.text(
          'Showing the newest 6 of 9. You can see that a plan exists, not '
          'what is in it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a Google Play subscriber who signs in with email', (
      tester,
    ) async {
      await _detail(tester, 5);
      expect(
        find.textContaining('Subscribed through Google Play. Renews '),
        findsOneWidget,
      );
      expect(find.text('Email and password'), findsOneWidget);
    });

    testWidgets('someone with no plans yet', (tester) async {
      await _detail(tester, 4);
      expect(find.text('Plans (0)'), findsOneWidget);
      expect(
        find.text("This person hasn't created a plan yet."),
        findsOneWidget,
      );
      expect(find.text('3 free plans left'), findsOneWidget);
    });

    testWidgets('membership is not available without subscription data', (
      tester,
    ) async {
      await _detail(
        tester,
        1,
        handlers: {'users.get': (p) => _user(isPro: null)},
      );
      expect(find.text('Not available'), findsNWidgets(2));
      expect(
        find.text("${MembershipPill.unavailableWhy} It can't be changed here."),
        findsOneWidget,
      );
      expect(find.text('1 free plan left'), findsOneWidget);
      expect(enabled(tester, 'Give free plans'), isTrue);
      await _openDelete(tester);
      expect(
        find.textContaining("We can't tell here whether this person is"),
        findsOneWidget,
      );
    });

    testWidgets('shows the loading state until the answer arrives', (
      tester,
    ) async {
      final gate = Completer<void>();
      await _detail(
        tester,
        1,
        handlers: {
          'users.get': (p) async {
            await gate.future;
            return _user();
          },
        },
      );
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.text('All users'), findsOneWidget);
      gate.complete();
      await settle(tester);
      expect(find.text('jo.bloggs@example.com'), findsOneWidget);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      final c = await _detail(
        tester,
        1,
        handlers: {'users.get': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      c.api.handlers['users.get'] = (p) => _user();
      await tap(tester, button('Try again'));
      expect(find.text('jo.bloggs@example.com'), findsOneWidget);
    });

    testWidgets('an account that is gone says so, with ways back', (
      tester,
    ) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs(owner),
        at: '/users/usr_gone',
      );
      expect(find.text('This account no longer exists'), findsOneWidget);
      expect(
        find.text(
          'It has been deleted, either by the person in the app or by an '
          'admin at their request. Deletions made in this console are in '
          'the activity log, without the email address.',
        ),
        findsOneWidget,
      );
      expect(find.text('All users'), findsOneWidget);
      await tap(tester, button('Open the activity log'));
      expect(c.path, '/activity');
      c.router.go('/users/usr_gone');
      await settle(tester);
      await tap(tester, button('Back to all users'));
      expect(c.path, '/users');
    });

    testWidgets('a session that is no longer good enough is rechecked', (
      tester,
    ) async {
      final c = await _detail(
        tester,
        1,
        handlers: {
          'users.get': (p) =>
              throw const ApiFailure('unauthenticated', 'Sign in first.'),
        },
      );
      expect(c.auth.signedIn, isFalse);
    });

    testWidgets('Copy copies the user ID', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _detail(tester, 1);
      await tap(tester, find.widgetWithText(AcLink, 'Copy'));
      expect(copied, uid(1));
      expect(find.text('User ID copied.'), findsOneWidget);
    });

    testWidgets('"All users" goes to the list', (tester) async {
      final c = await _detail(tester, 1);
      await tap(tester, find.text('All users'));
      expect(location(c), '/users');
    });
  });

  group('give free plans', () {
    testWidgets('says who it is for', (tester) async {
      await _detail(tester, 1);
      await _openGrant(tester);
      expect(_rich('For $_liam, who has 2 free plans left.'), findsOneWidget);
      expect(find.text('plans, from 1 to 10'), findsOneWidget);
      expect(
        find.text(
          'Saved in the activity log so the team knows why. For example: '
          'plan failed twice.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<EditableText>(field('How many')).controller.text,
        '1',
      );
    });

    testWidgets('the amount must be digits only, from 1 to 10', (tester) async {
      final c = await _detail(tester, 1);
      await _openGrant(tester);
      await type(tester, 'Reason', 'Plan failed twice');
      for (final bad in ['3abc', '3a', 'x', '', '0', '11', '-1', '2.']) {
        await type(tester, 'How many', bad);
        await tap(tester, _confirm('Give free plans'));
        expect(
          find.text('Enter a whole number from 1 to 10, using digits only.'),
          findsOneWidget,
          reason: '"$bad"',
        );
      }
      expect(c.api.count('users.grant'), 0);
      expect(find.text('How many'), findsOneWidget);
    });

    testWidgets('a reason of at least 3 characters is required', (
      tester,
    ) async {
      final c = await _detail(tester, 1);
      await _openGrant(tester);
      for (final bad in ['', '  ', 'ab', ' ab ']) {
        await type(tester, 'Reason', bad);
        await tap(tester, _confirm('Give free plans'));
        expect(find.text('Add a short reason.'), findsOneWidget);
      }
      expect(c.api.count('users.grant'), 0);
    });

    testWidgets('success updates the page and says so', (tester) async {
      final c = await _detail(tester, 1);
      await _openGrant(tester);
      await type(tester, 'How many', '3');
      await type(tester, 'Reason', '  Support request 88 ');
      await tap(tester, _confirm('Give free plans'));
      expectLast(c, 'users.grant', {
        'id': uid(1),
        'amount': 3,
        'reason': 'Support request 88',
      });
      expect(find.text('How many'), findsNothing);
      expect(find.text('3 free plans given. They now have 5.'), findsOneWidget);
      expect(find.text('5 free plans left'), findsOneWidget);
      expect(find.text('3 free plans given by Maya Lindqvist'), findsOneWidget);
      expect(
        find.textContaining('. Reason: Support request 88'),
        findsOneWidget,
      );
    });

    testWidgets('one plan is worded in the singular', (tester) async {
      await _detail(tester, 3);
      await _openGrant(tester);
      await type(tester, 'Reason', 'Goodwill');
      await tap(tester, _confirm('Give free plans'));
      expect(find.text('1 free plan given. They now have 1.'), findsOneWidget);
      expect(find.text('1 free plan left'), findsOneWidget);
    });

    testWidgets('a failure keeps the dialog open and can be retried', (
      tester,
    ) async {
      final c = await _detail(tester, 1);
      final good = c.api.handlers['users.grant']!;
      c.api.handlers['users.grant'] = (p) => throw const ApiFailure.notSent();
      await _openGrant(tester);
      await type(tester, 'How many', '4');
      await type(tester, 'Reason', 'Plan failed twice');
      await tap(tester, _confirm('Give free plans'));
      expect(
        find.text("We couldn't give the free plans.$nothingChanged"),
        findsOneWidget,
      );
      expect(
        tester.widget<EditableText>(field('Reason')).controller.text,
        'Plan failed twice',
      );
      expect(find.text('2 free plans left'), findsOneWidget);
      c.api.handlers['users.grant'] = good;
      await tap(tester, button('Try again'));
      expect(c.api.count('users.grant'), 2);
      expect(find.text('How many'), findsNothing);
      expect(find.text('6 free plans left'), findsOneWidget);
    });

    testWidgets("the server's own refusal is shown as it is", (tester) async {
      final c = await _detail(tester, 1);
      c.api.handlers['users.grant'] = (p) => throw const ApiFailure(
        'invalid',
        'Give 1 to 10 plans, with a reason.',
      );
      await _openGrant(tester);
      await type(tester, 'Reason', 'Plan failed twice');
      await tap(tester, _confirm('Give free plans'));
      expect(find.text('Give 1 to 10 plans, with a reason.'), findsOneWidget);
      expect(find.text('How many'), findsOneWidget);
    });

    testWidgets('Cancel changes nothing', (tester) async {
      final c = await _detail(tester, 1);
      await _openGrant(tester);
      await tap(tester, button('Cancel'));
      expect(find.text('How many'), findsNothing);
      expect(c.api.count('users.grant'), 0);
    });
  });

  group('delete account', () {
    testWidgets('says what is removed and warns about the subscription', (
      tester,
    ) async {
      await _detail(tester, 1);
      await _openDelete(tester);
      expect(
        _rich("This removes $_liam completely. It can't be undone."),
        findsOneWidget,
      );
      expect(find.text('Their login'), findsOneWidget);
      expect(find.text('Their profile and preferences'), findsOneWidget);
      expect(find.text('All 3 saved plans and shopping lists'), findsOneWidget);
      expect(
        _rich(
          'Deleting an account does not cancel a store subscription. This '
          'person is not subscribed.',
        ),
        findsOneWidget,
      );
      expect(button('Keep account'), findsOneWidget);
    });

    testWidgets('the warning is stronger for a Pro member', (tester) async {
      await _detail(tester, 2);
      await _openDelete(tester);
      expect(
        _rich(
          'This person has an active Pro subscription. Deleting the account '
          'does not cancel it. They must cancel in the App Store or Google '
          'Play, or they will keep being charged.',
        ),
        findsOneWidget,
      );
      expect(find.text('All 9 saved plans and shopping lists'), findsOneWidget);
    });

    testWidgets('someone with no plans', (tester) async {
      await _detail(tester, 4);
      await _openDelete(tester);
      expect(find.text('Any saved plans and shopping lists'), findsOneWidget);
    });

    testWidgets('the button unlocks only when the email matches', (
      tester,
    ) async {
      final c = await _detail(tester, 1);
      await _openDelete(tester);
      const ok = 'Delete account for good';
      const label = 'Type the email address to confirm';
      expect(_confirmEnabled(tester, ok), isFalse);
      await type(tester, label, 'liam.okeke@example.co');
      expect(_confirmEnabled(tester, ok), isFalse);
      await type(tester, label, 'someone.else@example.com');
      expect(_confirmEnabled(tester, ok), isFalse);
      await tester.tap(_confirm(ok), warnIfMissed: false);
      await settle(tester);
      expect(c.api.count('users.delete'), 0);
      await type(tester, label, '  Liam.Okeke@Example.COM ');
      expect(_confirmEnabled(tester, ok), isTrue);
    });

    testWidgets('a reason is required', (tester) async {
      final c = await _detail(tester, 1);
      await _openDelete(tester);
      await type(tester, 'Type the email address to confirm', _liam);
      await tap(tester, _confirm('Delete account for good'));
      expect(
        find.text('Add a short reason for the activity log.'),
        findsOneWidget,
      );
      await type(tester, 'Why are you deleting it?', 'no');
      await tap(tester, _confirm('Delete account for good'));
      expect(
        find.text('Add a short reason for the activity log.'),
        findsOneWidget,
      );
      expect(c.api.count('users.delete'), 0);
    });

    testWidgets('success returns to the list and says so', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs(admin),
        at: '/users?filter=free',
      );
      await tap(tester, find.widgetWithText(AcLink, _liam));
      await _openDelete(tester);
      await type(tester, 'Why are you deleting it?', 'support request 4127');
      await type(
        tester,
        'Type the email address to confirm',
        'LIAM.okeke@example.com',
      );
      await tap(tester, _confirm('Delete account for good'));
      expect(c.api.count('users.delete'), 1);
      expectLast(c, 'users.delete', {
        'id': uid(1),
        'email_confirm': 'LIAM.okeke@example.com',
        'reason': 'support request 4127',
      });
      expect(location(c), '/users?filter=free');
      expect(find.text('Account deleted.'), findsOneWidget);
      expect(find.text(_liam), findsNothing);
      expect(find.text('Showing 1 to 8 of 8 matching'), findsOneWidget);
    });

    testWidgets('a failure keeps the dialog open and can be retried', (
      tester,
    ) async {
      final c = await _detail(tester, 1);
      final good = c.api.handlers['users.delete']!;
      c.api.handlers['users.delete'] = (p) =>
          throw const ApiFailure('server', 'Something went wrong.');
      await _openDelete(tester);
      await type(tester, 'Why are you deleting it?', 'support request 4127');
      await type(tester, 'Type the email address to confirm', _liam);
      await tap(tester, _confirm('Delete account for good'));
      expect(find.text('Something went wrong.'), findsOneWidget);
      expect(c.path, '/users/${uid(1)}');
      expect(
        tester
            .widget<EditableText>(field('Why are you deleting it?'))
            .controller
            .text,
        'support request 4127',
      );
      c.api.handlers['users.delete'] = good;
      await tap(tester, button('Try again'));
      expect(c.path, '/users');
      expect(find.text('Account deleted.'), findsOneWidget);
    });

    testWidgets('a delete that was only partly done: the server\'s words, '
        'and Reload instead of a blind retry', (tester) async {
      final c = await _detail(tester, 1);
      c.api.handlers['users.delete'] = (p) => throw const ApiFailure(
        'server',
        'The login was deleted, but some of the account\'s data is still '
            'there. Reload and delete it again to finish.',
        {'partial': true},
      );
      await _openDelete(tester);
      await type(tester, 'Why are you deleting it?', 'support request 4127');
      await type(tester, 'Type the email address to confirm', _liam);
      await tap(tester, _confirm('Delete account for good'));
      expect(
        find.textContaining('The login was deleted, but some of'),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing was changed'), findsNothing);
      expect(button('Try again'), findsNothing);
      expect(c.api.count('users.delete'), 1);

      final loads = c.api.count('users.get');
      await tap(tester, button('Reload'));
      expect(find.text('Delete this account for good?'), findsNothing);
      expect(c.api.count('users.get'), loads + 1);
      expect(c.api.count('users.delete'), 1);
    });

    testWidgets('an account deleted meanwhile says so', (tester) async {
      final c = await _detail(tester, 1);
      c.api.handlers['users.delete'] = (p) =>
          throw const ApiFailure('not_found', 'This account no longer exists.');
      await _openDelete(tester);
      await type(tester, 'Why are you deleting it?', 'support request 4127');
      await type(tester, 'Type the email address to confirm', _liam);
      await tap(tester, _confirm('Delete account for good'));
      expect(
        find.text('This account no longer exists. Nothing was changed.'),
        findsOneWidget,
      );
    });

    testWidgets('Keep account changes nothing', (tester) async {
      final c = await _detail(tester, 1);
      await _openDelete(tester);
      await tap(tester, button('Keep account'));
      expect(find.text('Delete this account for good?'), findsNothing);
      expect(c.api.count('users.delete'), 0);
      expect(c.path, '/users/${uid(1)}');
    });
  });

  group('viewer', () {
    testWidgets('sees the controls disabled, with the reason', (tester) async {
      final c = await _detail(tester, 1, email: viewer);
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      expect(enabled(tester, 'Give free plans'), isFalse);
      expect(enabled(tester, 'Delete account'), isFalse);
      expect(find.byTooltip('You have view-only access'), findsNWidgets(2));
      for (final b in tester.widgetList<AcButton>(find.byType(AcButton))) {
        await tester.tap(button(b.label), warnIfMissed: false);
        await settle(tester);
      }
      await tap(tester, find.widgetWithText(AcLink, 'Copy'));
      expect(find.text('How many'), findsNothing);
      expect(find.text('Delete this account for good?'), findsNothing);
      expect(writes(c), 0);
    });

    testWidgets('an admin can use them', (tester) async {
      await _detail(tester, 1, email: admin);
      expect(enabled(tester, 'Give free plans'), isTrue);
      expect(enabled(tester, 'Delete account'), isTrue);
    });
  });

  group('layout', () {
    for (final size in sizes) {
      for (final dark in [false, true]) {
        final name = '${size.width.toInt()} wide, ${dark ? 'dark' : 'light'}';
        testWidgets('fits $name', (tester) async {
          // The longest email in the demo data, then a Pro member.
          final c = await _detail(tester, 14, size: size);
          if (dark) await goDark(tester, c);
          expect(find.text('Delete this account'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _openGrant(tester);
          expect(tester.takeException(), isNull);
          await tap(tester, button('Cancel'));
          await _openDelete(tester);
          expect(tester.takeException(), isNull);
          await tap(tester, button('Keep account'));
          c.router.go('/users/${uid(1)}');
          await settle(tester);
          expect(find.text('Plans (3)'), findsOneWidget);
          expect(tester.takeException(), isNull);
          c.router.go('/users/usr_gone');
          await settle(tester);
          expect(find.text('This account no longer exists'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
