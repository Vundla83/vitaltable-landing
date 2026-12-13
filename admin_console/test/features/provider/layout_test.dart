import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// The page at the three widths the mockup is checked at, light and dark,
/// in its busiest states. An overflow is reported as an exception.
void main() {
  for (final size in sizes) {
    for (final dark in [false, true]) {
      final name = '${size.width.toInt()} wide, ${dark ? 'dark' : 'light'}';

      testWidgets('fits at $name', (tester) async {
        final c = await pumpProvider(tester, size: size, status: 'covered');
        if (dark) await goDark(tester, c);
        expect(tester.takeException(), isNull);
        for (final id in ['claude', 'openai', 'cloudflare', 'gemini']) {
          await selectProvider(tester, id);
          expect(tester.takeException(), isNull, reason: id);
        }
        expect(
          Theme.of(
            tester.element(find.text('Plans are written by')),
          ).brightness,
          dark ? Brightness.dark : Brightness.light,
        );
      });

      testWidgets('Cloudflare over its allowance, key editor open, at $name', (
        tester,
      ) async {
        final c = await pumpProvider(
          tester,
          size: size,
          at: '/provider?sel=cloudflare',
          state: providersState(
            neurons: 'over',
            spend: 21.5,
            providers: [
              provider('claude', testOk: false),
              provider('gemini', testOk: false, errorKind: 'unreachable'),
              provider('openai', last4: null),
              provider('cloudflare', active: true),
            ],
          ),
          status: 'down',
        );
        if (dark) await goDark(tester, c);
        await tap(tester, button('Replace key'));
        await tap(tester, button('Test and save key'));
        expect(tester.takeException(), isNull);
        await selectProvider(tester, 'gemini');
        expect(tester.takeException(), isNull);
        await tap(tester, button('Remove'));
        expect(find.text('Remove the Gemini key?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the list sits beside the detail when wide', (tester) async {
    await pumpProvider(tester, size: const Size(1366, 900));
    expect(
      tester.getTopLeft(providerItem('claude')).dx,
      lessThan(tester.getTopLeft(find.text('By Google')).dx),
    );
    expect(
      tester.getTopLeft(providerItem('gemini')).dy,
      greaterThan(tester.getTopLeft(providerItem('claude')).dy),
    );
  });

  testWidgets('at 768 the providers run across, above the detail', (
    tester,
  ) async {
    await pumpProvider(tester, size: const Size(768, 900));
    expect(
      tester.getTopLeft(providerItem('gemini')).dy,
      tester.getTopLeft(providerItem('claude')).dy,
    );
    expect(
      tester.getTopLeft(find.text('By Google')).dy,
      greaterThan(tester.getBottomLeft(providerItem('claude')).dy),
    );
  });
}
