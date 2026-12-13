import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/features/admins/admins_page.dart';
import 'package:vt_admin/platform/browser.dart' as browser;

import '../../helpers/pump.dart';

void main() {
  for (final dark in [false, true]) {
    for (final width in [375.0, 768.0, 1366.0]) {
      final name = '$width wide, ${dark ? 'dark' : 'light'}';

      testWidgets('the Admins page fits at $name', (tester) async {
        browser.storageWrite('vt-admin-theme', dark ? 'dark' : 'light');
        addTearDown(browser.storageClear);
        await pumpConsole(
          tester,
          auth: signedInAs('maya@example.com'),
          at: '/admins',
          size: Size(width, 900),
        );
        expect(tester.takeException(), isNull);
        expect(
          Theme.of(tester.element(find.byType(AdminsPage))).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
        expect(find.text('Maya Lindqvist (you)'), findsOneWidget);
        expect(find.text('What each role can do'), findsOneWidget);

        // Stacked like the mockup at 720 and under; a table above it,
        // scrolling sideways when the five columns do not fit.
        final table = find.descendant(
          of: find.byType(AdminsPage),
          matching: find.byType(AcDataTable),
        );
        final sideways = find.ancestor(
          of: table.first,
          matching: find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.horizontal,
          ),
        );
        if (width <= 720) {
          expect(find.text('Person'), findsNothing);
          expect(find.text('Last signed in'), findsWidgets);
          expect(sideways, findsNothing);
        } else {
          expect(find.text('Person'), findsOneWidget);
          expect(sideways, width < 1024 ? findsOneWidget : findsNothing);
        }

        // Every dialog fits too.
        await tap(tester, button('Invite an admin'));
        expect(find.text('Send invite'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, button('Cancel'));

        await tap(tester, find.byKey(const ValueKey('transfer-open')));
        expect(find.text('Stay as owner'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, button('Stay as owner'));

        await tap(
          tester,
          find.byKey(const ValueKey('reset:tomas.rivera@example.com')),
        );
        expect(find.text('Reset two-step sign-in'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, button('Cancel'));

        await tap(
          tester,
          find.byKey(const ValueKey('remove:ravi.menon@example.com')),
        );
        expect(find.text('Cancel this invite?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, button('Keep invite'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('an Admin\'s and a Viewer\'s page fit a phone', (tester) async {
    for (final email in ['dana.okafor@example.com', 'priya.nair@example.com']) {
      await pumpConsole(
        tester,
        auth: signedInAs(email),
        at: '/admins',
        size: const Size(375, 800),
      );
      expect(find.text('What each role can do'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: email);
    }
  });

  testWidgets('small controls keep a 44-high target', (tester) async {
    await pumpConsole(
      tester,
      auth: signedInAs('maya@example.com'),
      at: '/admins',
    );
    for (final key in [
      'remove:dana.okafor@example.com',
      'reset:dana.okafor@example.com',
      'resend:sam.whitfield@example.com',
      'role:dana.okafor@example.com',
    ]) {
      expect(
        tester.getSize(find.byKey(ValueKey(key))).height,
        greaterThanOrEqualTo(44),
        reason: key,
      );
    }
  });
}
