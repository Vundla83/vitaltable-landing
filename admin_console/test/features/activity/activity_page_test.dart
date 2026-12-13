import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/app/app.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/fake/fake_admin_api.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/activity/activity_page.dart';
import 'package:vt_admin/features/activity/file_saver.dart';
import 'package:vt_admin/features/users/list_kit.dart';

import '../../helpers/pump.dart';
import '../users/support.dart';

/// Records what the page hands to the browser.
class FakeFileSaver implements FileSaver {
  final List<({String name, String text})> saved = [];

  @override
  void save(String name, String text) => saved.add((name: name, text: text));
}

late FakeFileSaver saver;

/// The console at the activity log, with the file download faked.
Future<Console> _log(
  WidgetTester tester, {
  String email = owner,
  String at = '/activity',
  Map<String, FakeHandler> handlers = const {},
  Size size = const Size(1366, 900),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final gateway = signedInAs(email);
  final api = FakeAdminApi(DemoBackend(gateway).handlers)
    ..handlers.addAll(handlers);
  saver = FakeFileSaver();
  final container = ProviderContainer(
    overrides: [
      authGatewayProvider.overrideWithValue(gateway),
      adminApiProvider.overrideWithValue(api),
      fileSaverProvider.overrideWithValue(saver),
    ],
  );
  addTearDown(container.dispose);
  final console = Console(container, gateway, api);
  console.router.go(at);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ConsoleApp()),
  );
  await settle(tester);
  return console;
}

Map<String, Object?> _entry(
  int n, {
  String who = 'Maya Lindqvist',
  String area = 'Settings',
  String? summary,
  Object? before,
  Object? after,
}) => {
  'id': 'log_$n',
  'at': '2026-11-20T10:00:00Z',
  'who': who,
  'area': area,
  'summary': summary ?? 'Entry $n',
  'before': before,
  'after': after,
};

Map<String, Object?> _page(List<Map<String, Object?>> rows, {int? total}) => {
  'rows': rows,
  'total': total ?? rows.length,
  'page': 1,
  'page_size': 20,
};

const _footer =
    ' Select an entry to see the detail. Deleted accounts are logged '
    "without the person's email address.";
const _giveUp = 'Changed "Give up after"';

Future<void> _chooseWho(WidgetTester tester, String name) async {
  await tap(tester, find.byType(DropdownButton<String>));
  await tap(tester, find.text(name).last);
}

Finder _segment(String text) => find.descendant(
  of: find.byType(AcSegmented<int>),
  matching: find.text(text),
);

void main() {
  group('the list', () {
    testWidgets('shows the newest entries with the mockup headings', (
      tester,
    ) async {
      final c = await _log(tester);
      expect(find.text('Activity log'), findsWidgets);
      expect(
        find.text(
          "Every change made in this console: who, what and when. Entries "
          "can't be edited or deleted.",
        ),
        findsOneWidget,
      );
      for (final h in ['When', 'Who', 'What changed', 'Area']) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(
        find.text(
          'Switched plan creation from Cloudflare Workers AI to Gemini',
        ),
        findsOneWidget,
      );
      expect(find.text('Showing 1 to 20 of 28.$_footer'), findsOneWidget);
      expect(c.api.count('activity.list'), 1);
      expectLast(c, 'activity.list', {'page': 1});
      expect(c.api.count('admins.list'), 1);
      expect(enabled(tester, 'Previous'), isFalse);
      expect(enabled(tester, 'Next'), isTrue);
      expect(enabled(tester, 'Download as a file'), isTrue);
    });

    testWidgets('shows the loading state until the answer arrives', (
      tester,
    ) async {
      final gate = Completer<void>();
      await _log(
        tester,
        handlers: {
          'activity.list': (p) async {
            await gate.future;
            return _page([_entry(1)]);
          },
        },
      );
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(button('Download as a file'), findsNothing);
      gate.complete();
      await settle(tester);
      expect(find.text('Entry 1'), findsOneWidget);
    });

    testWidgets('says so when nothing has been changed yet', (tester) async {
      await _log(tester, handlers: {'activity.list': (p) => _page([])});
      expect(find.text('No changes yet'), findsOneWidget);
      expect(
        find.text(
          'When someone changes a setting, replaces a key, switches '
          'provider, gives free plans or deletes an account, it is listed '
          'here.',
        ),
        findsOneWidget,
      );
      expect(button('Clear filters'), findsNothing);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      final c = await _log(
        tester,
        handlers: {'activity.list': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text("We couldn't load this page"), findsOneWidget);
      c.api.handlers['activity.list'] = (p) => _page([_entry(1)]);
      await tap(tester, button('Try again'));
      expect(find.text('Entry 1'), findsOneWidget);
      expect(find.text('Showing 1 to 1 of 1.$_footer'), findsOneWidget);
    });

    testWidgets('works when the list of admins cannot be loaded', (
      tester,
    ) async {
      await _log(
        tester,
        handlers: {'admins.list': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text('Showing 1 to 20 of 28.$_footer'), findsOneWidget);
      await tap(tester, find.text(_giveUp));
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('No longer an admin'), findsNothing);
      expect(find.textContaining('dana.okafor@example.com'), findsNothing);
    });

    testWidgets('a session that is no longer good enough is rechecked', (
      tester,
    ) async {
      final c = await _log(
        tester,
        handlers: {
          'activity.list': (p) =>
              throw const ApiFailure('mfa_required', 'Finish two-step.'),
        },
      );
      expect(c.auth.calls, contains("refresh"));
    });
  });

  group('filters', () {
    testWidgets('search waits for typing to pause', (tester) async {
      final c = await _log(tester);
      await tester.enterText(searchField(), 'maint');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(searchField(), 'maintenance');
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.api.count('activity.list'), 1);
      await settle(tester);
      expect(c.api.count('activity.list'), 2);
      expectLast(c, 'activity.list', {'q': 'maintenance', 'page': 1});
      expect(location(c), '/activity?q=maintenance');
      expect(find.text('Showing 1 to 2 of 2.$_footer'), findsOneWidget);
    });

    testWidgets('"changed by" lists the admins by name', (tester) async {
      final c = await _log(tester);
      await tap(tester, find.byType(DropdownButton<String>));
      for (final n in [
        'Everyone',
        'Maya Lindqvist',
        'Dana Okafor',
        'Tomás Rivera',
        'Priya Nair',
        'Elin Brandt',
      ]) {
        expect(find.text(n), findsWidgets, reason: n);
      }
      // People who have not accepted yet have no name to filter by.
      expect(find.text('sam.whitfield@example.com'), findsNothing);
      // Six choices in the open menu, plus the one showing in the box.
      expect(find.byType(DropdownMenuItem<String>), findsNWidgets(7));
      await tap(tester, find.text('Tomás Rivera').last);
      expectLast(c, 'activity.list', {'who': 'Tomás Rivera', 'page': 1});
      expect(Uri.parse(location(c)).queryParameters, {'who': 'Tomás Rivera'});
      expect(find.text('Showing 1 to 1 of 1.$_footer'), findsOneWidget);
      await _chooseWho(tester, 'Everyone');
      expect(location(c), '/activity');
    });

    testWidgets('area chips', (tester) async {
      final c = await _log(tester);
      for (final a in [
        'All areas',
        'Settings',
        'AI provider',
        'Users',
        'Admins',
      ]) {
        expect(chip(a), findsOneWidget, reason: a);
      }
      await tap(tester, chip('Users'));
      expectLast(c, 'activity.list', {'area': 'Users', 'page': 1});
      expect(location(c), '/activity?area=Users');
      expect(find.text('Showing 1 to 6 of 6.$_footer'), findsOneWidget);
      await tap(tester, chip('AI provider'));
      expectLast(c, 'activity.list', {'area': 'AI provider', 'page': 1});
      await tap(tester, chip('All areas'));
      expectLast(c, 'activity.list', {'page': 1});
    });

    testWidgets('time period', (tester) async {
      final c = await _log(tester);
      await tap(tester, _segment('Today'));
      expectLast(c, 'activity.list', {'days': 1, 'page': 1});
      expect(location(c), '/activity?days=1');
      expect(find.text('Showing 1 to 2 of 2.$_footer'), findsOneWidget);
      await tap(tester, _segment('7 days'));
      expectLast(c, 'activity.list', {'days': 7, 'page': 1});
      await tap(tester, _segment('30 days'));
      expectLast(c, 'activity.list', {'days': 30, 'page': 1});
      await tap(tester, _segment('90 days'));
      expectLast(c, 'activity.list', {'days': 90, 'page': 1});
      await tap(tester, _segment('All time'));
      expectLast(c, 'activity.list', {'page': 1});
      expect(location(c), '/activity');
    });

    testWidgets('paging, 20 to a page', (tester) async {
      final c = await _log(tester);
      await tap(tester, button('Next'));
      expectLast(c, 'activity.list', {'page': 2});
      expect(location(c), '/activity?page=2');
      expect(find.text('Showing 21 to 28 of 28.$_footer'), findsOneWidget);
      expect(enabled(tester, 'Next'), isFalse);
      await tap(tester, chip('Settings'));
      expectLast(c, 'activity.list', {'area': 'Settings', 'page': 1});
    });

    testWidgets('nothing matches, then Clear filters', (tester) async {
      final c = await _log(tester, at: '/activity?area=Users&days=7');
      await search(tester, 'zzz');
      expect(find.text('Nothing matches'), findsOneWidget);
      expect(find.text('No entries match these filters.'), findsOneWidget);
      await tap(tester, button('Clear filters'));
      expect(location(c), '/activity');
      expectLast(c, 'activity.list', {'page': 1});
      expect(tester.widget<EditableText>(searchField()).controller.text, '');
      expect(find.text('Showing 1 to 20 of 28.$_footer'), findsOneWidget);
    });

    testWidgets('the address restores every filter', (tester) async {
      final c = await _log(
        tester,
        at: '/activity?q=changed&who=Dana%20Okafor&area=Settings&days=90',
      );
      expectLast(c, 'activity.list', {
        'q': 'changed',
        'area': 'Settings',
        'who': 'Dana Okafor',
        'days': 90,
        'page': 1,
      });
      expect(
        tester.widget<EditableText>(searchField()).controller.text,
        'changed',
      );
      expect(
        tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .value,
        'Dana Okafor',
      );
      // Back to an earlier address shows that view again.
      c.router.go('/activity?area=Admins');
      await settle(tester);
      expectLast(c, 'activity.list', {'area': 'Admins', 'page': 1});
      expect(tester.widget<EditableText>(searchField()).controller.text, '');
    });

    testWidgets('someone who is no longer an admin can still be filtered on', (
      tester,
    ) async {
      final c = await _log(tester, at: '/activity?who=Old%20Admin');
      expectLast(c, 'activity.list', {'who': 'Old Admin', 'page': 1});
      expect(find.text('Old Admin'), findsOneWidget);
      expect(find.text('Nothing matches'), findsOneWidget);
    });
  });

  group('an entry', () {
    testWidgets('opens in place with before and after', (tester) async {
      await _log(tester);
      expect(find.text('Before'), findsNothing);
      await tap(tester, find.text(_giveUp));
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('45'), findsOneWidget);
      expect(find.text('After'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      expect(find.textContaining(', your local time'), findsOneWidget);
      expect(find.text('dana.okafor@example.com, Admin'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp('^${RegExp.escape(_giveUp)}\\. Entry number log_\\d+\\.\$'),
        ),
        findsOneWidget,
      );
      // Selecting it again closes it.
      await tap(tester, find.text(_giveUp));
      expect(find.text('Before'), findsNothing);
    });

    testWidgets('one at a time, and says when there are no values', (
      tester,
    ) async {
      await _log(tester);
      await tap(tester, find.text(_giveUp));
      await tap(tester, find.text('Gave liam.okeke@example.com 2 free plans'));
      expect(find.text('Before'), findsNothing);
      expect(find.text('tomas.rivera@example.com, Admin'), findsOneWidget);
      expect(
        find.textContaining(
          'Gave liam.okeke@example.com 2 free plans. This kind of change '
          'has no before and after values. Entry number ',
        ),
        findsOneWidget,
      );
    });

    testWidgets('switches read On and Off; a past admin is marked', (
      tester,
    ) async {
      await _log(
        tester,
        handlers: {
          'activity.list': (p) => _page([
            _entry(
              7,
              who: 'Someone Gone',
              summary: 'Turned "Maintenance mode" off',
              before: true,
              after: false,
            ),
          ]),
        },
      );
      await tap(tester, find.text('Turned "Maintenance mode" off'));
      expect(find.text('On'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('No longer an admin'), findsOneWidget);
      expect(
        find.text('Turned "Maintenance mode" off. Entry number log_7.'),
        findsOneWidget,
      );
    });

    testWidgets('closes when the page changes', (tester) async {
      await _log(tester);
      await tap(tester, find.text(_giveUp));
      await tap(tester, button('Next'));
      expect(find.text('Before'), findsNothing);
    });

    test('values in words', () {
      expect(logValue(null), 'Not set');
      expect(logValue(true), 'On');
      expect(logValue(false), 'Off');
      expect(logValue(45), '45');
      expect(
        logValue('https://example.com/privacy'),
        'https://example.com/privacy',
      );
      expect(logValue(''), 'Empty');
      expect(logValue({'value': 3}), '3');
      expect(logValue({'role': 'admin', 'on': true}), 'role: admin; on: On');
      expect(logValue(['a', 2]), 'a, 2');
    });
  });

  group('download', () {
    testWidgets('saves the server\'s CSV as a file and says so', (
      tester,
    ) async {
      final c = await _log(tester);
      await tap(tester, button('Download as a file'));
      expect(c.api.count('activity.export'), 1);
      expectLast(c, 'activity.export', <String, Object?>{});
      expect(saver.saved, hasLength(1));
      expect(saver.saved.single.name, 'vitaltable-activity-log.csv');
      expect(
        saver.saved.single.text,
        startsWith('﻿When,Who,Area,What,Before,After\r\n'),
      );
      expect(saver.saved.single.text.split('\r\n'), hasLength(29));
      expect(
        find.text(
          'Downloaded 28 entries. The file opens in Excel or Google Sheets.',
        ),
        findsOneWidget,
      );
      // The log is read again, since a download is itself logged.
      expect(c.api.count('activity.list'), 2);
    });

    testWidgets('sends the filters showing, without the page', (tester) async {
      final c = await _log(
        tester,
        at: '/activity?who=Tom%C3%A1s%20Rivera&area=Users&days=7&q=liam',
        email: admin,
      );
      await tap(tester, button('Download as a file'));
      expectLast(c, 'activity.export', {
        'q': 'liam',
        'area': 'Users',
        'who': 'Tomás Rivera',
        'days': 7,
      });
      expect(saver.saved.single.text.split('\r\n'), hasLength(2));
      expect(
        find.text(
          'Downloaded 1 entry. The file opens in Excel or Google Sheets.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a mark the server already sent is not doubled', (
      tester,
    ) async {
      await _log(
        tester,
        handlers: {
          'activity.export': (p) => {'csv': '﻿When,Who'},
        },
      );
      await tap(tester, button('Download as a file'));
      expect(saver.saved.single.text, '﻿When,Who');
    });

    testWidgets('a failure saves nothing and can be retried', (tester) async {
      final c = await _log(tester);
      final good = c.api.handlers['activity.export']!;
      c.api.handlers['activity.export'] = (p) =>
          throw const ApiFailure.notSent();
      await tap(tester, button('Download as a file'));
      expect(saver.saved, isEmpty);
      expect(
        find.text("We couldn't download the activity log."),
        findsOneWidget,
      );
      c.api.handlers['activity.export'] = good;
      await tester.tap(find.text('Try again'));
      await settle(tester);
      expect(c.api.count('activity.export'), 2);
      expect(saver.saved, hasLength(1));
      expect(enabled(tester, 'Download as a file'), isTrue);
    });
  });

  group('viewer', () {
    testWidgets('cannot download; can read and filter', (tester) async {
      final c = await _log(tester, email: viewer);
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
      expect(enabled(tester, 'Download as a file'), isFalse);
      expect(find.byTooltip(viewOnlyReason), findsOneWidget);
      for (final b in tester.widgetList<AcButton>(find.byType(AcButton))) {
        await tester.tap(button(b.label), warnIfMissed: false);
        await settle(tester);
      }
      await tap(tester, chip('Settings'));
      await tap(tester, _segment('30 days'));
      await tap(tester, find.text(_giveUp));
      expect(find.text('Before'), findsOneWidget);
      expect(writes(c), 0);
      expect(saver.saved, isEmpty);
    });
  });

  group('layout', () {
    for (final size in sizes) {
      for (final dark in [false, true]) {
        final name = '${size.width.toInt()} wide, ${dark ? 'dark' : 'light'}';
        testWidgets('fits $name', (tester) async {
          final c = await _log(tester, size: size);
          if (dark) await goDark(tester, c);
          expect(find.text(_giveUp), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, find.text(_giveUp));
          expect(find.text('Before'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, find.byType(DropdownButton<String>));
          expect(tester.takeException(), isNull);
          await tap(tester, find.text('Dana Okafor').last);
          await search(tester, 'zzz');
          expect(find.text('Nothing matches'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
