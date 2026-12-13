import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/overview/overview_page.dart';
import 'package:vt_admin/features/overview/status_band.dart';
import 'package:vt_admin/features/overview/watch_common.dart';
import 'package:vt_design/vt_design.dart';

import '../../helpers/pump.dart';
import 'watch_fixtures.dart';

Future<Console> _overview(
  WidgetTester tester, {
  String email = 'maya@example.com',
  Object? Function(J p)? answer,
  Size size = const Size(1366, 900),
}) => pumpConsole(
  tester,
  auth: signedInAs(email),
  at: '/overview',
  size: size,
  handlers: {
    'overview.get': answer ?? (p) => overview(days: p['days']! as int),
  },
);

Finder _rich(String text) => find.textContaining(text, findRichText: true);

Finder _chartSwitch(String text) => find.descendant(
  of: find.byType(AcSegmented<bool>),
  matching: find.text(text),
);

void main() {
  group('normal', () {
    testWidgets('asks for 30 days and shows the status band', (tester) async {
      final c = await _overview(tester);
      expect(c.api.calls.last.action, 'overview.get');
      expect(c.api.calls.last.params, {'days': 30});
      expect(_rich('How VitalTable is doing right now. Updated at '), findsOne);

      expect(find.text('Plans are being created normally'), findsOneWidget);
      expect(find.text('Last plan created 2 minutes ago.'), findsOneWidget);
      expect(find.text('Plans are written by'), findsOneWidget);
      expect(find.text('Gemini, Flash'), findsOneWidget);
      expect(find.text('If that fails'), findsOneWidget);
      expect(find.text('Claude'), findsOneWidget);
      expect(find.text('Worked first time today'), findsOneWidget);
      expect(find.text('99.3% of plans'), findsOneWidget);
      expect(find.text('Open plan health'), findsOneWidget);
    });

    testWidgets('shows the six key numbers', (tester) async {
      await _overview(tester);
      expect(find.text('New sign-ups'), findsOneWidget);
      expect(find.text('1,204'), findsOneWidget);
      expect(_rich('Up 20% on the 30 days before'), findsOneWidget);
      expect(find.text('3,010'), findsOneWidget);
      expect(_rich('Down 14% on the 30 days before'), findsOneWidget);
      expect(find.text('Used all their free plans'), findsOneWidget);
      expect(find.text('335'), findsOneWidget);
      expect(find.text('28% of new sign-ups'), findsOneWidget);
      expect(find.text('Pro subscribers'), findsOneWidget);
      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('78 joined in these 30 days'), findsOneWidget);
      expect(find.text('Plans that failed'), findsOneWidget);
      expect(find.text('47'), findsOneWidget);
      expect(find.text('1.6% of attempts'), findsOneWidget);
      expect(find.text('AI requests today'), findsOneWidget);
      expect(find.text('412'), findsOneWidget);
      expect(find.text(r'About $0.62 so far'), findsOneWidget);
    });

    testWidgets('each key number links where the mockup links it', (
      tester,
    ) async {
      final c = await _overview(tester);
      for (final (label, path) in const [
        ('New sign-ups', '/analytics'),
        ('Used all their free plans', '/analytics'),
        ('Pro subscribers', '/analytics'),
        ('Plans that failed', '/health'),
        ('AI requests today', '/provider'),
      ]) {
        await tap(tester, find.text(label));
        expect(c.path, path, reason: label);
        c.router.go('/overview');
        await settle(tester);
      }
    });

    testWidgets('the chart has a text summary and switches series', (
      tester,
    ) async {
      await _overview(tester);
      const signups =
          '735 sign-ups in 30 days, about 25 a day. Busiest: Mon 23 Nov (39).';
      expect(find.text('Sign-ups, last 30 days'), findsOneWidget);
      expect(find.text(signups), findsOneWidget);
      // One described image: what the chart is, then the same summary.
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Sign-ups over the last 30 days\s+Chart\. 735 sign-ups'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<AcBarChart>(find.byType(AcBarChart)).bars.length,
        30,
      );

      await tap(tester, _chartSwitch('Plans created'));
      expect(find.text('Plans created, last 30 days'), findsOneWidget);
      expect(
        find.text(
          '3,435 plans in 30 days, about 115 a day. Busiest: Mon 23 Nov '
          '(129).',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Plans created over the last 30 days\s+Chart\. 3,435 plans'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the period switch reloads for 7 and 90 days', (tester) async {
      final c = await _overview(tester);
      await tap(tester, find.text('7 days'));
      expect(c.api.calls.last.params, {'days': 7});
      expect(find.text('Sign-ups, last 7 days'), findsOneWidget);
      expect(_rich('Up 20% on the 7 days before'), findsOneWidget);
      expect(tester.widget<AcBarChart>(find.byType(AcBarChart)).bars.length, 7);

      await tap(tester, find.text('90 days'));
      expect(c.api.calls.last.params, {'days': 90});
      expect(find.text('Sign-ups, last 90 days'), findsOneWidget);
      // 90 days are drawn as weeks.
      final chart = tester.widget<AcBarChart>(find.byType(AcBarChart));
      expect(chart.bars.length, 13);
      expect(chart.bars.last.tip, startsWith('Week from 17 Nov: '));
      expect(chart.summary, contains('Busiest: week from 17 Nov'));
      expect(c.api.count('overview.get'), 3);
    });

    testWidgets('lists what needs attention and links each item', (
      tester,
    ) async {
      final c = await _overview(tester);
      expect(find.text('Needs your attention'), findsOneWidget);
      for (final a in attentionItems) {
        expect(find.text(a['text']! as String), findsOneWidget);
      }

      await tap(tester, find.text('See the allowance'));
      expect(address(c), '/provider?sel=cloudflare');

      c.router.go('/overview');
      await settle(tester);
      await tap(tester, find.text('Open App settings'));
      expect(address(c), '/settings');

      c.router.go('/overview');
      await settle(tester);
      await tap(tester, find.text('See invites'));
      expect(address(c), '/admins');
    });

    testWidgets('sets the navigation dots from the attention list', (
      tester,
    ) async {
      final c = await _overview(tester);
      expect(c.container.read(navAttentionProvider), {
        '/settings': 'bad',
        '/provider': 'warn',
      });
    });

    testWidgets('shows the five latest changes and links to the log', (
      tester,
    ) async {
      final c = await _overview(tester);
      expect(find.text('Latest changes'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        expect(find.text('Change number $i'), findsOneWidget);
      }
      expect(find.text('Change number 5'), findsNothing);
      await tap(tester, find.text('See the full activity log'));
      expect(c.path, '/activity');
    });
  });

  group('status band', () {
    testWidgets('covered: amber, the fallback named, AI provider button', (
      tester,
    ) async {
      final c = await _overview(
        tester,
        answer: (p) => overview(state: 'covered'),
      );
      expect(
        find.text('Plans are being written by Claude, the fallback'),
        findsOneWidget,
      );
      expect(find.text('Claude, covering for Gemini'), findsOneWidget);
      expect(find.text('Nothing else is set'), findsOneWidget);
      expect(c.container.read(navAttentionProvider)['/health'], 'warn');
      final band = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(StatusBand),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (band.decoration! as BoxDecoration).color,
        tester.element(find.byType(StatusBand)).vt.cautionContainer,
      );
      await tap(tester, find.text('Open AI provider'));
      expect(c.path, '/provider');
    });

    testWidgets('down: red, nobody writing plans, "Fix it" button', (
      tester,
    ) async {
      final c = await _overview(
        tester,
        answer: (p) => overview(state: 'down', fallback: false),
      );
      expect(find.text('Plans are failing'), findsOneWidget);
      expect(find.text('Nobody right now'), findsOneWidget);
      expect(find.text('No fallback set'), findsOneWidget);
      expect(c.container.read(navAttentionProvider)['/health'], 'bad');
      await tap(tester, find.text('Fix it in AI provider'));
      expect(c.path, '/provider');
    });

    testWidgets('ok: the button opens Plan health', (tester) async {
      final c = await _overview(tester);
      await tap(tester, find.text('Open plan health'));
      expect(c.path, '/health');
    });

    test('wording for every state', () {
      PlanStatus s(String state, {bool fallback = true}) =>
          PlanStatus.fromJson(planStatus(state: state, fallback: fallback));
      expect(StatusBand.writtenBy(s('ok')), 'Gemini, Flash');
      expect(StatusBand.ifThatFails(s('ok')), 'Claude');
      expect(
        StatusBand.ifThatFails(s('ok', fallback: false)),
        'No fallback set',
      );
      expect(StatusBand.writtenBy(s('covered')), 'Claude, covering for Gemini');
      expect(StatusBand.ifThatFails(s('covered')), 'Nothing else is set');
      expect(StatusBand.writtenBy(s('down')), 'Nobody right now');
      expect(StatusBand.ifThatFails(s('down')), 'Claude, not working');
      expect(StatusBand.actionFor('ok'), ('Open plan health', '/health'));
      expect(StatusBand.actionFor('covered'), (
        'Open AI provider',
        '/provider',
      ));
      expect(StatusBand.actionFor('down'), (
        'Fix it in AI provider',
        '/provider',
      ));
    });
  });

  group('navigation dots', () {
    Attention a(String tone, String go) => Attention.fromJson({
      'tone': tone,
      'text': 't',
      'link_label': 'l',
      'go': go,
    });

    test('info items set no dot; bad wins over warn', () {
      expect(
        OverviewPage.dotsFor([
          a('info', 'admins'),
          a('warn', 'provider'),
          a('bad', 'provider'),
          a('warn', 'provider'),
          a('warn', 'settings'),
        ], 'ok'),
        {'/provider': 'bad', '/settings': 'warn'},
      );
    });

    test('Plan health follows the status', () {
      expect(OverviewPage.dotsFor(const [], 'ok'), isEmpty);
      expect(OverviewPage.dotsFor(const [], 'covered'), {'/health': 'warn'});
      expect(OverviewPage.dotsFor([a('warn', 'health')], 'down'), {
        '/health': 'bad',
      });
    });

    test('a provider item carries the provider to open', () {
      expect(
        OverviewPage.routeFor(
          Attention.fromJson({
            'tone': 'warn',
            'text': 't',
            'link_label': 'l',
            'go': 'provider',
            'sel': 'openai',
          }),
        ),
        '/provider?sel=openai',
      );
      expect(OverviewPage.routeFor(a('warn', 'provider')), '/provider');
      expect(OverviewPage.routeFor(a('info', 'admins')), '/admins');
    });
  });

  group('Pro numbers', () {
    testWidgets('are shown as unavailable until RevenueCat is connected', (
      tester,
    ) async {
      await _overview(tester, answer: (p) => overview(pro: false));
      expect(find.text('Pro subscribers'), findsOneWidget);
      expect(
        find.text('Not available until RevenueCat is connected'),
        findsOneWidget,
      );
      expect(find.text('1,284'), findsNothing);
      expect(_rich('joined in these'), findsNothing);
    });
  });

  group('loading, empty and error', () {
    testWidgets('shows the skeleton while loading', (tester) async {
      final gate = Completer<Object?>();
      await _overview(tester, answer: (p) => gate.future);
      expect(find.byType(AcPageState), findsOneWidget);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.byType(StatusBand), findsNothing);
      expect(find.text('7 days'), findsOneWidget);

      gate.complete(overview());
      await settle(tester);
      expect(find.byType(StatusBand), findsOneWidget);
      expect(find.byType(AcPageState), findsNothing);
    });

    testWidgets('with no data yet, every part says so', (tester) async {
      final c = await _overview(tester, answer: (p) => emptyOverview());
      expect(find.text('Ready for your first users'), findsOneWidget);
      expect(find.text('No plans yet'), findsOneWidget);
      expect(_rich('No earlier numbers to compare'), findsNWidgets(2));
      expect(find.text('No attempts yet'), findsOneWidget);
      expect(find.text('Nothing to chart yet'), findsOneWidget);
      expect(
        find.text(
          'Once people start signing up, each day shows as a bar here.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AcBarChart), findsNothing);
      expect(find.text('Nothing needs you right now.'), findsOneWidget);
      expect(
        find.text('Problems with keys, allowances and invites show up here.'),
        findsOneWidget,
      );
      expect(
        find.text('No changes yet. Anything an admin changes is listed here.'),
        findsOneWidget,
      );
      expect(c.container.read(navAttentionProvider), isEmpty);
    });

    testWidgets('a failed load offers Try again, which loads the page', (
      tester,
    ) async {
      var fail = true;
      final c = await _overview(
        tester,
        answer: (p) =>
            fail ? throw const ApiFailure.notSent() : overview(days: 30),
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      expect(find.byType(StatusBand), findsNothing);

      fail = false;
      await tap(tester, button('Try again'));
      expect(find.text("We couldn't load this page"), findsNothing);
      expect(find.byType(StatusBand), findsOneWidget);
      expect(c.api.count('overview.get'), 2);
    });

    testWidgets('a failed period change shows the error, then recovers', (
      tester,
    ) async {
      var fail = false;
      final c = await _overview(
        tester,
        answer: (p) => fail
            ? throw const ApiFailure('server', 'Broken.')
            : overview(days: p['days']! as int),
      );
      fail = true;
      await tap(tester, find.text('7 days'));
      expect(find.text("We couldn't load this page"), findsOneWidget);
      fail = false;
      await tap(tester, button('Try again'));
      expect(c.api.calls.last.params, {'days': 7});
      expect(find.text('Sign-ups, last 7 days'), findsOneWidget);
    });

    for (final code in ['mfa_required', 'unauthenticated']) {
      testWidgets('$code re-checks the session', (tester) async {
        final c = await _overview(
          tester,
          answer: (p) => throw ApiFailure(code, 'No.'),
        );
        // Once at start-up, once more for the re-check.
        if (code == 'unauthenticated') {
          // The server will not take this sign-in again: signed out.
          expect(c.auth.signedIn, isFalse);
        } else {
          expect(c.api.count('me.get'), greaterThanOrEqualTo(2));
        }
      });
    }

    testWidgets('an ordinary failure does not re-check the session', (
      tester,
    ) async {
      final c = await _overview(
        tester,
        answer: (p) => throw const ApiFailure('server', 'Broken.'),
      );
      expect(c.api.count('me.get'), 1);
    });
  });

  group('Viewer', () {
    testWidgets('sees the same page and nothing on it writes', (tester) async {
      final c = await _overview(tester, email: 'priya.nair@example.com');
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      expect(find.byType(StatusBand), findsOneWidget);

      final targets = <Finder Function()>[
        () => find.text('7 days'),
        () => find.text('90 days'),
        () => find.text('30 days'),
        () => _chartSwitch('Plans created'),
        () => _chartSwitch('Sign-ups'),
        () => find.text('Open plan health'),
        () => find.text('New sign-ups'),
        () => find.text('Used all their free plans'),
        () => find.text('Pro subscribers'),
        () => find.text('Plans that failed'),
        () => find.text('AI requests today'),
        () => find.text('Open App settings'),
        () => find.text('See the allowance'),
        () => find.text('See invites'),
        () => find.text('See the full activity log'),
      ];
      for (final target in targets) {
        await tap(tester, target());
        if (c.path != '/overview') {
          c.router.go('/overview');
          await settle(tester);
        }
      }
      expect(c.api.count('overview.get'), greaterThan(3));
      expectNoWrites(c);
    });
  });

  group('layout', () {
    for (final width in widths) {
      for (final dark in [false, true]) {
        testWidgets('fits $width wide, ${dark ? 'dark' : 'light'}', (
          tester,
        ) async {
          final c = await _overview(tester, size: Size(width, 900));
          await setDark(tester, c, dark: dark);
          expect(
            Theme.of(tester.element(find.byType(StatusBand))).brightness,
            dark ? Brightness.dark : Brightness.light,
          );
          expect(find.byType(StatusBand), findsOneWidget);
          expect(tester.takeException(), isNull);

          for (final state in ['covered', 'down']) {
            c.api.handlers['overview.get'] = (p) =>
                overview(state: state, pro: false);
            await tap(tester, find.text('90 days'));
            await tap(tester, find.text('30 days'));
            expect(tester.takeException(), isNull, reason: state);
          }
          c.api.handlers['overview.get'] = (p) => emptyOverview();
          await tap(tester, find.text('7 days'));
          expect(find.text('Nothing to chart yet'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'empty');
          await setDark(tester, c, dark: false);
        });
      }
    }

    testWidgets('controls are tall enough to tap', (tester) async {
      await _overview(tester, size: const Size(375, 900));
      for (final text in [
        'Open plan health',
        'See the allowance',
        'See the full activity log',
        '7 days',
      ]) {
        final box = find
            .ancestor(of: find.text(text), matching: find.byType(InkWell))
            .first;
        expect(
          tester.getSize(box).height,
          greaterThanOrEqualTo(38),
          reason: text,
        );
      }
    });
  });

  group('wording helpers', () {
    test('numbers and money', () {
      expect(fmtInt(0), '0');
      expect(fmtInt(999), '999');
      expect(fmtInt(1000), '1,000');
      expect(fmtInt(1234567), '1,234,567');
      expect(fmtMoney(0.6), r'$0.60');
      expect(fmtOneDp(14), '14');
      expect(fmtOneDp(98.94), '98.9');
      expect(plural(1, 'failed request'), '1 failed request');
      expect(plural(2, 'failed request'), '2 failed requests');
    });

    test('times', () {
      final now = DateTime(2026, 11, 23, 18, 48);
      expect(whenText(DateTime(2026, 11, 23, 9, 5), now: now), 'Today, 09:05');
      expect(
        whenText(DateTime(2026, 11, 22, 21, 5), now: now),
        'Yesterday, 21:05',
      );
      expect(
        whenText(DateTime(2026, 11, 20, 8, 2), now: now),
        '20 Nov 2026, 08:02',
      );
      expect(whenText(null), '–');
      expect(
        agoText(DateTime(2026, 11, 23, 18, 46), now: now),
        '2 minutes ago',
      );
      expect(agoText(DateTime(2026, 11, 23, 18, 47), now: now), '1 minute ago');
      expect(agoText(DateTime(2026, 11, 23, 15, 40), now: now), '3 hours ago');
      expect(
        agoText(DateTime(2026, 11, 20, 15, 40), now: now),
        'on 20 Nov 2026',
      );
    });

    test('a long period is drawn as weeks that add up to the same total', () {
      final pts = [for (final p in points(90, (i) => 1)) Point.fromJson(p)];
      final weeks = bucketPoints(pts);
      expect(weeks.length, 13);
      expect(weeks.fold<double>(0, (a, b) => a + b.value), 90);
      expect(weeks.last.value, 7);
      expect(weeks.last.tip, 'Week from 17 Nov');
      expect(bucketPoints(pts.sublist(60)).length, 30);
    });
  });
}
