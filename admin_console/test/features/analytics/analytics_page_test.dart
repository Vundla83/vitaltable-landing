import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/analytics/analytics_page.dart';

import '../../helpers/pump.dart';
import '../overview/watch_fixtures.dart';

Future<Console> _analytics(
  WidgetTester tester, {
  String email = 'maya@example.com',
  Object? Function(J p)? answer,
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: '/analytics',
  size: size,
  handlers: {
    'analytics.get': answer ?? (p) => analytics(days: p['days']! as int),
  },
);

List<AcBarChart> _charts(WidgetTester tester) =>
    tester.widgetList<AcBarChart>(find.byType(AcBarChart)).toList();

void main() {
  group('normal', () {
    testWidgets('asks for 30 days and charts sign-ups and plans', (
      tester,
    ) async {
      final c = await _analytics(tester);
      expect(c.api.calls.last.action, 'analytics.get');
      expect(c.api.calls.last.params, {'days': 30});
      expect(
        find.text('How people find, use and pay for VitalTable.'),
        findsOneWidget,
      );

      expect(find.text('Sign-ups over time'), findsOneWidget);
      expect(
        find.text(
          '735 sign-ups in 30 days, about 25 a day. Busiest: Mon 23 Nov (39).',
        ),
        findsOneWidget,
      );
      expect(find.text('Plans created over time'), findsOneWidget);
      expect(
        find.text(
          '3,000 plans in 30 days, about 100 a day. Busiest: Sun 25 Oct '
          '(100).',
        ),
        findsOneWidget,
      );
      for (final label in [
        'Sign-ups over the last 30 days',
        'Plans created over the last 30 days',
        'Failure rate over the last 30 days',
      ]) {
        expect(
          find.bySemanticsLabel(RegExp('^$label\\s+Chart\\. ')),
          findsOneWidget,
          reason: label,
        );
      }
      expect(_charts(tester).length, 3);
    });

    testWidgets('shows the failure rate with its own summary and link', (
      tester,
    ) async {
      final c = await _analytics(tester);
      expect(find.text('Plans that failed'), findsOneWidget);
      expect(
        find.text(
          'The share of plan requests that ended in an error instead of a '
          'plan.',
        ),
        findsOneWidget,
      );
      const summary =
          'On average, 1.4% of plan requests failed each day over 30 days. '
          'Worst: Wed 28 Oct (13%).';
      expect(find.text(summary), findsOneWidget);
      final chart = _charts(tester).last;
      expect(chart.error, isTrue);
      expect(chart.suffix, '%');
      expect(chart.bars[3].tip, 'Wed 28 Oct: 13% of plans failed');

      await tap(tester, find.text('See recent failures'));
      expect(c.path, '/health');
    });

    testWidgets('shows the four-step funnel with its sources', (tester) async {
      await _analytics(tester);
      expect(find.text('From sign-up to subscriber'), findsOneWidget);
      expect(
        find.text(
          'Of the 1,000 people who signed up in the last 30 days, how many '
          'reached each step. The biggest drop is between the last free '
          'plan and subscribing.',
        ),
        findsOneWidget,
      );
      expect(find.text('6.5% of sign-ups subscribed'), findsOneWidget);
      for (final step in [
        '1. Signed up',
        '2. Created their first plan',
        '3. Used all their free plans',
        '4. Subscribed to Pro',
      ]) {
        expect(find.text(step), findsOneWidget);
      }
      expect(find.text("From the app's database"), findsNWidgets(3));
      expect(find.text('From RevenueCat'), findsOneWidget);
      for (final n in ['1,000', '760', '278', '65']) {
        expect(find.text(n), findsOneWidget);
      }
      expect(
        find.text('76% of the step before, 76% of all sign-ups'),
        findsOneWidget,
      );
      expect(
        find.text('37% of the step before, 28% of all sign-ups'),
        findsOneWidget,
      );
      expect(
        find.text('23% of the step before, 7% of all sign-ups'),
        findsOneWidget,
      );
    });

    testWidgets('the last step is unavailable without RevenueCat numbers', (
      tester,
    ) async {
      await _analytics(tester, answer: (p) => analytics(subscribed: false));
      expect(find.text('4. Subscribed to Pro'), findsOneWidget);
      expect(find.text(AnalyticsPage.proUnavailable), findsOneWidget);
      expect(find.text('65'), findsNothing);
      expect(find.textContaining('of sign-ups subscribed'), findsNothing);
      expect(
        find.textContaining(
          'The biggest drop is between the first plan and the last free '
          'plan.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('ranks diets, goals and household sizes by share', (
      tester,
    ) async {
      await _analytics(tester);
      expect(find.text('What people ask for'), findsOneWidget);
      expect(
        find.text('Share of the 3,000 plans created in the last 30 days.'),
        findsOneWidget,
      );
      for (final t in [
        'Diet',
        'Goal',
        'Household size',
        'No preference',
        'Vegetarian',
        'Keto',
        'Weight loss',
        'Maintenance',
        '2 people',
        '4 people',
        '55%',
        '30%',
        '15%',
        '67%',
        '33%',
        '60%',
        '40%',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('says where the numbers come from', (tester) async {
      await _analytics(tester);
      expect(find.text(AnalyticsPage.sourcesNote), findsOneWidget);
    });

    testWidgets('the period switch reloads; 90 days are drawn as weeks', (
      tester,
    ) async {
      final c = await _analytics(tester);
      await tap(tester, find.text('7 days'));
      expect(c.api.calls.last.params, {'days': 7});
      expect(_charts(tester).first.bars.length, 7);
      expect(find.textContaining('in the last 7 days'), findsNWidgets(2));

      await tap(tester, find.text('90 days'));
      expect(c.api.calls.last.params, {'days': 90});
      for (final chart in _charts(tester)) {
        expect(chart.bars.length, 13);
      }
      expect(
        _charts(tester).last.bars.last.tip,
        'Week from 17 Nov: 1% of plans failed',
      );
    });

    testWidgets('keeps the period chosen on Overview', (tester) async {
      final c = await pumpConsole(
        tester,
        auth: signedInAs('maya@example.com'),
        at: '/overview',
        handlers: {
          'overview.get': (p) => overview(days: p['days']! as int),
          'analytics.get': (p) => analytics(days: p['days']! as int),
        },
      );
      await tap(tester, find.text('7 days'));
      c.router.go('/analytics');
      await settle(tester);
      expect(c.api.calls.last.action, 'analytics.get');
      expect(c.api.calls.last.params, {'days': 7});
    });
  });

  group('loading, empty and error', () {
    testWidgets('shows the skeleton while loading', (tester) async {
      final gate = Completer<Object?>();
      await _analytics(tester, answer: (p) => gate.future);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.byType(AcBarChart), findsNothing);

      gate.complete(analytics());
      await settle(tester);
      expect(_charts(tester).length, 3);
    });

    testWidgets('with no numbers yet, says so instead of empty charts', (
      tester,
    ) async {
      await _analytics(tester, answer: (p) => emptyAnalytics());
      expect(find.text('No numbers yet'), findsOneWidget);
      expect(
        find.text(
          'Analytics fills in as people sign up and create plans. Check '
          'back after your first few users.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AcBarChart), findsNothing);
      expect(find.text('From sign-up to subscriber'), findsNothing);
      expect(find.text('7 days'), findsOneWidget);
    });

    testWidgets('a failed load offers Try again, which loads the page', (
      tester,
    ) async {
      var fail = true;
      final c = await _analytics(
        tester,
        answer: (p) => fail ? throw const ApiFailure.notSent() : analytics(),
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      fail = false;
      await tap(tester, button('Try again'));
      expect(find.text("We couldn't load this page"), findsNothing);
      expect(_charts(tester).length, 3);
      expect(c.api.count('analytics.get'), 2);
    });

    for (final code in ['mfa_required', 'unauthenticated']) {
      testWidgets('$code re-checks the session', (tester) async {
        final c = await _analytics(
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
      final c = await _analytics(tester, email: 'priya.nair@example.com');
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      expect(_charts(tester).length, 3);
      for (final text in ['7 days', '90 days', '30 days']) {
        await tap(tester, find.text(text));
      }
      await tap(tester, find.text('See recent failures'));
      expect(c.path, '/health');
      expect(c.api.count('analytics.get'), 4);
      expectNoWrites(c);
    });
  });

  group('layout', () {
    for (final width in widths) {
      for (final dark in [false, true]) {
        testWidgets('fits $width wide, ${dark ? 'dark' : 'light'}', (
          tester,
        ) async {
          final c = await _analytics(tester, size: Size(width, 900));
          await setDark(tester, c, dark: dark);
          expect(_charts(tester).length, 3);
          expect(tester.takeException(), isNull);

          c.api.handlers['analytics.get'] = (p) =>
              analytics(days: p['days']! as int, subscribed: false);
          await tap(tester, find.text('90 days'));
          expect(find.text(AnalyticsPage.proUnavailable), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'no Pro numbers');

          c.api.handlers['analytics.get'] = (p) => emptyAnalytics();
          await tap(tester, find.text('7 days'));
          expect(find.text('No numbers yet'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'empty');
          await setDark(tester, c, dark: false);
        });
      }
    }
  });

  group('failure summary', () {
    List<Point> pts(List<num> v) => [
      for (final p in points(v.length, (i) => v[i])) Point.fromJson(p),
    ];

    test('says when nothing failed', () {
      expect(
        AnalyticsPage.failSummary(pts([0, 0, 0]), 7),
        'No failed plan requests in 7 days.',
      );
      expect(
        AnalyticsPage.failSummary(const [], 30),
        'No failed plan requests in 30 days.',
      );
    });

    test('gives the average and the worst day', () {
      expect(
        AnalyticsPage.failSummary(pts([1, 2.5, 4]), 7),
        'On average, 2.5% of plan requests failed each day over 7 days. '
        'Worst: Mon 23 Nov (4%).',
      );
    });
  });
}
