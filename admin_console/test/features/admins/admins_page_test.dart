import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/admins/admins_page.dart';
import 'package:vt_admin/features/admins/admins_widgets.dart';

import '../../helpers/pump.dart';

const _nothingChanged =
    " Nothing was changed. You're offline. Reconnect and try again.";

/// The server's words when an address already has an app account.
const _taken =
    'That email address already has a VitalTable app account. Console '
    'accounts are kept separate, so use a different address (a +admin '
    'variant of the same mailbox works).';

const _dana = 'dana.okafor@example.com';
const _tomas = 'tomas.rivera@example.com';
const _priya = 'priya.nair@example.com';
const _elin = 'elin.brandt@example.com';
const _sam = 'sam.whitfield@example.com';
const _ravi = 'ravi.menon@example.com';

Future<Console> _admins(
  WidgetTester tester, {
  String email = 'maya@example.com',
  Map<String, FakeHandler> handlers = const {},
  String at = '/admins',
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: at,
  handlers: handlers,
  size: size,
);

Finder _key(String k) => find.byKey(ValueKey(k));

Json _row(
  String name,
  String email,
  String role, {
  String status = 'active',
  String twoStep = 'on',
  String? seen,
  String? invited,
  String? accepted,
  bool isMe = false,
}) => {
  'user_id': 'u-$email',
  'email': email,
  'name': name,
  'role': role,
  'status': status,
  'two_step': twoStep,
  'last_sign_in_at': seen,
  'invited_at': invited,
  'accepted_at': accepted,
  'is_me': isMe,
};

AdminRole _shownRole(WidgetTester tester, String email) =>
    tester.widget<AdminSelect<AdminRole>>(_key('role:$email')).value;

Future<void> _pickRole(WidgetTester tester, String email, String role) async {
  await tap(tester, _key('role:$email'));
  await tap(tester, find.text(role).last);
}

Set<String> _actions(Console c) => {for (final x in c.api.calls) x.action};

void main() {
  group('dates', () {
    final now = DateTime(2026, 11, 23, 19);
    test('a sign-in today', () {
      expect(adminSeen(DateTime(2026, 11, 23, 9, 5), now: now), 'Today, 09:05');
    });
    test('a sign-in on another day', () {
      expect(
        adminSeen(DateTime(2026, 11, 19, 11, 2), now: now),
        '19 Nov 2026, 11:02',
      );
    });
    test('a day', () {
      expect(adminDay(DateTime(2026, 11, 9, 23), now: now), '9 Nov 2026');
      expect(adminDay(DateTime(2026, 11, 23, 1), now: now), 'today');
    });
  });

  group('the list', () {
    testWidgets('shows everyone, their role, two-step and what can be done', (
      tester,
    ) async {
      final c = await _admins(tester);
      expect(find.text('Admins'), findsWidgets);
      expect(
        find.text('Who can sign in to this console, and what they can do.'),
        findsOneWidget,
      );
      expect(c.api.count('admins.list'), 1);

      expect(find.text('Maya Lindqvist (you)'), findsOneWidget);
      expect(find.text('maya@example.com'), findsOneWidget);
      expect(find.text('Dana Okafor'), findsOneWidget);
      expect(find.text('Invite sent'), findsOneWidget);
      expect(find.text(_sam), findsOneWidget);
      expect(find.text('Invite expired'), findsOneWidget);
      expect(find.text(_ravi), findsOneWidget);

      // The owner's role is a pill; everyone else's is a select.
      expect(find.widgetWithText(AcPill, 'Owner'), findsOneWidget);
      expect(find.byType(AdminSelect<AdminRole>), findsNWidgets(6));
      expect(_key('role:maya@example.com'), findsNothing);
      expect(_shownRole(tester, _dana), AdminRole.admin);
      expect(_shownRole(tester, _priya), AdminRole.viewer);

      expect(find.widgetWithText(AcPill, 'On'), findsNWidgets(4));
      expect(find.widgetWithText(AcPill, 'Set-up pending'), findsOneWidget);
      expect(find.text('Not set up yet'), findsNWidgets(2));

      expect(find.text('Never signed in'), findsOneWidget);
      expect(find.textContaining('Accepted the invite '), findsOneWidget);
      expect(find.textContaining('Invited '), findsOneWidget);
      expect(find.textContaining('Expired, sent '), findsOneWidget);

      expect(find.text("The owner can't be removed"), findsOneWidget);
      expect(_key('remove:maya@example.com'), findsNothing);
      for (final e in [_dana, _tomas, _priya]) {
        expect(_key('reset:$e'), findsOneWidget, reason: e);
        expect(tester.widget<AcButton>(_key('remove:$e')).label, 'Remove');
      }
      // Nothing to reset until set-up is finished.
      expect(_key('reset:$_elin'), findsNothing);
      expect(tester.widget<AcButton>(_key('resend:$_sam')).label, 'Send again');
      expect(
        tester.widget<AcButton>(_key('resend:$_ravi')).label,
        'Send a new invite',
      );
      for (final e in [_sam, _ravi]) {
        expect(
          tester.widget<AcButton>(_key('remove:$e')).label,
          'Cancel invite',
        );
      }
      expect(enabled(tester, 'Invite an admin'), isTrue);
      expect(find.text(AdminsPage.ownerOnlyBanner), findsNothing);
      expect(find.text(AcPage.viewOnlyText), findsNothing);
    });

    testWidgets('writes times and days the way the mockup does', (
      tester,
    ) async {
      const seen = '2026-11-19T11:02:00Z';
      const accepted = '2026-11-18T09:00:00Z';
      const invited = '2026-11-09T09:00:00Z';
      await _admins(
        tester,
        handlers: {
          'admins.list': (p) => [
            _row(
              'Maya Lindqvist',
              'maya@example.com',
              'owner',
              seen: DateTime.now().toUtc().toIso8601String(),
              isMe: true,
            ),
            _row('Priya Nair', _priya, 'viewer', seen: seen),
            _row(
              'Elin Brandt',
              _elin,
              'viewer',
              twoStep: 'pending',
              accepted: accepted,
            ),
            _row('Kit', 'kit@example.com', 'viewer', twoStep: 'pending'),
            _row('', _ravi, 'admin', status: 'expired', invited: invited),
            _row('', _sam, 'viewer', status: 'invited', invited: invited),
          ],
        },
      );
      expect(find.text(adminSeen(DateTime.parse(seen))), findsOneWidget);
      expect(
        find.text('Accepted the invite ${adminDay(DateTime.parse(accepted))}'),
        findsOneWidget,
      );
      expect(find.text('Accepted the invite recently'), findsOneWidget);
      final day = adminDay(DateTime.parse(invited));
      expect(find.text('Expired, sent $day'), findsOneWidget);
      expect(find.text('Invited $day'), findsOneWidget);
      expect(find.text('Never signed in'), findsNWidgets(2));
      expect(find.textContaining('Today, '), findsOneWidget);
    });

    testWidgets('explains the roles, including two-step for everyone', (
      tester,
    ) async {
      await _admins(tester);
      expect(find.text('What each role can do'), findsOneWidget);
      expect(find.text('There is always exactly one owner.'), findsOneWidget);
      for (final (what, _, _, _) in RoleMatrix.rows) {
        expect(find.text(what), findsOneWidget);
      }
      expect(RoleMatrix.rows.map((r) => r.$1), [
        'See numbers, users and the activity log',
        'Change app settings',
        'Switch AI provider and replace keys',
        'Give free plans and delete accounts',
        'Invite, remove and change admins',
      ]);
      Finder marks(String label) => find.descendant(
        of: find.byType(RoleMatrix),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == label,
        ),
      );
      expect(marks('Yes'), findsNWidgets(10));
      expect(marks('No'), findsNWidgets(5));
      expect(
        find.text(
          'Everyone, in every role, signs in with two steps: a password, '
          'then a code from an authenticator app. Nobody, in any role, can '
          'see a saved API key. If an admin loses their phone and recovery '
          'codes, the owner can reset their two-step sign-in. Nobody can '
          "reset the owner's.",
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows a loading state until the list arrives', (tester) async {
      final gate = Completer<void>();
      final c = await _admins(
        tester,
        handlers: {
          'admins.list': (p) async {
            await gate.future;
            return [
              _row('Maya Lindqvist', 'maya@example.com', 'owner', isMe: true),
            ];
          },
        },
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Loading',
        ),
        findsOneWidget,
      );
      expect(find.text('What each role can do'), findsNothing);
      expect(enabled(tester, 'Invite an admin'), isFalse);
      gate.complete();
      await settle(tester);
      expect(find.text('Maya Lindqvist (you)'), findsOneWidget);
      expect(enabled(tester, 'Invite an admin'), isTrue);
      expect(c.api.count('admins.list'), 1);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      var fail = true;
      final c = await _admins(
        tester,
        handlers: {
          'admins.list': (p) => fail
              ? throw const ApiFailure.notSent()
              : [
                  _row(
                    'Maya Lindqvist',
                    'maya@example.com',
                    'owner',
                    isMe: true,
                  ),
                ],
        },
      );
      expect(find.text(AcPageState.errorTitle), findsOneWidget);
      expect(find.text('Maya Lindqvist (you)'), findsNothing);

      fail = false;
      await tap(tester, button('Try again'));
      expect(find.text(AcPageState.errorTitle), findsNothing);
      expect(find.text('Maya Lindqvist (you)'), findsOneWidget);
      expect(c.api.count('admins.list'), 2);
    });

    testWidgets('a session the server no longer accepts is checked again', (
      tester,
    ) async {
      final c = await _admins(
        tester,
        handlers: {
          'admins.list': (p) =>
              throw const ApiFailure('mfa_required', 'Finish two-step.'),
        },
      );
      expect(find.text(AcPageState.errorTitle), findsOneWidget);
      expect(c.auth.calls, contains('refresh'));
      expect(c.api.count('me.get'), 2);
    });
  });

  group('an Admin', () {
    testWidgets('sees who is here, and that only the owner can change it', (
      tester,
    ) async {
      final c = await _admins(tester, email: _dana);
      expect(find.text(AdminsPage.ownerOnlyBanner), findsOneWidget);
      expect(find.text('Dana Okafor (you)'), findsOneWidget);
      expect(find.byType(AdminSelect<AdminRole>), findsNothing);
      expect(find.widgetWithText(AcPill, 'Admin'), findsNWidgets(3));
      expect(find.text('Transfer ownership'), findsNothing);

      final buttons = find.descendant(
        of: find.byType(AdminsPage),
        matching: find.byType(AcButton),
      );
      expect(buttons, findsNWidgets(1 + 3 * 2 + 1 + 2 * 2));
      for (final b in tester.widgetList<AcButton>(buttons)) {
        expect(b.onPressed, isNull, reason: b.label);
        expect(b.disabledReason, AdminsPage.ownerOnly, reason: b.label);
      }
      for (var i = 0; i < 12; i++) {
        await tester.ensureVisible(buttons.at(i));
        await tester.tap(buttons.at(i), warnIfMissed: false);
        await settle(tester);
      }
      expect(_actions(c), {'me.get', 'admins.list'});
    });

    testWidgets('is not offered the transfer dialog by its address', (
      tester,
    ) async {
      await _admins(tester, email: _dana, at: '/admins?transfer=1');
      expect(find.text('Dana Okafor (you)'), findsOneWidget);
      expect(find.text('Transfer ownership'), findsNothing);
    });
  });

  group('invite', () {
    Future<Console> open(
      WidgetTester tester, {
      Map<String, FakeHandler> handlers = const {},
    }) async {
      final c = await _admins(tester, handlers: handlers);
      await tap(tester, button('Invite an admin'));
      expect(find.text('Send invite'), findsOneWidget);
      return c;
    }

    testWidgets('says how long the link lasts and which address to use', (
      tester,
    ) async {
      await open(tester);
      expect(
        find.text(
          'They get an email with a link to set a password. The link works '
          'for 24 hours.',
        ),
        findsOneWidget,
      );
      expect(find.text(AdminsPage.emailHint), findsOneWidget);
      expect(AdminsPage.emailHint, contains('+admin'));
      expect(
        find.text('Can see everything, change nothing. A safe place to start.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Can change settings, switch AI provider, replace keys, give free '
          'plans and delete accounts.',
        ),
        findsOneWidget,
      );
      // Viewer is chosen to begin with.
      expect(
        tester.widget<AdminRoleOption>(_key('invite-role-viewer')).selected,
        isTrue,
      );
      expect(
        tester.widget<AdminRoleOption>(_key('invite-role-admin')).selected,
        isFalse,
      );
    });

    testWidgets('needs a full email address that is not already here', (
      tester,
    ) async {
      final c = await open(tester);
      await tap(tester, button('Send invite'));
      expect(find.text('Enter a full email address.'), findsOneWidget);
      await type(tester, 'Email address', 'kit@example');
      await tap(tester, button('Send invite'));
      expect(find.text('Enter a full email address.'), findsOneWidget);
      await type(tester, 'Email address', ' Dana.Okafor@example.com ');
      await tap(tester, button('Send invite'));
      expect(
        find.text('That person is already an admin or has been invited.'),
        findsOneWidget,
      );
      expect(c.api.count('admins.invite'), 0);
    });

    testWidgets('sends the invite as a Viewer unless Admin is chosen', (
      tester,
    ) async {
      final c = await open(tester);
      await type(tester, 'Email address', ' Kit.Moreau@example.com ');
      await tap(tester, button('Send invite'));
      expect(c.api.calls.last.action, 'admins.invite');
      expect(c.api.calls.last.params, {
        'email': 'kit.moreau@example.com',
        'role': 'viewer',
      });
      expect(find.text('Send invite'), findsNothing);
      expect(
        find.text('Invite sent to kit.moreau@example.com.'),
        findsOneWidget,
      );
      expect(find.text('kit.moreau@example.com'), findsOneWidget);
      expect(find.text('Invite sent'), findsNWidgets(2));

      await tap(tester, button('Invite an admin'));
      await type(tester, 'Email address', 'lee@example.com');
      await tap(tester, _key('invite-role-admin'));
      await tap(tester, button('Send invite'));
      expect(c.api.calls.last.params, {
        'email': 'lee@example.com',
        'role': 'admin',
      });
      expect(_shownRole(tester, 'lee@example.com'), AdminRole.admin);
    });

    testWidgets('an address with an app account: the server says why', (
      tester,
    ) async {
      final c = await open(
        tester,
        handlers: {
          'admins.invite': (p) => throw const ApiFailure('conflict', _taken),
        },
      );
      await type(tester, 'Email address', 'kit@example.com');
      await tap(tester, button('Send invite'));
      expect(find.text(_taken), findsOneWidget);
      // Not a connection problem, so no "Try again".
      expect(button('Send invite'), findsOneWidget);
      expect(
        tester.widget<EditableText>(field('Email address')).controller.text,
        'kit@example.com',
      );
      expect(c.api.count('admins.invite'), 1);
    });

    testWidgets('a failed invite keeps the dialog and can be tried again', (
      tester,
    ) async {
      final c = await open(tester);
      final real = c.api.handlers['admins.invite']!;
      c.api.handlers['admins.invite'] = (p) => throw const ApiFailure.notSent();
      await type(tester, 'Email address', 'kit@example.com');
      await tap(tester, _key('invite-role-admin'));
      await tap(tester, button('Send invite'));
      expect(
        find.text("We couldn't send the invite.$_nothingChanged"),
        findsOneWidget,
      );
      expect(
        tester.widget<EditableText>(field('Email address')).controller.text,
        'kit@example.com',
      );
      expect(
        tester.widget<AdminRoleOption>(_key('invite-role-admin')).selected,
        isTrue,
      );

      c.api.handlers['admins.invite'] = real;
      await tap(tester, button('Try again'));
      expect(find.text('Invite sent to kit@example.com.'), findsOneWidget);
      expect(c.api.calls.last.params, {
        'email': 'kit@example.com',
        'role': 'admin',
      });
    });

    testWidgets('Cancel sends nothing', (tester) async {
      final c = await open(tester);
      await type(tester, 'Email address', 'kit@example.com');
      await tap(tester, button('Cancel'));
      expect(find.text('Send invite'), findsNothing);
      expect(c.api.count('admins.invite'), 0);
    });
  });

  group('pending and expired invites', () {
    testWidgets('Send again', (tester) async {
      final c = await _admins(tester);
      await tap(tester, _key('resend:$_sam'));
      final call = c.api.calls.singleWhere((x) => x.action == 'admins.resend');
      expect(call.params.keys, ['user_id']);
      expect(call.params['user_id'], isNotEmpty);
      expect(find.text('Invite sent again to $_sam.'), findsOneWidget);
      expect(c.api.count('admins.list'), 2);
    });

    testWidgets('an expired invite is replaced by a new 24-hour one', (
      tester,
    ) async {
      final c = await _admins(tester);
      expect(find.text('Invite expired'), findsOneWidget);
      await tap(tester, _key('resend:$_ravi'));
      expect(c.api.count('admins.resend'), 1);
      expect(
        find.text('New invite sent to $_ravi. The link works for 24 hours.'),
        findsOneWidget,
      );
      // The list is read again: it is a live invite now.
      expect(find.text('Invite expired'), findsNothing);
      expect(find.text('Invite sent'), findsNWidgets(2));
      expect(
        tester.widget<AcButton>(_key('resend:$_ravi')).label,
        'Send again',
      );
    });

    testWidgets('a failed send says so and can be tried again', (tester) async {
      final c = await _admins(tester);
      final real = c.api.handlers['admins.resend']!;
      c.api.handlers['admins.resend'] = (p) =>
          throw const ApiFailure('server', 'Boom.');
      await tap(tester, _key('resend:$_ravi'));
      expect(find.text('Boom.'), findsOneWidget);
      expect(find.text('Invite expired'), findsOneWidget);

      c.api.handlers['admins.resend'] = real;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.api.count('admins.resend'), 2);
      expect(find.text('Invite expired'), findsNothing);
    });

    testWidgets('an invite accepted meanwhile: the server says so', (
      tester,
    ) async {
      final c = await _admins(tester);
      c.api.handlers['admins.resend'] = (p) => throw const ApiFailure(
        'conflict',
        'sam.whitfield@example.com has already accepted their invite.',
      );
      await tap(tester, _key('resend:$_sam'));
      expect(
        find.text(
          'sam.whitfield@example.com has already accepted their invite.',
        ),
        findsOneWidget,
      );
      expect(c.api.count('admins.list'), 2);
    });

    testWidgets('Cancel invite asks first', (tester) async {
      final c = await _admins(tester);
      await tap(tester, _key('remove:$_sam'));
      expect(find.text('Cancel this invite?'), findsOneWidget);
      expect(
        find.text('The link sent to $_sam will stop working.'),
        findsOneWidget,
      );
      await tap(tester, button('Keep invite'));
      expect(c.api.count('admins.remove'), 0);
      expect(find.text(_sam), findsOneWidget);

      await tap(tester, _key('remove:$_sam'));
      await tap(tester, button('Cancel invite').last);
      expect(c.api.count('admins.remove'), 1);
      expect(find.text('Invite cancelled.'), findsOneWidget);
      expect(find.text(_sam), findsNothing);
    });

    testWidgets('a failed cancel keeps the invite and the dialog', (
      tester,
    ) async {
      final c = await _admins(tester);
      c.api.handlers['admins.remove'] = (p) => throw const ApiFailure.notSent();
      await tap(tester, _key('remove:$_ravi'));
      await tap(tester, button('Cancel invite').last);
      expect(
        find.text("We couldn't cancel the invite.$_nothingChanged"),
        findsOneWidget,
      );
      expect(enabled(tester, 'Try again'), isTrue);
      expect(find.text('Cancel this invite?'), findsOneWidget);
    });
  });

  group('changing a role', () {
    testWidgets('applies straight away and can be undone', (tester) async {
      final c = await _admins(tester);
      await _pickRole(tester, _dana, 'Viewer');
      final call = c.api.calls.last;
      expect(call.action, 'admins.setRole');
      expect(call.params['role'], 'viewer');
      expect(_shownRole(tester, _dana), AdminRole.viewer);
      expect(find.text('Dana Okafor is now a Viewer.'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(c.api.count('admins.setRole'), 2);
      expect(c.api.calls.last.params, {
        'user_id': call.params['user_id'],
        'role': 'admin',
      });
      expect(_shownRole(tester, _dana), AdminRole.admin);
      expect(find.text('Dana Okafor is now an Admin.'), findsOneWidget);
    });

    testWidgets('someone invited is named by their email', (tester) async {
      await _admins(tester);
      await _pickRole(tester, _sam, 'Admin');
      expect(find.text('$_sam is now an Admin.'), findsOneWidget);
    });

    testWidgets('choosing the same role sends nothing', (tester) async {
      final c = await _admins(tester);
      await _pickRole(tester, _dana, 'Admin');
      expect(c.api.count('admins.setRole'), 0);
    });

    testWidgets('a failed change puts the select back and offers Try again', (
      tester,
    ) async {
      final c = await _admins(tester);
      final real = c.api.handlers['admins.setRole']!;
      c.api.handlers['admins.setRole'] = (p) =>
          throw const ApiFailure.notSent();
      await _pickRole(tester, _priya, 'Admin');
      expect(
        find.text("We couldn't change Priya Nair's role.$_nothingChanged"),
        findsOneWidget,
      );
      expect(_shownRole(tester, _priya), AdminRole.viewer);

      c.api.handlers['admins.setRole'] = real;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(_shownRole(tester, _priya), AdminRole.admin);
      expect(find.text('Priya Nair is now an Admin.'), findsOneWidget);
    });

    testWidgets('the select waits while the change is on its way', (
      tester,
    ) async {
      final gate = Completer<void>();
      final c = await _admins(tester);
      final real = c.api.handlers['admins.setRole']!;
      c.api.handlers['admins.setRole'] = (p) async {
        await gate.future;
        return real(p);
      };
      await _pickRole(tester, _dana, 'Viewer');
      final select = tester.widget<AdminSelect<AdminRole>>(_key('role:$_dana'));
      expect(select.value, AdminRole.viewer);
      expect(select.onChanged, isNull);
      gate.complete();
      await settle(tester);
      expect(
        tester.widget<AdminSelect<AdminRole>>(_key('role:$_dana')).onChanged,
        isNotNull,
      );
    });
  });

  group('removing an admin', () {
    testWidgets('asks first, in the mockup\'s words', (tester) async {
      final c = await _admins(tester);
      await tap(tester, _key('remove:$_tomas'));
      expect(find.text('Remove Tomás Rivera as an admin?'), findsOneWidget);
      expect(
        find.text(
          'Tomás Rivera will be signed out of the console straight away and '
          "won't be able to sign back in.",
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          "Their own VitalTable app account, if they have one, isn't "
          'affected. What they changed stays in the activity log.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Keep admin'));
      expect(c.api.count('admins.remove'), 0);

      await tap(tester, _key('remove:$_tomas'));
      await tap(tester, button('Remove admin'));
      expect(c.api.count('admins.remove'), 1);
      expect(find.text('Tomás Rivera removed.'), findsOneWidget);
      expect(find.text(_tomas), findsNothing);
    });

    testWidgets('a failed removal keeps them and offers Try again', (
      tester,
    ) async {
      final c = await _admins(tester);
      final real = c.api.handlers['admins.remove']!;
      c.api.handlers['admins.remove'] = (p) =>
          throw const ApiFailure('server', 'Boom.');
      await tap(tester, _key('remove:$_tomas'));
      await tap(tester, button('Remove admin'));
      expect(find.text('Boom.'), findsOneWidget);
      expect(find.text(_tomas), findsOneWidget);
      c.api.handlers['admins.remove'] = real;
      await tap(tester, button('Try again'));
      expect(find.text('Tomás Rivera removed.'), findsOneWidget);
    });

    testWidgets('a removal that was only partly done: the server\'s words, '
        'and Reload instead of a blind retry', (tester) async {
      final c = await _admins(tester);
      c.api.handlers['admins.remove'] = (p) => throw const ApiFailure(
        'server',
        'Their access was removed, but their login could not be deleted.',
        {'partial': true},
      );
      await tap(tester, _key('remove:$_tomas'));
      await tap(tester, button('Remove admin'));
      expect(
        find.text(
          'Their access was removed, but their login could not be deleted.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing was changed'), findsNothing);
      expect(button('Try again'), findsNothing);

      final loads = c.api.count('admins.list');
      await tap(tester, button('Reload'));
      expect(find.textContaining('as an admin?'), findsNothing);
      expect(c.api.count('admins.list'), loads + 1);
      expect(c.api.count('admins.remove'), 1);
    });

    testWidgets('a refusal shows the server\'s reason', (tester) async {
      final c = await _admins(tester);
      c.api.handlers['admins.remove'] = (p) => throw const ApiFailure(
        'not_found',
        'This person is no longer an admin.',
      );
      await tap(tester, _key('remove:$_tomas'));
      await tap(tester, button('Remove admin'));
      expect(find.text('This person is no longer an admin.'), findsOneWidget);
      // The list is read again in the background.
      expect(c.api.count('admins.list'), 2);
    });

    testWidgets('a session the server no longer accepts closes the dialog', (
      tester,
    ) async {
      final c = await _admins(tester);
      c.api.handlers['admins.remove'] = (p) =>
          throw const ApiFailure('mfa_required', 'Finish two-step.');
      await tap(tester, _key('remove:$_tomas'));
      await tap(tester, button('Remove admin'));
      expect(find.text('Remove Tomás Rivera as an admin?'), findsNothing);
      expect(c.auth.calls, contains('refresh'));
      expect(find.text(_tomas), findsOneWidget);
    });
  });

  group('reset two-step', () {
    testWidgets('explains what happens, then resets', (tester) async {
      final c = await _admins(tester);
      await tap(tester, _key('reset:$_tomas'));
      expect(
        find.text('Reset two-step sign-in for Tomás Rivera?'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Use this when Tomás Rivera has lost their phone and their '
          'recovery codes. First make sure it really is them asking, for '
          'example by calling them.',
        ),
        findsOneWidget,
      );
      for (final line in [
        'Their authenticator app and recovery codes stop working now.',
        'They sign in with their password, then set up two-step sign-in '
            'again before they can get in.',
        'It is recorded in the activity log.',
      ]) {
        expect(find.text(line), findsOneWidget);
      }
      await tap(tester, button('Cancel'));
      expect(c.api.count('admins.resetTwoStep'), 0);

      await tap(tester, _key('reset:$_tomas'));
      await tap(tester, button('Reset two-step sign-in'));
      expect(c.api.count('admins.resetTwoStep'), 1);
      expect(
        find.text(
          'Reset. Tomás Rivera sets up two-step sign-in the next time they '
          'sign in.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(AcPill, 'Set-up pending'), findsNWidgets(2));
      expect(_key('reset:$_tomas'), findsNothing);
    });

    testWidgets('a failed reset changes nothing and offers Try again', (
      tester,
    ) async {
      final c = await _admins(tester);
      c.api.handlers['admins.resetTwoStep'] = (p) =>
          throw const ApiFailure.notSent();
      await tap(tester, _key('reset:$_dana'));
      await tap(tester, button('Reset two-step sign-in'));
      expect(
        find.text("We couldn't reset two-step sign-in.$_nothingChanged"),
        findsOneWidget,
      );
      expect(enabled(tester, 'Try again'), isTrue);
      expect(find.widgetWithText(AcPill, 'Set-up pending'), findsOneWidget);
    });
  });

  group('transfer ownership', () {
    const confirm = "Type the new owner's email address to confirm";

    testWidgets('offers only Admins who have two-step on', (tester) async {
      await _admins(tester);
      expect(
        find.text(
          'Hand the owner role to an Admin. You become an Admin. There is '
          'always exactly one owner.',
        ),
        findsOneWidget,
      );
      await tap(tester, _key('transfer-open'));
      expect(
        find.text(
          'The new owner can do everything, including removing you. You '
          'become an Admin straight away, and only the new owner can give '
          'ownership back.',
        ),
        findsOneWidget,
      );
      final select = tester.widget<AdminSelect<String>>(_key('transfer-who'));
      expect(select.label, 'New owner');
      expect(
        [for (final o in select.options) o.$2],
        ['Dana Okafor ($_dana)', 'Tomás Rivera ($_tomas)'],
      );
      expect(button('Stay as owner'), findsOneWidget);
    });

    testWidgets('needs the chosen person\'s email typed exactly', (
      tester,
    ) async {
      final c = await _admins(tester);
      await tap(tester, _key('transfer-open'));
      Finder ok() => button('Transfer ownership').last;
      bool on() => tester.widget<AcButton>(ok()).onPressed != null;
      expect(on(), isFalse);
      await type(tester, confirm, 'dana.okafor@example.co');
      expect(on(), isFalse);
      await type(tester, confirm, _tomas);
      expect(on(), isFalse);
      await type(tester, confirm, ' Dana.Okafor@example.com ');
      expect(on(), isTrue);

      // Choosing someone else asks for their address instead.
      await tap(tester, _key('transfer-who'));
      await tap(tester, find.text('Tomás Rivera ($_tomas)').last);
      expect(on(), isFalse);
      await type(tester, confirm, _tomas);
      expect(on(), isTrue);

      await tap(tester, button('Stay as owner'));
      expect(c.api.count('admins.transfer'), 0);
      expect(c.session.me!.isOwner, isTrue);
    });

    testWidgets('makes them the owner and you an Admin', (tester) async {
      final c = await _admins(tester);
      final real = c.api.handlers['admins.transfer']!;
      final me = c.api.handlers['me.get']!;
      c.api.handlers['admins.transfer'] = (p) async {
        final rows = await real(p);
        // From here on the server knows the caller as an Admin.
        c.api.handlers['me.get'] = (q) async => {
          ...(await me(q))! as Json,
          'role': 'admin',
        };
        return rows;
      };
      await tap(tester, _key('transfer-open'));
      await type(tester, confirm, _dana);
      await tap(tester, button('Transfer ownership').last);

      final call = c.api.calls.lastWhere((x) => x.action == 'admins.transfer');
      expect(call.params['email_confirm'], _dana);
      expect(call.params['user_id'], isNotEmpty);
      expect(
        find.text('Dana Okafor is now the owner. You are an Admin.'),
        findsOneWidget,
      );
      // The session was read again, and the page is an Admin's page now.
      expect(c.session.me!.role, AdminRole.admin);
      expect(find.text(AdminsPage.ownerOnlyBanner), findsOneWidget);
      expect(_key('transfer-open'), findsNothing);
      expect(find.byType(AdminSelect<AdminRole>), findsNothing);
      expect(enabled(tester, 'Invite an admin'), isFalse);
      expect(find.widgetWithText(AcPill, 'Owner'), findsOneWidget);
      expect(find.text("The owner can't be removed"), findsOneWidget);
    });

    testWidgets('a failed transfer changes nothing and offers Try again', (
      tester,
    ) async {
      final c = await _admins(tester);
      c.api.handlers['admins.transfer'] = (p) =>
          throw const ApiFailure.notSent();
      await tap(tester, _key('transfer-open'));
      await type(tester, confirm, _dana);
      await tap(tester, button('Transfer ownership').last);
      expect(
        find.text("We couldn't transfer ownership.$_nothingChanged"),
        findsOneWidget,
      );
      expect(enabled(tester, 'Try again'), isTrue);
      expect(
        tester.widget<EditableText>(field(confirm)).controller.text,
        _dana,
      );
      expect(c.session.me!.isOwner, isTrue);
      expect(c.api.count('me.get'), 1);
    });

    testWidgets('a refusal shows the server\'s reason', (tester) async {
      const reason =
          'Dana Okafor must finish setting up two-step sign-in before '
          'becoming the owner.';
      final c = await _admins(tester);
      c.api.handlers['admins.transfer'] = (p) =>
          throw const ApiFailure('conflict', reason);
      await tap(tester, _key('transfer-open'));
      await type(tester, confirm, _dana);
      await tap(tester, button('Transfer ownership').last);
      expect(find.text(reason), findsOneWidget);
      expect(c.session.me!.isOwner, isTrue);
    });

    testWidgets('with nobody eligible, says what to do first', (tester) async {
      final c = await _admins(
        tester,
        handlers: {
          'admins.list': (p) => [
            _row('Maya Lindqvist', 'maya@example.com', 'owner', isMe: true),
            _row('Priya Nair', _priya, 'viewer'),
            _row('Elin Brandt', _elin, 'admin', twoStep: 'pending'),
            _row('', _ravi, 'admin', status: 'invited', twoStep: 'none'),
          ],
        },
      );
      await tap(tester, _key('transfer-open'));
      expect(find.text('No one to transfer to yet'), findsOneWidget);
      expect(
        find.text(
          'Ownership can only go to someone who is already an Admin and has '
          'finished setting up their sign-in. Invite an Admin first, or '
          'change a Viewer to Admin.',
        ),
        findsOneWidget,
      );
      expect(button('Cancel'), findsNothing);
      await tap(tester, button('OK'));
      expect(find.text('No one to transfer to yet'), findsNothing);
      expect(c.api.count('admins.transfer'), 0);
    });

    testWidgets('/admins?transfer=1 opens the dialog for the Owner', (
      tester,
    ) async {
      final c = await _admins(tester, at: '/admins?transfer=1');
      expect(c.path, '/admins');
      expect(find.text('Stay as owner'), findsOneWidget);
      expect(_key('transfer-who'), findsOneWidget);
      await tap(tester, button('Stay as owner'));
      expect(find.text('Stay as owner'), findsNothing);
      expect(find.text('Maya Lindqvist (you)'), findsOneWidget);
    });
  });
}
