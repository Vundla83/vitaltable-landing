import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/settings/setting_defs.dart';
import 'package:vt_admin/features/settings/settings_page.dart';
import 'package:vt_admin/features/settings/settings_widgets.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// A 409 for "Give up after": Dana saved 90 while this person was editing.
ApiFailure timeoutConflict({String by = 'Dana Okafor'}) =>
    ApiFailure('conflict', 'Someone else changed these settings.', {
      'conflicts': [
        {'key': 'timeout', 'theirs': 90, 'theirs_by': by, 'version': 2},
      ],
    });

void main() {
  group('page states', () {
    testWidgets('normal: sections, labels, tags, help and who changed what', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      expect(find.text(SettingsPage.liveNote), findsOneWidget);
      expect(find.text('Free plans for new users'), findsOneWidget);

      // Tags and "last changed" lines, counted across every section.
      var firstPlan = 0, console = 0, risk = 0, live = 0, changed = 0;
      for (final section in settingSections) {
        if (section.id == emailSectionId) continue;
        s.console.router.go('/settings?section=${section.id}');
        await settle(tester);
        firstPlan += find
            .text("People who haven't made a plan yet")
            .evaluate()
            .length;
        console += find.text('Console only').evaluate().length;
        risk += find.text('Live, can lock people out').evaluate().length;
        live += find.text('Live').evaluate().length;
        changed += find
            .text('Last changed by Maya Lindqvist, 12 days ago')
            .evaluate()
            .length;
      }
      expect(firstPlan, 1);
      expect(console, 1);
      expect(risk, 4);
      expect(live, 12);
      expect(changed, 18);
      expect(find.text('New sign-ups only'), findsNothing);

      // Values.
      await showSetting(tester, 'freePlans');
      expect(textOf(tester, 'freePlans'), '3');
      expect(isOn(tester, 'shareProOnly'), isTrue);
      await showSetting(tester, 'timeout');
      expect(textOf(tester, 'timeout'), '60');
      expect(find.text('seconds'), findsOneWidget);
      expect(find.text('a month'), findsOneWidget);
      expect(find.text('66 of 160 characters'), findsOneWidget);
      await showSetting(tester, 'termsUrl');
      expect(textOf(tester, 'termsUrl'), 'https://example.com/terms');

      // latestVersion is not a field; it feeds the help text.
      await showSetting(tester, 'maint');
      expect(isOn(tester, 'maint'), isFalse);
      expect(find.text('"Please update" message'), findsOneWidget);
      expect(input('latestVersion'), findsNothing);
      expect(
        find.text(
          'People on an older version are asked to update before they can '
          'carry on. The newest version in the stores is 2.0.0.',
        ),
        findsOneWidget,
      );
      expect(
        textHas('only reach people on app version 2.0.0 or later'),
        findsOneWidget,
      );
      await showSetting(tester, 'annMsg');
      expect(find.text('0 of 120 characters'), findsOneWidget);

      // Nothing to save yet.
      expect(find.byType(AcSaveBar), findsNothing);
      expect(s.unload.isActive, isFalse);
      expect(s.console.container.read(leaveGuardProvider), isNull);
      expect(s.api.count('settings.save'), 0);
    });

    testWidgets('the newest version comes from the server', (tester) async {
      await pumpSettings(tester, settings: settingsJson(latest: '2.3.0'));
      await showSetting(tester, 'minVersion');
      expect(
        textHas('The newest version in the stores is 2.3.0.'),
        findsOneWidget,
      );
      await setText(tester, 'minVersion', '2.2.0');
      expect(textHas('Everyone would be locked out'), findsNothing);
      await setText(tester, 'minVersion', '2.3.1');
      expect(
        find.text(
          'This is newer than the newest version in the stores (2.3.0). '
          'Everyone would be locked out.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('loading shows the skeleton', (tester) async {
      final gate = Completer<void>();
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.get': (p) async {
            await gate.future;
            return settingsJson();
          },
        },
      );
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      expect(find.text('Free plans for new users'), findsNothing);
      gate.complete();
      await settle(tester);
      expect(find.text('Free plans for new users'), findsOneWidget);
      expect(s.api.count('settings.get'), 1);
    });

    testWidgets('a failed load offers Try again', (tester) async {
      final s = await pumpSettings(
        tester,
        handlers: {'settings.get': (p) => throw const ApiFailure.notSent()},
      );
      expect(find.text(AcPageState.errorTitle), findsOneWidget);
      s.api.handlers['settings.get'] = (p) => settingsJson();
      await tap(tester, button('Try again'));
      expect(find.text('Free plans for new users'), findsOneWidget);
    });

    testWidgets('unauthenticated re-checks the session', (tester) async {
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.get': (p) =>
              throw const ApiFailure('unauthenticated', 'Sign in.'),
        },
      );
      expect(s.console.auth.signedIn, isFalse);
    });

    testWidgets('maintenance mode on puts a dot on the navigation', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        settings: settingsJson(values: {'maint': true}),
      );
      expect(
        s.console.container.read(navAttentionProvider)['/settings'],
        'bad',
      );
      await showSetting(tester, 'maint');
      expect(find.text(MaintenancePreview.onNote), findsOneWidget);
    });
  });

  group('editing', () {
    testWidgets('a change is marked, counted and can be undone', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      expect(textHas('Not saved yet. Was: 60 seconds.'), findsOneWidget);
      expect(find.text('1 unsaved change'), findsOneWidget);
      expect(s.unload.isActive, isTrue);
      expect(s.console.container.read(leaveGuardProvider), isNotNull);

      await flip(tester, 'shareProOnly');
      expect(isOn(tester, 'shareProOnly'), isFalse);
      expect(textHas('Not saved yet. Was: On.'), findsOneWidget);
      expect(find.text('2 unsaved changes'), findsOneWidget);

      // Each section shows its own Undo.
      await tap(tester, find.text('Undo'));
      expect(isOn(tester, 'shareProOnly'), isTrue);
      await showSetting(tester, 'timeout');
      await tap(tester, find.text('Undo'));
      expect(textOf(tester, 'timeout'), '60');
      expect(find.byType(AcSaveBar), findsNothing);
      expect(find.text('Undo'), findsNothing);
      expect(s.unload.isActive, isFalse);
      expect(s.console.container.read(leaveGuardProvider), isNull);
    });

    testWidgets('typing the saved value back is not a change', (tester) async {
      await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      await setText(tester, 'timeout', '60');
      expect(find.byType(AcSaveBar), findsNothing);
    });

    testWidgets('each kind of field shows the server\'s message', (
      tester,
    ) async {
      await pumpSettings(tester);
      const cases = {
        'freePlans': ('21', 'Enter a whole number from 0 to 20'),
        'timeout': ('121', 'Enter a whole number from 20 to 120'),
        'attempts': ('0', 'Enter a whole number from 1 to 4'),
        'dailyCap': ('', 'Enter a whole number from 1 to 50'),
        'spendWarn': ('abc', 'Enter a whole number from 1 to 9999'),
        'termsUrl': (
          'example.com/terms',
          'Enter a full web address that starts with https://',
        ),
        'supportEmail': (
          'help.example.com',
          'Enter an email address, like help@example.com',
        ),
        'maintMsg': ('', 'Write the message people will see'),
        'minVersion': ('2.0', 'Use three numbers with dots, like 2.0.0'),
        'rcPackage': (
          'rc monthly',
          'Use letters, numbers, dots, dashes and underscores only, with no '
              'spaces',
        ),
      };
      for (final e in cases.entries) {
        final (text, message) = e.value;
        await setText(tester, e.key, text);
        expect(find.text(message), findsOneWidget, reason: e.key);
        await tap(tester, find.text('Undo'));
        expect(find.text(message), findsNothing, reason: e.key);
      }
    });

    testWidgets('a version above the newest would lock everyone out', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'minVersion', '2.0.1');
      expect(
        find.text(
          'This is newer than the newest version in the stores (2.0.0). '
          'Everyone would be locked out.',
        ),
        findsOneWidget,
      );
      expect(find.text('Fix 1 problem before saving'), findsOneWidget);
      await review(tester);
      expect(textHas('Save 1 change?'), findsNothing);
      expect(s.api.count('settings.save'), 0);
    });

    testWidgets('turning the announcement on needs its text', (tester) async {
      await pumpSettings(tester);
      await flip(tester, 'annOn');
      expect(
        find.text('Write the announcement, or turn it off'),
        findsOneWidget,
      );
      expect(find.text('Fix 1 problem before saving'), findsOneWidget);
      await setText(tester, 'annMsg', 'New recipes this week.');
      expect(find.text('Write the announcement, or turn it off'), findsNothing);
      expect(find.text('22 of 120 characters'), findsOneWidget);
      expect(find.text('2 unsaved changes'), findsOneWidget);
    });

    testWidgets('a textarea stops at its limit and counts as you type', (
      tester,
    ) async {
      await pumpSettings(tester);
      await setText(tester, 'annMsg', 'a' * 150);
      expect(textOf(tester, 'annMsg').length, 120);
      expect(find.text('120 of 120 characters'), findsOneWidget);
    });

    testWidgets('the announcement preview follows what is typed', (
      tester,
    ) async {
      await pumpSettings(tester);
      await showSetting(tester, 'annMsg');
      const banner = ValueKey('announcement-preview');
      expect(find.byKey(banner), findsNothing);
      expect(find.text(AnnouncementPreview.hiddenNote), findsOneWidget);
      await setText(tester, 'annMsg', 'New recipes this week.');
      // Still off: nothing shows.
      expect(find.byKey(banner), findsNothing);
      await flip(tester, 'annOn');
      expect(
        find.descendant(
          of: find.byKey(banner),
          matching: find.text('New recipes this week.'),
        ),
        findsOneWidget,
      );
      expect(find.text(AnnouncementPreview.showingNote), findsOneWidget);
    });

    testWidgets('the maintenance preview follows what is typed', (
      tester,
    ) async {
      await pumpSettings(tester);
      await showSetting(tester, 'maint');
      const message = ValueKey('maintenance-preview');
      expect(find.text("We'll be back soon"), findsOneWidget);
      expect(find.text(MaintenancePreview.offNote), findsOneWidget);
      await setText(tester, 'maintMsg', 'Back at 9.');
      expect(tester.widget<Text>(find.byKey(message)).data, 'Back at 9.');
      await flip(tester, 'maint');
      expect(find.text(MaintenancePreview.onNote), findsOneWidget);
    });

    testWidgets('Discard drops every edit', (tester) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      await flip(tester, 'maint');
      await tap(tester, button('Discard'));
      expect(find.text('Changes discarded.'), findsOneWidget);
      expect(isOn(tester, 'maint'), isFalse);
      await showSetting(tester, 'timeout');
      expect(textOf(tester, 'timeout'), '60');
      expect(find.byType(AcSaveBar), findsNothing);
      expect(s.unload.isActive, isFalse);
      expect(s.api.count('settings.save'), 0);
    });
  });

  group('review and save', () {
    testWidgets('lists each change, sends only those, then refreshes', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        settings: settingsJson(versions: {'timeout': 4}),
        handlers: {
          'settings.save': (p) => [
            for (final row in settingsJson(
              values: {'timeout': 75, 'supportEmail': ''},
              versions: {'timeout': 5, 'supportEmail': 2},
            ))
              if (row['key'] == 'timeout')
                {
                  ...row,
                  'updated_by': 'Dana Okafor',
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                }
              else
                row,
          ],
        },
      );
      await setText(tester, 'timeout', '75');
      await setText(tester, 'supportEmail', '');
      await review(tester);

      expect(find.text('Save 2 changes?'), findsOneWidget);
      expect(textHas('60 seconds becomes 75 seconds'), findsOneWidget);
      expect(textHas('help@example.com becomes (empty)'), findsOneWidget);
      // Nothing risky here.
      expect(textHas('can stop people using the app'), findsNothing);
      await tap(tester, button('Keep editing'));
      expect(s.api.count('settings.save'), 0);
      await showSetting(tester, 'timeout');
      expect(textOf(tester, 'timeout'), '75');

      await review(tester);
      await tap(tester, button('Save 2 changes'));
      expect(s.lastChanges, [
        {'key': 'supportEmail', 'value': '', 'version': 1},
        {'key': 'timeout', 'value': 75, 'version': 4},
      ]);
      expect(find.text(SettingsPage.savedMessage), findsOneWidget);
      expect(find.byType(AcSaveBar), findsNothing);
      expect(find.text('Undo'), findsNothing);
      expect(textOf(tester, 'timeout'), '75');
      expect(find.text('Last changed by Dana Okafor, today'), findsOneWidget);
      expect(s.unload.isActive, isFalse);
      expect(s.console.container.read(leaveGuardProvider), isNull);

      // The next save carries the new version.
      await setText(tester, 'timeout', '80');
      await review(tester);
      await tap(tester, button('Save 1 change'));
      expect(s.lastChanges, [
        {'key': 'timeout', 'value': 80, 'version': 5},
      ]);
    });

    testWidgets('turning maintenance mode on is a danger', (tester) async {
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.save': (p) => settingsJson(values: {'maint': true}),
        },
      );
      await flip(tester, 'maint');
      await review(tester);
      expect(find.text('Save 1 change?'), findsOneWidget);
      expect(textHas('Off becomes On'), findsOneWidget);
      expect(textHas('This turns maintenance mode on.'), findsOneWidget);
      expect(
        textHas('Nobody will be able to use the app until you turn it off'),
        findsOneWidget,
      );
      expect(
        tester.widget<AcButton>(button('Save 1 change')).kind,
        AcButtonKind.danger,
      );
      await tap(tester, button('Save 1 change'));
      expect(s.lastChanges, [
        {'key': 'maint', 'value': true, 'version': 1},
      ]);
      expect(
        s.console.container.read(navAttentionProvider)['/settings'],
        'bad',
      );
    });

    testWidgets('one risky change is called out', (tester) async {
      await pumpSettings(tester);
      await setText(tester, 'rcPackage', 'rc_annual');
      await review(tester);
      expect(
        textHas(
          'One of these can stop people using the app or buying Pro if the '
          'value is wrong. Check it carefully.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('several risky changes are called out', (tester) async {
      await pumpSettings(
        tester,
        settings: settingsJson(values: {'maint': true}),
      );
      await setText(tester, 'rcPackage', 'rc_annual');
      await setText(tester, 'minVersion', '2.0.0');
      // Turning maintenance off is risky, not the danger case.
      await flip(tester, 'maint');
      await review(tester);
      expect(
        textHas(
          'Some of these can stop people using the app or buying Pro if the '
          'value is wrong. Check them carefully.',
        ),
        findsOneWidget,
      );
      expect(textHas('This turns maintenance mode on.'), findsNothing);
    });

    testWidgets('a problem blocks the review and is brought into view', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'rcPackage', 'rc monthly');
      await setText(tester, 'timeout', '5');
      expect(find.text('Fix 2 problems before saving'), findsOneWidget);
      await review(tester);
      expect(textHas('Save 2 changes?'), findsNothing);
      expect(s.api.count('settings.save'), 0);
      // Focus went to the first problem.
      expect(
        tester.widget<EditableText>(input('timeout')).focusNode.hasFocus,
        isTrue,
      );
    });

    testWidgets('400 invalid: the server\'s messages land on the fields', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.save': (p) => throw const ApiFailure(
            'invalid',
            "Some values can't be saved, so nothing was saved.",
            {
              'errors': [
                {
                  'key': 'timeout',
                  'message': 'Enter a whole number from 20 to 90',
                },
                {
                  'key': 'rcPackage',
                  'message': 'RevenueCat has no such package',
                },
              ],
            },
          ),
        },
      );
      await setText(tester, 'timeout', '100');
      await setText(tester, 'rcPackage', 'rc_annual');
      await review(tester);
      await tap(tester, button('Save 2 changes'));

      expect(find.text('Save 2 changes?'), findsNothing);
      expect(find.text('Fix 2 problems before saving'), findsOneWidget);
      // Edits are kept, each with its message, in its own section.
      await showSetting(tester, 'timeout');
      expect(find.text('Enter a whole number from 20 to 90'), findsOneWidget);
      expect(textOf(tester, 'timeout'), '100');
      await showSetting(tester, 'rcPackage');
      expect(find.text('RevenueCat has no such package'), findsOneWidget);
      expect(textOf(tester, 'rcPackage'), 'rc_annual');
      // Still blocked until the fields are edited.
      await review(tester);
      expect(s.api.count('settings.save'), 1);

      await setText(tester, 'timeout', '80');
      expect(find.text('Enter a whole number from 20 to 90'), findsNothing);
      expect(find.text('Fix 1 problem before saving'), findsOneWidget);
    });

    testWidgets('400 invalid with no field named shows in the dialog', (
      tester,
    ) async {
      await pumpSettings(
        tester,
        handlers: {
          'settings.save': (p) =>
              throw const ApiFailure('invalid', 'There is nothing to save.'),
        },
      );
      await setText(tester, 'timeout', '75');
      await review(tester);
      await tap(tester, button('Save 1 change'));
      expect(find.text('There is nothing to save.'), findsOneWidget);
      expect(find.text('Save 1 change?'), findsOneWidget);
    });

    testWidgets('any other failure keeps the edits and offers Try again', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        handlers: {'settings.save': (p) => throw const ApiFailure.notSent()},
      );
      await setText(tester, 'timeout', '75');
      await review(tester);
      await tap(tester, button('Save 1 change'));
      expect(
        find.text('${SettingsPage.saveFailed}$nothingChanged'),
        findsOneWidget,
      );
      expect(find.text('Save 1 change?'), findsOneWidget);
      expect(textOf(tester, 'timeout'), '75');
      expect(s.unload.isActive, isTrue);

      s.api.handlers['settings.save'] = (p) =>
          settingsJson(values: {'timeout': 75}, versions: {'timeout': 2});
      await tap(tester, button('Try again'));
      expect(find.text('Save 1 change?'), findsNothing);
      expect(find.text(SettingsPage.savedMessage), findsOneWidget);
      expect(s.api.count('settings.save'), 2);
    });

    testWidgets('a server error re-checks the session when it must', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.save': (p) =>
              throw const ApiFailure('mfa_required', 'Finish two-step.'),
        },
      );
      await setText(tester, 'timeout', '75');
      await review(tester);
      await tester.tap(button('Save 1 change'));
      await tester.pump();
      expect(s.console.auth.calls, contains('refresh'));
      await settle(tester);
    });
  });

  group('conflict (Review Focus 3)', () {
    Future<SettingsConsole> conflicted(
      WidgetTester tester, {
      String by = 'Dana Okafor',
    }) async {
      final s = await pumpSettings(
        tester,
        handlers: {'settings.save': (p) => throw timeoutConflict(by: by)},
      );
      await setText(tester, 'timeout', '75');
      await flip(tester, 'shareProOnly');
      await review(tester);
      await tap(tester, button('Save 2 changes'));
      return s;
    }

    testWidgets('the box says who, what it was, theirs and yours', (
      tester,
    ) async {
      final s = await conflicted(tester);
      expect(find.text('Save 2 changes?'), findsNothing);
      expect(find.byType(SettingConflictBox), findsOneWidget);
      expect(
        textHas(
          'Dana Okafor changed this a moment ago, while you were editing. It '
          'was 60 seconds when you started. Dana saved 90 seconds. You have '
          '75 seconds, not saved yet. Choose which to keep.',
        ),
        findsOneWidget,
      );
      expect(button('Keep mine'), findsOneWidget);
      expect(button("Use Dana's (90 seconds)"), findsOneWidget);
      // Nothing was saved, so both edits are still pending.
      expect(find.text('2 unsaved changes'), findsOneWidget);
      expect(
        find.text('Choose which value to keep before saving'),
        findsOneWidget,
      );
      await showSetting(tester, 'shareProOnly');
      expect(isOn(tester, 'shareProOnly'), isFalse);

      // Saving is blocked until a choice is made.
      await review(tester);
      expect(textHas('Save 2 changes?'), findsNothing);
      expect(s.api.count('settings.save'), 1);

      // The box follows further typing.
      await setText(tester, 'timeout', '70');
      expect(textHas('You have 70 seconds, not saved yet.'), findsOneWidget);
    });

    testWidgets('"Keep mine" saves over theirs with the new version', (
      tester,
    ) async {
      final s = await conflicted(tester);
      await tap(tester, button('Keep mine'));
      expect(find.byType(SettingConflictBox), findsNothing);
      expect(
        find.text("Keeping your value. It replaces Dana's when you save."),
        findsOneWidget,
      );
      expect(textOf(tester, 'timeout'), '75');
      // Theirs is now the saved value this edit is measured against.
      expect(textHas('Not saved yet. Was: 90 seconds.'), findsOneWidget);
      expect(find.text('Last changed by Dana Okafor, today'), findsOneWidget);
      expect(find.text('2 unsaved changes'), findsOneWidget);

      s.api.handlers['settings.save'] = (p) => settingsJson(
        values: {'timeout': 75, 'shareProOnly': false},
        versions: {'timeout': 3, 'shareProOnly': 2},
      );
      await review(tester);
      expect(textHas('90 seconds becomes 75 seconds'), findsOneWidget);
      await tap(tester, button('Save 2 changes'));
      expect(s.lastChanges, [
        {'key': 'shareProOnly', 'value': false, 'version': 1},
        {'key': 'timeout', 'value': 75, 'version': 2},
      ]);
      expect(find.text(SettingsPage.savedMessage), findsOneWidget);
    });

    testWidgets('"Use theirs" drops this edit and keeps the others', (
      tester,
    ) async {
      final s = await conflicted(tester);
      await tap(tester, button("Use Dana's (90 seconds)"));
      expect(find.byType(SettingConflictBox), findsNothing);
      expect(find.text("Using Dana's value."), findsOneWidget);
      expect(textOf(tester, 'timeout'), '90');
      expect(find.text('1 unsaved change'), findsOneWidget);

      s.api.handlers['settings.save'] = (p) => settingsJson(
        values: {'timeout': 90, 'shareProOnly': false},
        versions: {'timeout': 2, 'shareProOnly': 2},
      );
      await review(tester);
      await tap(tester, button('Save 1 change'));
      expect(s.lastChanges, [
        {'key': 'shareProOnly', 'value': false, 'version': 1},
      ]);
    });

    testWidgets('Discard takes theirs too', (tester) async {
      await conflicted(tester);
      await tap(tester, button('Discard'));
      expect(find.byType(SettingConflictBox), findsNothing);
      expect(textOf(tester, 'timeout'), '90');
      await showSetting(tester, 'shareProOnly');
      expect(isOn(tester, 'shareProOnly'), isTrue);
      expect(find.byType(AcSaveBar), findsNothing);
    });

    testWidgets('when the server cannot say who', (tester) async {
      await conflicted(tester, by: '');
      expect(
        textHas('Another admin changed this a moment ago'),
        findsOneWidget,
      );
      expect(textHas('They saved 90 seconds.'), findsOneWidget);
      await tap(tester, button('Use theirs (90 seconds)'));
      expect(find.text('Using their value.'), findsOneWidget);
    });
  });

  group('unsaved-changes guard', () {
    testWidgets('navigating away asks first; staying keeps the edits', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      await flip(tester, 'maint');
      await tester.tap(find.text('Users'));
      await settle(tester);
      expect(find.text('Leave without saving?'), findsOneWidget);
      expect(
        find.text(
          'You have 2 unsaved changes in App settings. If you leave now, '
          'they will be lost.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Stay on App settings'));
      expect(s.path, '/settings');
      await showSetting(tester, 'timeout');
      expect(textOf(tester, 'timeout'), '75');
      expect(find.text('2 unsaved changes'), findsOneWidget);
    });

    testWidgets('leaving discards, and the guards are taken down', (
      tester,
    ) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      await tester.tap(find.text('Users'));
      await settle(tester);
      expect(
        find.text(
          'You have 1 unsaved change in App settings. If you leave now, it '
          'will be lost.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Leave and discard'));
      expect(s.path, '/users');
      expect(s.unload.isActive, isFalse);
      expect(s.console.container.read(leaveGuardProvider), isNull);
      expect(s.api.count('settings.save'), 0);

      // Coming back starts clean.
      s.console.router.go('/settings');
      await settle(tester);
      await showSetting(tester, 'timeout');
      expect(textOf(tester, 'timeout'), '60');
      expect(find.byType(AcSaveBar), findsNothing);
    });

    testWidgets('signing out asks first', (tester) async {
      final s = await pumpSettings(tester);
      await setText(tester, 'timeout', '75');
      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      expect(find.text('Leave without saving?'), findsOneWidget);
      expect(
        find.text(
          'You have 1 unsaved change in App settings. If you sign out now, '
          'it will be lost.',
        ),
        findsOneWidget,
      );
      await tap(tester, button('Stay on App settings'));
      expect(s.console.auth.signedIn, isTrue);
      expect(s.path, '/settings');

      await tester.tap(find.byTooltip('Sign out'));
      await settle(tester);
      await tap(tester, button('Sign out and discard'));
      expect(s.console.auth.signedIn, isFalse);
      expect(s.unload.isActive, isFalse);
    });

    testWidgets('with nothing changed nobody is asked', (tester) async {
      final s = await pumpSettings(tester);
      await tester.tap(find.text('Users'));
      await settle(tester);
      expect(find.text('Leave without saving?'), findsNothing);
      expect(s.path, '/users');
    });

    testWidgets('closing the tab: the browser guard follows the edits', (
      tester,
    ) async {
      final s = await pumpSettings(
        tester,
        handlers: {
          'settings.save': (p) =>
              settingsJson(values: {'timeout': 75}, versions: {'timeout': 2}),
        },
      );
      expect(s.unload.history, [false]);
      await setText(tester, 'timeout', '75');
      expect(s.unload.history, [false, true]);
      await review(tester);
      await tap(tester, button('Save 1 change'));
      expect(s.unload.history, [false, true, false]);
      await flip(tester, 'maint');
      expect(s.unload.isActive, isTrue);
      await flip(tester, 'maint');
      expect(s.unload.isActive, isFalse);
    });
  });
}
