import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/settings/settings_widgets.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// The page at the three widths the mockup is checked at, light and dark,
/// in its busiest states. An overflow is reported as an exception.
void main() {
  for (final size in sizes) {
    for (final dark in [false, true]) {
      final name = '${size.width.toInt()} wide, ${dark ? 'dark' : 'light'}';

      testWidgets('fits at $name', (tester) async {
        final s = await pumpSettings(tester, size: size);
        if (dark) await goDark(tester, s.console);
        expect(tester.takeException(), isNull);
        expect(
          Theme.of(
            tester.element(find.text('Free plans for new users')),
          ).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
      });

      testWidgets('edits, errors, a conflict and the dialogs fit at $name', (
        tester,
      ) async {
        final s = await pumpSettings(
          tester,
          size: size,
          handlers: {
            'settings.save': (p) =>
                throw const ApiFailure('conflict', 'Changed.', {
                  'conflicts': [
                    {
                      'key': 'timeout',
                      'theirs': 90,
                      'theirs_by': 'Dana Okafor',
                      'version': 2,
                    },
                  ],
                }),
          },
        );
        if (dark) await goDark(tester, s.console);
        await setText(tester, 'timeout', '75');
        await setText(tester, 'annMsg', 'w' * 120);
        await flip(tester, 'annOn');
        await flip(tester, 'maint');
        await setText(
          tester,
          'termsUrl',
          'https://example.com/${'long-path/' * 20}',
        );
        expect(tester.takeException(), isNull);

        await review(tester);
        expect(find.text('Save 5 changes?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, button('Save 5 changes'));
        expect(find.byType(SettingConflictBox), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Problems on top, with the save bar showing its error line.
        await setText(tester, 'rcPackage', 'not valid');
        await setText(tester, 'minVersion', '9.9.9');
        expect(
          find.text('Choose which value to keep before saving'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('label and control sit side by side when wide', (tester) async {
    await pumpSettings(tester, size: const Size(1366, 900));
    await showSetting(tester, 'timeout');
    expect(
      tester.getTopLeft(input('timeout')).dx,
      greaterThan(tester.getTopRight(find.text('Give up after')).dx),
    );
  });

  testWidgets('label sits above its control at 768 and 375', (tester) async {
    for (final size in const [Size(768, 900), Size(375, 800)]) {
      await pumpSettings(tester, size: size);
      await showSetting(tester, 'timeout');
      expect(
        tester.getTopLeft(input('timeout')).dy,
        greaterThan(tester.getBottomLeft(find.text('Give up after')).dy),
        reason: '$size',
      );
    }
  });
}
