import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/health/health_page.dart';

import '../../helpers/pump.dart';
import '../overview/watch_fixtures.dart';

Future<Console> _health(
  WidgetTester tester, {
  String email = 'maya@example.com',
  Object? Function(J p)? answer,
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: '/health',
  size: size,
  handlers: {'health.get': answer ?? health},
);

Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is ReasonChip && w.label == label);

bool _chosen(WidgetTester tester, String label) =>
    tester.widget<ReasonChip>(_chip(label)).selected;

/// The failed-requests table (the services table comes first).
AcDataTable _table(WidgetTester tester) =>
    tester.widgetList<AcDataTable>(find.byType(AcDataTable)).last;

void main() {
  group('normal', () {
    testWidgets('loads without a reason and shows the status', (tester) async {
      final c = await _health(tester);
      expect(c.api.calls.last.action, 'health.get');
      expect(c.api.calls.last.params, isEmpty);

      expect(find.text('Right now'), findsOneWidget);
      expect(find.text('Working normally'), findsOneWidget);
      expect(find.text('Last plan created 2 minutes ago'), findsOneWidget);
      expect(find.text('Typical wait for a plan'), findsOneWidget);
      expect(find.text('14 seconds'), findsOneWidget);
      expect(find.text('Half of plans are quicker than this'), findsOneWidget);
      expect(find.text('Worked first time today'), findsOneWidget);
      expect(find.text('99.3%'), findsOneWidget);
      // Nothing is wrong, so no banner and no dot.
      expect(find.text('Open AI provider'), findsNothing);
      expect(c.container.read(navAttentionProvider), isEmpty);
    });

    testWidgets('lists the services with the server\'s note and a status', (
      tester,
    ) async {
      await _health(tester);
      expect(find.text('Services the app depends on'), findsOneWidget);
      expect(find.text('What it does'), findsOneWidget);
      expect(find.text('Service'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Accounts and saved plans'), findsOneWidget);
      expect(
        find.text("Supabase, the app's database. Working."),
        findsOneWidget,
      );
      expect(find.text('Plan writing'), findsOneWidget);
      expect(find.text('Fallback'), findsOneWidget);
      expect(
        tester
            .widgetList<AcPill>(find.byType(AcPill))
            .where((p) => p.text == 'Working' && p.tone == AcTone.ok),
        hasLength(3),
      );
    });

    testWidgets('service states read Working, Needs a look and Failing', (
      tester,
    ) async {
      await _health(tester, answer: (p) => health(p, state: 'covered'));
      final pills = tester.widgetList<AcPill>(find.byType(AcPill)).toList();
      expect(
        pills.where((p) => p.text == 'Failing' && p.tone == AcTone.bad),
        hasLength(1),
      );
      expect(
        pills.where((p) => p.text == 'Needs a look' && p.tone == AcTone.warn),
        hasLength(1),
      );
    });

    testWidgets('lists the failed requests', (tester) async {
      await _health(tester);
      expect(find.text('Recent failed plan requests'), findsOneWidget);
      expect(find.text(HealthPage.failuresLead), findsOneWidget);
      for (final head in [
        'When',
        'Who',
        'What went wrong',
        'Provider',
        'Tries',
      ]) {
        expect(find.text(head), findsOneWidget, reason: head);
      }
      expect(_table(tester).rows.length, 4);
      expect(find.text('noah.fischer@example.com'), findsOneWidget);
      expect(find.text('zainab.yusuf@example.com'), findsOneWidget);
      expect(find.text('Deleted account'), findsOneWidget);
      expect(find.text('–'), findsOneWidget);
      // The reason's name (also on its chip) and the sentence under it.
      expect(find.text('Took too long'), findsNWidgets(3));
      expect(
        find.text('No reply within the time limit, after every try.'),
        findsNWidgets(2),
      );
      expect(
        find.text('The provider said it had too many requests.'),
        findsOneWidget,
      );
      expect(find.text('Gemini'), findsNWidgets(3));
      expect(find.text('Cloudflare Workers AI'), findsOneWidget);
      expect(find.text('2'), findsNWidgets(4));
      // Only the request that ran on the fallback is marked.
      expect(find.text('On the fallback'), findsOneWidget);
      expect(find.text('4 failed requests in the last 7 days'), findsOneWidget);
    });

    testWidgets('an email opens that person', (tester) async {
      final c = await _health(tester);
      await tap(tester, find.text('zainab.yusuf@example.com'));
      expect(c.path, '/users/u2');
    });

    testWidgets('"Deleted account" opens the same route', (tester) async {
      final c = await _health(tester);
      await tap(tester, find.text('Deleted account'));
      expect(c.path, '/users/gone1');
    });

    testWidgets('with no account to open there is no link', (tester) async {
      await _health(
        tester,
        answer: (p) => health(
          p,
          failures: [
            failure(0, 'slow', userId: null, email: null, gone: true),
            failure(1, 'slow', userId: null, email: null),
          ],
        ),
      );
      expect(find.text('Deleted account'), findsOneWidget);
      expect(find.text('–'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AcDataTable).last,
          matching: find.byType(AcLink),
        ),
        findsNothing,
      );
    });
  });

  group('reason filter', () {
    testWidgets('has a chip for every reason, with All chosen', (tester) async {
      await _health(tester);
      expect(find.bySemanticsLabel('Filter by reason'), findsOneWidget);
      expect(find.byType(ReasonChip), findsNWidgets(4));
      expect(_chosen(tester, 'All reasons'), isTrue);
      for (final label in reasonLabels.values) {
        expect(_chosen(tester, label), isFalse, reason: label);
      }
    });

    testWidgets('choosing a reason asks the server for it', (tester) async {
      final c = await _health(tester);
      await tap(tester, _chip('Provider was busy'));
      expect(c.api.calls.last.action, 'health.get');
      expect(c.api.calls.last.params, {'reason': 'busy'});
      expect(_chosen(tester, 'Provider was busy'), isTrue);
      expect(_chosen(tester, 'All reasons'), isFalse);
      expect(_table(tester).rows.length, 1);
      expect(find.text('zainab.yusuf@example.com'), findsOneWidget);
      expect(find.text('noah.fischer@example.com'), findsNothing);
      expect(
        find.text('1 failed request with this reason in the last 7 days'),
        findsOneWidget,
      );
      // Every chip is still there to switch to.
      expect(find.byType(ReasonChip), findsNWidgets(4));

      await tap(tester, _chip('Took too long'));
      expect(c.api.calls.last.params, {'reason': 'slow'});
      expect(
        find.text('2 failed requests with this reason in the last 7 days'),
        findsOneWidget,
      );

      await tap(tester, _chip('All reasons'));
      expect(c.api.calls.last.params, isEmpty);
      expect(_table(tester).rows.length, 4);
      expect(c.api.count('health.get'), 4);
    });

    testWidgets('choosing the chosen reason again does nothing', (
      tester,
    ) async {
      final c = await _health(tester);
      await tap(tester, _chip('All reasons'));
      expect(c.api.count('health.get'), 1);
    });

    testWidgets('a failed filter keeps the list, says so and can retry', (
      tester,
    ) async {
      var fail = true;
      final c = await _health(
        tester,
        answer: (p) => p['reason'] != null && fail
            ? throw const ApiFailure.notSent()
            : health(p),
      );
      await tap(tester, _chip('Provider was busy'));
      expect(find.textContaining(HealthPage.filterFailed), findsOneWidget);
      expect(_table(tester).rows.length, 4);
      expect(_chosen(tester, 'All reasons'), isTrue);
      expect(find.text('4 failed requests in the last 7 days'), findsOneWidget);

      fail = false;
      await tap(tester, find.text('Try again'));
      expect(c.api.calls.last.params, {'reason': 'busy'});
      expect(find.textContaining(HealthPage.filterFailed), findsNothing);
      expect(_chosen(tester, 'Provider was busy'), isTrue);
      expect(_table(tester).rows.length, 1);
    });

    testWidgets('a filter refused for two-step re-checks the session', (
      tester,
    ) async {
      final c = await _health(
        tester,
        answer: (p) => p['reason'] != null
            ? throw const ApiFailure('mfa_required', 'No.')
            : health(p),
      );
      final before = c.api.count('me.get');
      await tap(tester, _chip('Took too long'));
      expect(c.api.count('me.get'), greaterThan(before));
    });
  });

  group('when plans are not being created normally', () {
    testWidgets('covered: a caution banner, an amber dot', (tester) async {
      final c = await _health(
        tester,
        answer: (p) => health(p, state: 'covered'),
      );
      expect(find.text('Covered by the fallback'), findsOneWidget);
      final banner = tester.widget<AcBanner>(
        find.byWidgetPredicate(
          (w) => w is AcBanner && w.kind == AcBannerKind.caution,
        ),
      );
      expect(banner.lead, 'Plans are being written by Claude, the fallback.');
      expect(
        banner.text,
        'Gemini stopped accepting its key at 18:31, so Claude has taken over.',
      );
      expect(c.container.read(navAttentionProvider), {'/health': 'warn'});
      await tap(tester, find.text('Open AI provider'));
      expect(c.path, '/provider');
    });

    testWidgets('down: an error banner, a red dot, no plan since', (
      tester,
    ) async {
      final c = await _health(tester, answer: (p) => health(p, state: 'down'));
      expect(find.text('Failing'), findsNWidgets(2));
      expect(find.textContaining('No plan created since '), findsOneWidget);
      final banner = tester.widget<AcBanner>(
        find.byWidgetPredicate(
          (w) => w is AcBanner && w.kind == AcBannerKind.error,
        ),
      );
      expect(banner.lead, 'Plans are failing.');
      expect(c.container.read(navAttentionProvider), {'/health': 'bad'});
    });

    testWidgets('keeps the other pages\' dots and clears its own', (
      tester,
    ) async {
      var state = 'down';
      final c = await _health(tester, answer: (p) => health(p, state: state));
      c.container.read(navAttentionProvider.notifier).state = {
        '/health': 'bad',
        '/provider': 'warn',
      };
      state = 'ok';
      await tap(tester, _chip('Took too long'));
      expect(c.container.read(navAttentionProvider), {'/provider': 'warn'});
    });
  });

  group('loading, empty and error', () {
    testWidgets('shows the skeleton while loading', (tester) async {
      final gate = Completer<Object?>();
      await _health(tester, answer: (p) => gate.future);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.text('Right now'), findsNothing);

      gate.complete(health(const {}));
      await settle(tester);
      expect(find.text('Right now'), findsOneWidget);
    });

    testWidgets('with no failed plans, says so and offers no filter', (
      tester,
    ) async {
      await _health(
        tester,
        answer: (p) => {
          ...health(p, failures: const []),
          'status': {
            ...planStatus(),
            'first_time_pct': null,
            'last_plan_at': null,
            'typical_wait_s': null,
          },
        },
      );
      expect(find.text('No failed plans'), findsOneWidget);
      expect(
        find.text(
          'Nothing has gone wrong. If a plan fails, it is listed here with '
          'the reason.',
        ),
        findsOneWidget,
      );
      expect(find.byType(ReasonChip), findsNothing);
      expect(find.byType(AcDataTable), findsOneWidget);
      expect(find.text('No plans requested yet'), findsOneWidget);
      expect(find.text('No plans yet'), findsNWidgets(2));
      expect(find.text('–'), findsNWidgets(2));
    });

    testWidgets('a failed load offers Try again, which loads the page', (
      tester,
    ) async {
      var fail = true;
      final c = await _health(
        tester,
        answer: (p) => fail ? throw const ApiFailure.notSent() : health(p),
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      fail = false;
      await tap(tester, button('Try again'));
      expect(find.text("We couldn't load this page"), findsNothing);
      expect(find.text('Right now'), findsOneWidget);
      expect(c.api.count('health.get'), 2);
    });

    for (final code in ['mfa_required', 'unauthenticated']) {
      testWidgets('$code re-checks the session', (tester) async {
        final c = await _health(
          tester,
          answer: (p) => throw ApiFailure(code, 'No.'),
        );
        if (code == 'unauthenticated') {
          // The server will not take this sign-in again: signed out.
          expect(c.auth.signedIn, isFalse);
        } else {
          expect(c.api.count('me.get'), greaterThanOrEqualTo(2));
        }
      });
    }
  });

  group('Viewer', () {
    testWidgets('sees the same page and nothing on it writes', (tester) async {
      final c = await _health(tester, email: 'priya.nair@example.com');
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      expect(_table(tester).rows.length, 4);

      for (final label in [...reasonLabels.values, 'All reasons']) {
        await tap(tester, _chip(label));
      }
      for (final text in ['noah.fischer@example.com', 'Deleted account']) {
        await tap(tester, find.text(text));
        expect(c.path, startsWith('/users/'));
        c.router.go('/health');
        await settle(tester);
      }
      expect(c.api.count('health.get'), 7);
      expectNoWrites(c);
    });
  });

  group('layout', () {
    for (final width in widths) {
      for (final dark in [false, true]) {
        testWidgets('fits $width wide, ${dark ? 'dark' : 'light'}', (
          tester,
        ) async {
          var state = 'ok';
          final long = failure(
            0,
            'bad',
            userId: 'u9',
            email: 'a.very.long.email.address.to.test.the.layout@example.com',
            fallback: true,
            provider: 'cloudflare',
          );
          final c = await _health(
            tester,
            size: Size(width, 900),
            answer: (p) =>
                health(p, state: state, failures: [long, ...allFailures]),
          );
          await setDark(tester, c, dark: dark);
          expect(_table(tester).rows.length, 5);
          expect(tester.takeException(), isNull);

          for (final next in ['covered', 'down']) {
            state = next;
            await tap(tester, _chip('Took too long'));
            await tap(tester, _chip('All reasons'));
            expect(tester.takeException(), isNull, reason: next);
          }
          await setDark(tester, c, dark: false);
        });
      }
    }

    testWidgets('the table stacks on a phone', (tester) async {
      await _health(tester, size: const Size(375, 900));
      // Stacked rows carry the column name beside each value.
      expect(find.text('Provider'), findsNWidgets(4));
      expect(find.text('Tries'), findsNWidgets(4));
    });

    testWidgets('chips are 44 high', (tester) async {
      await _health(tester, size: const Size(375, 900));
      for (final chip in tester.widgetList<ReasonChip>(
        find.byType(ReasonChip),
      )) {
        expect(
          tester.getSize(_chip(chip.label)).height,
          greaterThanOrEqualTo(44),
          reason: chip.label,
        );
      }
    });
  });
}
