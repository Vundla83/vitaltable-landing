import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/fake/demo_backend.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/admins/admins_page.dart';
import 'package:vt_admin/features/admins/admins_widgets.dart';

import '../../helpers/pump.dart';

/// Review Focus 2: a Viewer is shown no enabled control that changes
/// anything on the Admins page.
void main() {
  testWidgets('a Viewer sees everything and can change nothing', (
    tester,
  ) async {
    final c = await pumpConsole(
      tester,
      auth: signedInAs('priya.nair@example.com'),
      at: '/admins',
    );
    expect(find.text(AcPage.viewOnlyText), findsOneWidget);
    expect(find.text(AdminsPage.ownerOnlyBanner), findsNothing);

    // Everything is there to read.
    expect(find.text('Maya Lindqvist'), findsOneWidget);
    expect(find.text('Priya Nair (you)'), findsOneWidget);
    expect(find.text('Invite sent'), findsOneWidget);
    expect(find.text('Invite expired'), findsOneWidget);
    expect(find.text('What each role can do'), findsOneWidget);
    expect(find.text(RoleMatrix.footer), findsOneWidget);

    // Roles are pills, not selects, and there is no transfer panel.
    final page = find.byType(AdminsPage);
    expect(find.byType(AdminSelect<AdminRole>), findsNothing);
    expect(
      find.descendant(
        of: page,
        matching: find.byWidgetPredicate((w) => w is DropdownButton),
      ),
      findsNothing,
    );
    expect(find.text('Transfer ownership'), findsNothing);
    expect(find.byKey(const ValueKey('transfer-open')), findsNothing);

    // Every button on the page is off, and says why.
    final buttons = find.descendant(of: page, matching: find.byType(AcButton));
    final count = buttons.evaluate().length;
    expect(count, 12);
    for (final b in tester.widgetList<AcButton>(buttons)) {
      expect(b.onPressed, isNull, reason: b.label);
      expect(b.disabledReason, AdminsPage.viewOnly, reason: b.label);
    }

    // Tapping all of them, and every row, sends nothing.
    for (var i = 0; i < count; i++) {
      await tester.ensureVisible(buttons.at(i));
      await tester.tap(buttons.at(i), warnIfMissed: false);
      await settle(tester);
    }
    final pills = find.descendant(of: page, matching: find.byType(AcPill));
    for (var i = 0; i < pills.evaluate().length; i++) {
      await tester.ensureVisible(pills.at(i));
      await tester.tap(pills.at(i), warnIfMissed: false);
      await settle(tester);
    }
    expect(find.byType(EditableText), findsNothing);
    final writes = [
      for (final call in c.api.calls)
        if (adminActionRoles[call.action] != 'R' &&
            adminActionRoles[call.action] != 'P')
          call.action,
    ];
    expect(writes, isEmpty);
    expect({for (final x in c.api.calls) x.action}, {'me.get', 'admins.list'});
  });

  testWidgets('a Viewer is not offered the transfer dialog by its address', (
    tester,
  ) async {
    final c = await pumpConsole(
      tester,
      auth: signedInAs('priya.nair@example.com'),
      at: '/admins?transfer=1',
    );
    expect(find.text('Priya Nair (you)'), findsOneWidget);
    expect(find.text('Stay as owner'), findsNothing);
    expect(c.api.count('admins.transfer'), 0);
  });
}
