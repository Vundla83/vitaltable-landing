import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_admin/components/components.dart';
import 'package:vt_admin/data/models.dart';

import '../helpers/pump.dart';

AcDataTable _table({VoidCallback? onTap, Widget? detail}) => AcDataTable(
  columns: const [
    AcColumn('Email', flex: 3, primary: true),
    AcColumn('Joined'),
    AcColumn('Plans', numeric: true),
  ],
  rows: [
    AcTableRow(
      onTap: onTap,
      semanticLabel: 'Open amelia.hart@example.com',
      detail: detail,
      cells: const [Text('amelia.hart@example.com'), Text('Today'), Text('1')],
    ),
    const AcTableRow(
      cells: [Text('liam.okeke@example.com'), Text('Yesterday'), Text('3')],
    ),
  ],
);

void main() {
  group('AcPage', () {
    testWidgets('title, lead, actions and content', (tester) async {
      await pumpAc(
        tester,
        AcPage(
          title: 'Users',
          lead: 'Look someone up.',
          actions: [AcButton(label: 'Download', onPressed: () {})],
          child: const Text('content'),
        ),
      );
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('Look someone up.'), findsOneWidget);
      expect(button('Download'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
      expect(find.text(AcPage.viewOnlyText), findsNothing);
    });

    testWidgets('shows the view-only banner to a Viewer', (tester) async {
      await pumpAc(
        tester,
        const AcPage(title: 'Users', child: Text('content')),
        auth: signedInAs('priya.nair@example.com'),
      );
      expect(find.text(AcPage.viewOnlyText), findsOneWidget);
    });

    testWidgets('pins a save bar under the content', (tester) async {
      var saved = 0;
      var discarded = 0;
      await pumpAc(
        tester,
        AcPage(
          title: 'App settings',
          saveBar: AcSaveBar(
            message: '2 unsaved changes',
            error: 'Fix the highlighted setting first.',
            onDiscard: () => discarded++,
            onSave: () => saved++,
          ),
          child: const SizedBox(height: 2000),
        ),
      );
      expect(find.text('2 unsaved changes'), findsOneWidget);
      expect(find.text('Fix the highlighted setting first.'), findsOneWidget);
      await tester.tap(button('Review and save'));
      await tester.tap(button('Discard'));
      expect((saved, discarded), (1, 1));
      expect(
        tester.getBottomLeft(find.byType(AcSaveBar)).dy,
        tester.getBottomLeft(find.byType(Scaffold)).dy,
      );
    });
    testWidgets('showing or hiding the save bar leaves the page as it is: a '
        'field being typed in keeps its state, focus and keyboard', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var dirty = false;
      late StateSetter rebuild;
      await pumpAc(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return AcPage(
              title: 'App settings',
              saveBar: dirty
                  ? AcSaveBar(
                      message: '1 unsaved change',
                      onDiscard: () {},
                      onSave: () {},
                    )
                  : null,
              child: AcTextField(
                label: 'Give up after',
                controller: controller,
              ),
            );
          },
        ),
      );
      await tester.tap(field('Give up after'));
      await tester.pump();
      final before = tester.state<EditableTextState>(field('Give up after'));
      expect(tester.testTextInput.hasAnyClients, isTrue);
      final clients = tester.testTextInput.log.length;

      rebuild(() => dirty = true);
      await tester.pump();
      expect(find.byType(AcSaveBar), findsOneWidget);
      expect(
        tester.state<EditableTextState>(field('Give up after')),
        same(before),
      );
      expect(before.widget.focusNode.hasFocus, isTrue);

      rebuild(() => dirty = false);
      await tester.pump();
      expect(find.byType(AcSaveBar), findsNothing);
      expect(
        tester.state<EditableTextState>(field('Give up after')),
        same(before),
      );
      // The keyboard connection was never closed and reopened.
      expect(
        tester.testTextInput.log
            .skip(clients)
            .where((c) => c.method == 'TextInput.clearClient'),
        isEmpty,
      );
    });
  });

  group('AcPageState', () {
    testWidgets('loading is announced', (tester) async {
      await pumpAc(tester, const AcPageState.loading());
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('error has the mockup copy and a working retry', (
      tester,
    ) async {
      var retries = 0;
      await pumpAc(tester, AcPageState.error(onRetry: () => retries++));
      expect(find.text("We couldn't load this page"), findsOneWidget);
      expect(find.text(AcPageState.errorText), findsOneWidget);
      await tester.tap(button('Try again'));
      expect(retries, 1);
    });

    testWidgets('empty shows its title, text and action', (tester) async {
      await pumpAc(
        tester,
        AcPageState.empty(
          title: 'No one matches that search',
          text: 'Check the spelling.',
          action: AcButton(label: 'Clear search', onPressed: () {}),
        ),
      );
      expect(find.text('No one matches that search'), findsOneWidget);
      expect(find.text('Check the spelling.'), findsOneWidget);
      expect(button('Clear search'), findsOneWidget);
    });
  });

  group('AcDataTable', () {
    testWidgets('wide: a header row and one line per row', (tester) async {
      var taps = 0;
      await pumpAc(tester, _table(onTap: () => taps++));
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Joined'), findsOneWidget);
      // Cells of one row sit on one line.
      expect(
        tester.getCenter(find.text('amelia.hart@example.com')).dy,
        moreOrLessEquals(tester.getCenter(find.text('Today')).dy, epsilon: 1),
      );
      await tester.tap(find.text('amelia.hart@example.com'));
      expect(taps, 1);
    });

    testWidgets('at 720 and under: stacked, each value with its column name', (
      tester,
    ) async {
      await pumpAc(tester, _table(), size: const Size(720, 900));
      // The primary column needs no label; the others are labelled per row.
      expect(find.text('Email'), findsNothing);
      expect(find.text('Joined'), findsNWidgets(2));
      expect(find.text('Plans'), findsNWidgets(2));
      expect(
        tester.getCenter(find.text('Today')).dy,
        greaterThan(tester.getCenter(find.text('amelia.hart@example.com')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('721 wide is still a table', (tester) async {
      await pumpAc(tester, _table(), size: const Size(721, 900));
      expect(find.text('Email'), findsOneWidget);
    });

    testWidgets('a row can carry a detail block', (tester) async {
      await pumpAc(tester, _table(detail: const Text('before and after')));
      expect(find.text('before and after'), findsOneWidget);
    });
  });

  group('AcLedger and AcStatCell', () {
    testWidgets('cells show label, value and sub line; a cell can be tapped', (
      tester,
    ) async {
      var taps = 0;
      await pumpAc(
        tester,
        AcLedger(
          children: [
            AcStatCell(
              label: 'Sign-ups',
              value: '312',
              sub: const Text('Up 8%'),
              onTap: () => taps++,
            ),
            const AcStatCell(label: 'Plans', value: '540'),
            const AcStatCell(label: 'Failed', value: '4'),
            const AcStatCell(label: 'Pro', value: '212'),
          ],
        ),
      );
      expect(find.text('312'), findsOneWidget);
      expect(find.text('Up 8%'), findsOneWidget);
      // Three across on a wide screen: the fourth wraps.
      expect(
        tester.getTopLeft(find.text('Pro')).dy,
        greaterThan(tester.getTopLeft(find.text('Failed')).dy),
      );
      await tester.tap(find.text('312'));
      expect(taps, 1);
    });

    testWidgets('two across on a phone', (tester) async {
      await pumpAc(
        tester,
        const AcLedger(
          children: [
            AcStatCell(label: 'A', value: '1'),
            AcStatCell(label: 'B', value: '2'),
            AcStatCell(label: 'C', value: '3'),
          ],
        ),
        size: const Size(375, 800),
      );
      expect(
        tester.getTopLeft(find.text('A')).dy,
        tester.getTopLeft(find.text('B')).dy,
      );
      expect(
        tester.getTopLeft(find.text('C')).dy,
        greaterThan(tester.getTopLeft(find.text('A')).dy),
      );
    });
  });

  group('AcBarChart', () {
    test('axis tops are round numbers', () {
      expect(AcBarChart.niceMax(0), 1);
      expect(AcBarChart.niceMax(7), 8);
      expect(AcBarChart.niceMax(13), 20);
      expect(AcBarChart.niceMax(41), 50);
      expect(AcBarChart.niceMax(90), 100);
      expect(AcBarChart.niceMax(3.2), 4);
    });

    testWidgets('axis, end labels and a described image', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAc(
        tester,
        AcBarChart(
          summary: '30 sign-ups in 3 days.',
          bars: const [
            AcBar(value: 7, label: '21 Nov', tip: '21 Nov: 7 sign-ups'),
            AcBar(value: 13, label: '22 Nov'),
            AcBar(value: 10, label: '23 Nov'),
          ],
        ),
      );
      expect(find.text('30 sign-ups in 3 days.'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('21 Nov'), findsOneWidget);
      expect(find.text('23 Nov'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Chart. 30 sign-ups in 3 days.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('an empty chart does not throw', (tester) async {
      await pumpAc(tester, const AcBarChart(summary: 'Nothing yet.', bars: []));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('AcMeter reads out its label and percentage', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpAc(
      tester,
      const AcMeter(
        value: 0.864,
        tone: AcTone.warn,
        label: '8,640 of 10,000 neurons used today',
      ),
    );
    expect(
      tester.getSemantics(find.byType(AcMeter)),
      isSemantics(label: '8,640 of 10,000 neurons used today', value: '86%'),
    );
    handle.dispose();
  });

  testWidgets('AcSegmented reports the chosen option', (tester) async {
    int? chosen;
    await pumpAc(
      tester,
      AcSegmented<int>(
        label: 'Time period',
        options: const [(7, '7 days'), (30, '30 days'), (90, '90 days')],
        value: 30,
        onChanged: (v) => chosen = v,
      ),
    );
    await tester.tap(find.text('90 days'));
    expect(chosen, 90);
  });

  testWidgets('AcPill shows its text', (tester) async {
    await pumpAc(
      tester,
      const AcPill('Running low', tone: AcTone.warn, icon: Icons.warning),
    );
    expect(find.text('Running low'), findsOneWidget);
  });

  testWidgets('a disabled AcButton does nothing and can say why', (
    tester,
  ) async {
    await pumpAc(
      tester,
      const AcButton(
        label: 'Give free plans',
        disabledReason: 'You have view-only access',
      ),
    );
    await tester.tap(button('Give free plans'), warnIfMissed: false);
    expect(find.byTooltip('You have view-only access'), findsOneWidget);
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
  });

  group('showAcDialog', () {
    Future<void> open(
      WidgetTester tester,
      Future<String?> Function(AcDialogHandle) onOk, {
      void Function(String?)? onClosed,
    }) async {
      await pumpAc(
        tester,
        Builder(
          builder: (context) => AcButton(
            label: 'Open',
            onPressed: () async {
              final result = await showAcDialog<String>(
                context,
                title: 'Give free plans',
                okLabel: 'Give plans',
                failureMessage: "We couldn't give the plans.",
                builder: (context, dialog) => const Text('How many?'),
                onOk: onOk,
              );
              onClosed?.call(result);
            },
          ),
        ),
      );
      await tap(tester, button('Open'));
      expect(find.text('Give free plans'), findsOneWidget);
    }

    testWidgets('a returned value closes the dialog with it', (tester) async {
      String? result;
      await open(tester, (d) async => 'done', onClosed: (r) => result = r);
      await tap(tester, button('Give plans'));
      expect(find.text('Give free plans'), findsNothing);
      expect(result, 'done');
    });

    testWidgets('Cancel closes with null', (tester) async {
      String? result = 'unset';
      await open(tester, (d) async => 'done', onClosed: (r) => result = r);
      await tap(tester, button('Cancel'));
      expect(find.text('Give free plans'), findsNothing);
      expect(result, isNull);
    });

    testWidgets('Escape closes it, like Cancel', (tester) async {
      String? result = 'unset';
      await open(tester, (d) async => 'done', onClosed: (r) => result = r);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Give free plans'), findsNothing);
      expect(result, isNull);
    });

    testWidgets('a validation error stays in the dialog', (tester) async {
      await open(tester, (d) async {
        d.setError('Enter a number from 1 to 10.');
        return null;
      });
      await tap(tester, button('Give plans'));
      expect(find.text('Enter a number from 1 to 10.'), findsOneWidget);
      expect(find.text('Give free plans'), findsOneWidget);
      expect(button('Give plans'), findsOneWidget);
    });

    testWidgets('AcDialogError shows its own message', (tester) async {
      await open(
        tester,
        (d) async => throw const AcDialogError('Type the email exactly.'),
      );
      await tap(tester, button('Give plans'));
      expect(find.text('Type the email exactly.'), findsOneWidget);
      expect(button('Try again'), findsNothing);
    });

    testWidgets('a failed save shows the error in place, then retries', (
      tester,
    ) async {
      var attempts = 0;
      String? result;
      await open(tester, (d) async {
        if (++attempts == 1) throw const ApiFailure.notSent();
        return 'saved';
      }, onClosed: (r) => result = r);
      await tap(tester, button('Give plans'));
      expect(
        find.text(
          "We couldn't give the plans. Nothing was changed. You're offline. "
          'Reconnect and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('How many?'), findsOneWidget);
      await tap(tester, button('Try again'));
      expect(result, 'saved');
      expect(attempts, 2);
    });
  });

  testWidgets('moving between pages puts keyboard focus on the new page', (
    tester,
  ) async {
    final c = await pumpConsole(tester, auth: signedInAs('maya@example.com'));
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('page'));
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Users',
      ),
    );
    await settle(tester);
    expect(c.path, '/users');
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'page');
  });
}
