import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/users/list_kit.dart';
import 'package:vt_admin/features/users/users_page.dart';

import '../../helpers/pump.dart';
import 'support.dart';

Future<Console> _users(
  WidgetTester tester, {
  String email = owner,
  String at = '/users',
  Map<String, Object? Function(Map<String, Object?>)> handlers = const {},
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: at,
  handlers: handlers,
  size: size,
);

Map<String, Object?> _row(String id, String email, {Object? isPro = false}) => {
  'id': id,
  'email': email,
  'joined_at': '2026-11-20T10:00:00Z',
  'is_pro': isPro,
  'free_left': 2,
  'plans': 1,
  'last_active_at': '2026-11-21T10:00:00Z',
};

void main() {
  group('the list', () {
    testWidgets('shows the newest users with the mockup headings', (
      tester,
    ) async {
      final c = await _users(tester);
      expect(find.text('Users'), findsWidgets);
      expect(
        find.text(
          'Look someone up by email to see their plans, give free plans or '
          'delete their account.',
        ),
        findsOneWidget,
      );
      for (final h in [
        'Email',
        'Joined',
        'Membership',
        'Free plans left',
        'Plans created',
        'Last active',
      ]) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.text('amelia.hart@example.com'), findsOneWidget);
      expect(find.text('mateo.alvarez@example.com'), findsOneWidget);
      expect(find.text('ingrid.solberg@example.com'), findsNothing);
      expect(find.text('Unlimited'), findsNWidgets(2));
      expect(find.text('Showing 1 to 8 of 15, newest first'), findsOneWidget);
      expect(c.api.count('users.list'), 1);
      expect(c.api.calls.last.params, {'filter': 'all', 'page': 1});
      expect(enabled(tester, 'Previous'), isFalse);
      expect(enabled(tester, 'Next'), isTrue);
    });

    testWidgets('shows the loading state until the answer arrives', (
      tester,
    ) async {
      final gate = Completer<void>();
      final c = await _users(
        tester,
        handlers: {
          'users.list': (p) async {
            await gate.future;
            return {'rows': [], 'total': 0, 'page': 1, 'page_size': 8};
          },
        },
      );
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.byType(SearchBox), findsNothing);
      gate.complete();
      await settle(tester);
      expect(find.bySemanticsLabel('Loading'), findsNothing);
      expect(c.api.count('users.list'), 1);
    });

    testWidgets('says so when nobody has signed up', (tester) async {
      await _users(
        tester,
        handlers: {
          'users.list': (p) => {
            'rows': [],
            'total': 0,
            'page': 1,
            'page_size': 8,
          },
        },
      );
      expect(find.text('No one has signed up yet'), findsOneWidget);
      expect(
        find.text(
          'When people create an account in the app, they appear here, '
          'newest first.',
        ),
        findsOneWidget,
      );
      expect(find.text('Clear search and filters'), findsNothing);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      final c = await _users(
        tester,
        handlers: {'users.list': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      c.api.handlers['users.list'] = (p) => {
        'rows': [_row('u1', 'jo.bloggs@example.com')],
        'total': 1,
        'page': 1,
        'page_size': 8,
      };
      await tap(tester, button('Try again'));
      expect(find.text("We couldn't load this page"), findsNothing);
      expect(find.text('jo.bloggs@example.com'), findsOneWidget);
      expect(find.text('Showing 1 to 1 of 1, newest first'), findsOneWidget);
    });

    testWidgets('a failed filter change keeps the toolbar and can be retried', (
      tester,
    ) async {
      final c = await _users(tester);
      final good = c.api.handlers['users.list']!;
      c.api.handlers['users.list'] = (p) => throw const ApiFailure.notSent();
      await tap(tester, chip('Pro'));
      expect(find.text("We couldn't load this page"), findsOneWidget);
      expect(find.byType(SearchBox), findsOneWidget);
      c.api.handlers['users.list'] = good;
      await tap(tester, button('Try again'));
      expect(find.text('Showing 1 to 6 of 6 matching'), findsOneWidget);
    });

    testWidgets('membership is "Not available" without subscription data', (
      tester,
    ) async {
      await _users(
        tester,
        handlers: {
          'users.list': (p) => {
            'rows': [_row('u1', 'jo.bloggs@example.com', isPro: null)],
            'total': 1,
            'page': 1,
            'page_size': 8,
          },
        },
      );
      expect(find.text('Not available'), findsOneWidget);
      expect(find.byTooltip(MembershipPill.unavailableWhy), findsOneWidget);
      expect(find.text('Free'), findsOneWidget); // the chip only
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('a session that is no longer good enough is rechecked', (
      tester,
    ) async {
      final c = await _users(
        tester,
        handlers: {
          'users.list': (p) =>
              throw const ApiFailure('mfa_required', 'Finish two-step.'),
        },
      );
      expect(c.auth.calls, contains("refresh"));
    });
  });

  group('search', () {
    testWidgets('waits for typing to pause, then asks the server', (
      tester,
    ) async {
      final c = await _users(tester);
      await tester.enterText(searchField(), 'l');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(searchField(), 'li');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(searchField(), 'liam');
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.api.count('users.list'), 1);
      await settle(tester);
      expect(c.api.count('users.list'), 2);
      expect(c.api.calls.last.params, {
        'q': 'liam',
        'filter': 'all',
        'page': 1,
      });
      expect(location(c), '/users?q=liam');
      expect(find.text('liam.okeke@example.com'), findsOneWidget);
      expect(find.text('amelia.hart@example.com'), findsNothing);
      expect(find.text('Showing 1 to 1 of 1 matching'), findsOneWidget);
    });

    testWidgets('goes back to the first page', (tester) async {
      final c = await _users(tester, at: '/users?page=2');
      expect(c.api.calls.last.params['page'], 2);
      await search(tester, 'example');
      expect(c.api.calls.last.params, {
        'q': 'example',
        'filter': 'all',
        'page': 1,
      });
      expect(location(c), '/users?q=example');
    });

    testWidgets('no match offers to clear search and filters', (tester) async {
      final c = await _users(tester, at: '/users?filter=pro');
      await search(tester, 'zzz');
      expect(find.text('No user matches that'), findsOneWidget);
      expect(
        find.text(
          'Nobody\'s email contains "zzz". Check the spelling, or try just '
          'part of the address.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Clear search and filters'));
      expect(location(c), '/users');
      expect(c.api.calls.last.params, {'filter': 'all', 'page': 1});
      expect(tester.widget<EditableText>(searchField()).controller.text, '');
      expect(find.text('Showing 1 to 8 of 15, newest first'), findsOneWidget);
    });

    testWidgets('a filter with no users says so', (tester) async {
      await _users(
        tester,
        at: '/users?filter=out',
        handlers: {
          'users.list': (p) => {
            'rows': [],
            'total': 0,
            'page': 1,
            'page_size': 8,
          },
        },
      );
      expect(find.text('No user matches that'), findsOneWidget);
      expect(find.text('No users match this filter.'), findsOneWidget);
    });
  });

  group('filters and paging', () {
    testWidgets('a chip filters on the server from page 1', (tester) async {
      final c = await _users(tester, at: '/users?page=2');
      await tap(tester, chip('Used all free plans'));
      expect(c.api.calls.last.params, {'filter': 'out', 'page': 1});
      expect(location(c), '/users?filter=out');
      expect(find.text('Showing 1 to 3 of 3 matching'), findsOneWidget);
      await tap(tester, chip('Free'));
      expect(c.api.calls.last.params['filter'], 'free');
      await tap(tester, chip('Everyone'));
      expect(location(c), '/users');
    });

    testWidgets('Next and Previous page through', (tester) async {
      final c = await _users(tester);
      await tap(tester, button('Next'));
      expect(c.api.calls.last.params, {'filter': 'all', 'page': 2});
      expect(location(c), '/users?page=2');
      expect(find.text('Showing 9 to 15 of 15, newest first'), findsOneWidget);
      expect(enabled(tester, 'Next'), isFalse);
      await tap(tester, button('Previous'));
      expect(location(c), '/users');
      expect(find.text('Showing 1 to 8 of 15, newest first'), findsOneWidget);
    });

    testWidgets('the address restores search, filter and page', (tester) async {
      final c = await _users(tester, at: '/users?q=a&filter=free&page=2');
      expect(c.api.calls.last.params, {'q': 'a', 'filter': 'free', 'page': 2});
      expect(tester.widget<EditableText>(searchField()).controller.text, 'a');
      expect(find.text('Showing 9 to 9 of 9 matching'), findsOneWidget);
    });

    testWidgets('a page past the end goes to the last page', (tester) async {
      final c = await _users(tester, at: '/users?page=9');
      expect(location(c), '/users?page=2');
      expect(find.text('Showing 9 to 15 of 15, newest first'), findsOneWidget);
    });

    testWidgets('Back to an earlier address shows that view again', (
      tester,
    ) async {
      final c = await _users(tester, at: '/users?filter=pro');
      await search(tester, 'sofia');
      expect(location(c), '/users?q=sofia&filter=pro');
      // What the browser's Back button does.
      c.router.go('/users?filter=pro');
      await settle(tester);
      expect(c.api.calls.last.params, {'filter': 'pro', 'page': 1});
      expect(tester.widget<EditableText>(searchField()).controller.text, '');
      expect(find.text('Showing 1 to 6 of 6 matching'), findsOneWidget);
    });
  });

  group('opening a user', () {
    testWidgets('the row opens the detail page', (tester) async {
      final c = await _users(tester);
      await tap(tester, find.widgetWithText(AcPill, 'Pro').first);
      expect(c.path, '/users/${uid(2)}');
    });

    testWidgets('the email opens it too, and "All users" returns to the '
        'same view', (tester) async {
      final c = await _users(tester, at: '/users?filter=free&page=2');
      await tap(
        tester,
        find.widgetWithText(
          AcLink,
          'a.very.long.email.address.to.test.the.layout@example.com',
        ),
      );
      expect(c.path, '/users/${uid(14)}');
      await tap(tester, find.text('All users'));
      expect(location(c), '/users?filter=free&page=2');
      expect(find.text('Showing 9 to 9 of 9 matching'), findsOneWidget);
    });
  });

  group('viewer', () {
    testWidgets('can look and page, and nothing writes', (tester) async {
      final c = await _users(tester, email: viewer);
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      await tap(tester, button('Next'));
      await tap(tester, chip('Pro'));
      expect(find.text('Showing 1 to 6 of 6 matching'), findsOneWidget);
      expect(writes(c), 0);
    });
  });

  group('layout', () {
    for (final size in sizes) {
      for (final dark in [false, true]) {
        testWidgets('fits ${size.width.toInt()} wide, '
            '${dark ? 'dark' : 'light'}', (tester) async {
          final c = await _users(tester, size: size);
          if (dark) await goDark(tester, c);
          expect(find.text('amelia.hart@example.com'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, button('Next'));
          expect(
            find.text(
              'a.very.long.email.address.to.test.the.layout@example.com',
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          await search(tester, 'zzz');
          expect(find.text('No user matches that'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('dates', () {
    final now = DateTime(2026, 11, 23, 18, 48);
    test('dateFull', () {
      expect(dateFull(DateTime(2026, 11, 3, 9)), '3 Nov 2026');
      expect(dateFull(null), 'Unknown');
    });
    test('agoText', () {
      expect(agoText(DateTime(2026, 11, 23, 0, 5), now: now), 'today');
      expect(agoText(DateTime(2026, 11, 22, 23, 59), now: now), 'yesterday');
      expect(agoText(DateTime(2026, 11, 18, 12), now: now), '5 days ago');
      expect(agoText(DateTime(2026, 11, 10, 12), now: now), '13 days ago');
      expect(agoText(DateTime(2026, 11, 9, 12), now: now), '9 Nov 2026');
      expect(agoText(null, now: now), 'never');
    });
    test('whenText', () {
      expect(whenText(DateTime(2026, 11, 23, 9, 5), now: now), 'Today, 09:05');
      expect(
        whenText(DateTime(2026, 11, 22, 17, 3), now: now),
        'Yesterday, 17:03',
      );
      expect(
        whenText(DateTime(2026, 11, 21, 10, 15), now: now),
        '21 Nov 2026, 10:15',
      );
    });
    test('plural', () {
      expect(plural(1, 'free plan'), '1 free plan');
      expect(plural(0, 'free plan'), '0 free plans');
    });
  });
}
