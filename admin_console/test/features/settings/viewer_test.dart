import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/data/providers.dart';
import 'package:vt_admin/features/settings/setting_defs.dart';
import 'package:vt_admin/features/settings/settings_widgets.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// Review Focus 2: a Viewer sees every setting and can change none.
void main() {
  Future<SettingsConsole> asViewer(WidgetTester tester) => pumpSettings(
    tester,
    email: viewer,
    handlers: {
      'settings.save': (p) => throw const ApiFailure('forbidden', 'View only.'),
    },
  );

  testWidgets('everything is shown, read-only', (tester) async {
    final s = await asViewer(tester);
    expect(find.text(AcPage.viewOnlyText), findsOneWidget);
    var controls = 0, changed = 0;
    for (final section in settingSections) {
      if (section.id == emailSectionId) continue;
      s.console.router.go('/settings?section=${section.id}');
      await settle(tester);
      changed += find
          .text('Last changed by Maya Lindqvist, 12 days ago')
          .evaluate()
          .length;
      final inputs = tester.widgetList<SettingInput>(find.byType(SettingInput));
      final switches = tester.widgetList<SettingSwitch>(
        find.byType(SettingSwitch),
      );
      controls += inputs.length + switches.length;
      for (final i in inputs) {
        expect(i.enabled, isFalse, reason: i.settingKey);
      }
      for (final sw in switches) {
        expect(sw.onChanged, isNull, reason: sw.settingKey);
      }
      for (final f in tester.widgetList<TextField>(find.byType(TextField))) {
        expect(f.enabled, isFalse);
      }
    }
    expect(changed, 18);
    expect(controls, settingDefs.length, reason: 'every setting has a control');
    await showSetting(tester, 'timeout');
    expect(textOf(tester, 'timeout'), '60');
    expect(find.byType(AcSaveBar), findsNothing);
    expect(s.unload.isActive, isFalse);
  });

  testWidgets('tapping and typing everywhere changes and writes nothing', (
    tester,
  ) async {
    final s = await asViewer(tester);
    for (final def in settingDefs) {
      await showSetting(tester, def.key);
      if (def.type == SettingType.toggle) {
        final before = isOn(tester, def.key);
        final target = find.descendant(
          of: toggle(def.key),
          matching: find.byType(InkWell),
        );
        await tester.ensureVisible(target);
        await tester.tap(target, warnIfMissed: false);
        await settle(tester);
        expect(isOn(tester, def.key), before, reason: def.key);
      } else {
        final before = textOf(tester, def.key);
        await tester.ensureVisible(input(def.key));
        await tester.tap(input(def.key), warnIfMissed: false);
        await settle(tester);
        expect(textOf(tester, def.key), before, reason: def.key);
        expect(
          tester.widget<EditableText>(input(def.key)).readOnly ||
              !tester.widget<EditableText>(input(def.key)).focusNode.hasFocus,
          isTrue,
          reason: def.key,
        );
      }
    }
    expect(find.byType(AcSaveBar), findsNothing);
    expect(find.text('Undo'), findsNothing);
    expect(button('Review and save'), findsNothing);
    expect(button('Discard'), findsNothing);
    expect(s.api.count('settings.save'), 0);
    expect(s.console.container.read(leaveGuardProvider), isNull);

    // Nothing stands in the way of leaving.
    await tester.tap(find.text('Users'));
    await settle(tester);
    expect(find.text('Leave without saving?'), findsNothing);
    expect(s.path, '/users');
  });

  testWidgets('an Admin can edit and save', (tester) async {
    final s = await pumpSettings(
      tester,
      email: admin,
      handlers: {
        'settings.save': (p) =>
            settingsJson(values: {'timeout': 75}, versions: {'timeout': 2}),
      },
    );
    expect(find.text(AcPage.viewOnlyText), findsNothing);
    await setText(tester, 'timeout', '75');
    await review(tester);
    await tap(tester, button('Save 1 change'));
    expect(s.api.count('settings.save'), 1);
  });
}
