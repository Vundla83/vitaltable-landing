import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/settings/setting_defs.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// App settings in sections: one section on screen at a time, a list of
/// sections beside it (a "Section n of 7" button when narrow), and one
/// review and save for edits in any of them.
void main() {
  Finder sectionItem(String title) => find.descendant(
    of: find.byKey(const ValueKey('settings-sections')),
    matching: find.textContaining(title),
  );

  Future<void> openSection(WidgetTester tester, String title) async {
    await tester.tap(sectionItem(title).first);
    await settle(tester);
  }

  test('every setting belongs to exactly one section', () {
    final keys = [
      for (final s in settingSections) ...s.items.map((d) => d.key),
    ];
    expect(keys.toSet().length, keys.length);
    expect(keys.toSet(), settingDefs.map((d) => d.key).toSet());
    expect(sectionOf('timeout').id, 'limits');
    expect(sectionOf('rcPackage').id, 'subscription');
    expect(
      [for (final s in settingSections) s.id],
      [
        'plans',
        'links',
        'limits',
        'availability',
        'announcement',
        'subscription',
        'email',
      ],
    );
  });

  testWidgets('opens on the first section and lists all seven', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Free plans for new users'), findsOneWidget);
    expect(find.text('Give up after'), findsNothing);
    for (final title in [
      'In the app',
      'Connections, change with care',
      'Free plans and Pro',
      'Links and contact',
      'Plan creation limits',
      'App availability',
      'Announcement banner',
      'Subscription identifiers',
      'Email sending',
    ]) {
      expect(sectionItem(title), findsWidgets, reason: title);
    }
    expect(sectionItem('60 seconds, 2 tries, 10 plans a day'), findsOneWidget);
    expect(sectionItem('Open to everyone'), findsOneWidget);
    expect(sectionItem('premium, rc_monthly'), findsOneWidget);
  });

  testWidgets('a link opens one section; an unknown one opens the first', (
    tester,
  ) async {
    final s = await pumpSettings(tester);
    s.console.router.go('/settings?section=limits');
    await settle(tester);
    expect(find.text('Give up after'), findsOneWidget);
    expect(find.text('Free plans for new users'), findsNothing);

    s.console.router.go('/settings?section=nonsense');
    await settle(tester);
    expect(find.text('Free plans for new users'), findsOneWidget);
  });

  testWidgets('moving between sections keeps edits, asks nothing, and the '
      'list counts them', (tester) async {
    final s = await pumpSettings(tester);
    await openSection(tester, 'Plan creation limits');
    expect(s.console.router.state.uri.queryParameters['section'], 'limits');
    await setText(tester, 'timeout', '75');
    await openSection(tester, 'Announcement banner');
    expect(find.text('Leave without saving?'), findsNothing);
    expect(sectionItem('1 unsaved'), findsOneWidget);
    expect(find.text('1 unsaved change'), findsOneWidget);

    await openSection(tester, 'Plan creation limits');
    expect(textOf(tester, 'timeout'), '75');
  });

  testWidgets('one review lists changes from every section under its '
      'section, and saves them together', (tester) async {
    final s = await pumpSettings(
      tester,
      handlers: {
        'settings.save': (p) => settingsJson(
          values: {
            'timeout': 75,
            'annOn': true,
            'annMsg': 'New meals this week.',
          },
          versions: {'timeout': 2, 'annOn': 2, 'annMsg': 2},
        ),
      },
    );
    await setText(tester, 'timeout', '75');
    await flip(tester, 'annOn');
    await setText(tester, 'annMsg', 'New meals this week.');
    int count(String t) => find.text(t).evaluate().length;
    const titles = [
      'Plan creation limits',
      'Announcement banner',
      'Free plans and Pro',
    ];
    final before = [for (final t in titles) count(t)];
    await review(tester);
    expect(find.text('Save 3 changes?'), findsOneWidget);
    // Each section with a change is a heading in the dialog; others are not.
    expect(
      [for (final t in titles) count(t)],
      [before[0] + 1, before[1] + 1, before[2]],
    );
    await tap(tester, button('Save 3 changes'));
    expect([
      for (final c in s.lastChanges) (c! as Map)['key'],
    ], unorderedEquals(['timeout', 'annOn', 'annMsg']));
    expect(sectionItem('unsaved'), findsNothing);
  });

  testWidgets('a problem in another section is marked, and review goes to '
      'it', (tester) async {
    await pumpSettings(tester);
    await setText(tester, 'rcPackage', 'not valid');
    await setText(tester, 'timeout', '75');
    expect(sectionItem('1 problem'), findsOneWidget);
    expect(find.text('Package identifier'), findsNothing);
    await review(tester);
    expect(find.text('Package identifier'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets("someone else's save in another section opens that section", (
    tester,
  ) async {
    await pumpSettings(
      tester,
      handlers: {
        'settings.save': (p) => throw const ApiFailure('conflict', 'Changed.', {
          'conflicts': [
            {
              'key': 'annMsg',
              'theirs': 'Theirs',
              'theirs_by': 'Dana Okafor',
              'version': 2,
            },
          ],
        }),
      },
    );
    await setText(tester, 'annMsg', 'Mine');
    await setText(tester, 'timeout', '75');
    await review(tester);
    await tap(tester, button('Save 2 changes'));
    expect(find.text('Announcement text'), findsOneWidget);
  });

  testWidgets('maintenance mode on shows in the list', (tester) async {
    await pumpSettings(tester, settings: settingsJson(values: {'maint': true}));
    expect(sectionItem('Maintenance mode is on'), findsOneWidget);
  });

  testWidgets('Next and Previous walk the sections in order', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Previous'), findsNothing);
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Links and contact').last);
    await settle(tester);
    expect(find.text('Terms of use link'), findsOneWidget);
    await tester.ensureVisible(find.text('Previous'));
    await tester.tap(find.text('Free plans and Pro').last);
    await settle(tester);
    expect(find.text('Free plans for new users'), findsOneWidget);
  });

  testWidgets('narrow: a "Section 1 of 7" button opens the list in a sheet, '
      'and Esc closes it', (tester) async {
    await pumpSettings(tester, size: const Size(375, 800));
    expect(find.byKey(const ValueKey('settings-sections')), findsNothing);
    final open = find.textContaining('Section 1 of 7');
    expect(open, findsOneWidget);
    await tester.tap(open);
    await settle(tester);
    expect(sectionItem('Plan creation limits'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(sectionItem('Plan creation limits'), findsNothing);

    await tester.tap(open);
    await settle(tester);
    await openSection(tester, 'Plan creation limits');
    expect(find.text('Give up after'), findsOneWidget);
    expect(find.textContaining('Section 3 of 7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the current section is marked for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpSettings(tester);
    expect(
      tester.getSemantics(sectionItem('Free plans and Pro').first),
      isSemantics(isSelected: true, isButton: true),
    );
    handle.dispose();
  });
}
