import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';
import 'package:vt_admin/features/provider/provider_widgets.dart';

import '../../helpers/pump.dart';
import 'support.dart';

/// Review Focus 2: a Viewer sees everything and can change nothing.
void main() {
  const writeLabels = {
    'Use for plans',
    'Replace key',
    'Add a key',
    'Remove',
    'Test connection',
    'Test and save key',
  };

  Future<Console> asViewer(WidgetTester tester, {String? at}) => pumpProvider(
    tester,
    email: viewer,
    at: at ?? '/provider',
    handlers: {
      for (final action in writeActions)
        action: (p) => throw const ApiFailure('forbidden', 'View only.'),
    },
  );

  testWidgets('everything is shown, with the view-only banner', (tester) async {
    await asViewer(tester);
    expect(find.text(AcPage.viewOnlyText), findsOneWidget);
    expect(find.text('Plans are written by'), findsOneWidget);
    expect(textHas('Key saved, ends in ••••7Q2m'), findsOneWidget);
    expect(find.text('412'), findsOneWidget);
  });

  testWidgets('no write control is enabled, on any provider', (tester) async {
    final c = await asViewer(tester);
    for (final id in ['claude', 'gemini', 'openai', 'cloudflare']) {
      await selectProvider(tester, id);
      final buttons = tester
          .widgetList<AcButton>(find.byType(AcButton))
          .where((b) => writeLabels.contains(b.label))
          .toList();
      expect(buttons, isNotEmpty, reason: id);
      for (final b in buttons) {
        expect(b.onPressed, isNull, reason: '$id: ${b.label}');
        expect(b.disabledReason, isNotNull, reason: '$id: ${b.label}');
      }
      expect(selectEnabled(tester, 'model-select'), isFalse, reason: id);
      expect(selectEnabled(tester, 'fallback-select'), isFalse, reason: id);
      // The key editor cannot be opened.
      expect(keyField(), findsNothing, reason: id);
    }
    expect(writes(c), 0);
  });

  testWidgets('tapping everything tappable writes nothing', (tester) async {
    final c = await asViewer(tester);
    for (final id in ['claude', 'gemini', 'openai', 'cloudflare']) {
      await selectProvider(tester, id);
      final labels = tester
          .widgetList<AcButton>(find.byType(AcButton))
          .map((b) => b.label)
          .where(writeLabels.contains)
          .toSet();
      for (final label in labels) {
        await tester.ensureVisible(button(label));
        await tester.tap(button(label), warnIfMissed: false);
        await settle(tester);
      }
      // A closed drop-down builds its items once; an open one builds a
      // second set in its menu.
      final items = find.byType(DropdownMenuItem<String>).evaluate().length;
      for (final key in ['fallback-select', 'model-select']) {
        await tester.ensureVisible(find.byKey(ValueKey(key)));
        await tester.tap(find.byKey(ValueKey(key)), warnIfMissed: false);
        await settle(tester);
      }
      expect(
        find.byType(DropdownMenuItem<String>).evaluate().length,
        items,
        reason: id,
      );
      for (final period in ['7 days', '30 days', 'Today']) {
        await tap(tester, find.text(period));
      }
    }
    expect(writes(c), 0);
    // Reading is still allowed.
    expect(c.api.count('providers.usage'), greaterThan(4));
    expect(find.byType(ProviderListItem), findsNWidgets(4));
  });

  testWidgets('an Admin can write', (tester) async {
    await pumpProvider(tester, email: admin, at: '/provider?sel=claude');
    expect(find.text(AcPage.viewOnlyText), findsNothing);
    expect(enabled(tester, 'Replace key'), isTrue);
    expect(enabled(tester, 'Remove'), isTrue);
    expect(enabled(tester, 'Test connection'), isTrue);
    expect(enabled(tester, 'Use for plans'), isTrue);
    expect(selectEnabled(tester, 'model-select'), isTrue);
    expect(selectEnabled(tester, 'fallback-select'), isTrue);
  });
}
