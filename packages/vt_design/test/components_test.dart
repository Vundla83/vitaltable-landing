import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_design/vt_design.dart';

import 'helpers/pump.dart';

void main() {
  group('VtButton', () {
    testWidgets('primary is at least 52 high and full width', (tester) async {
      await pumpVt(
        tester,
        VtButton(label: 'Continue', onPressed: () {}),
        size: const Size(360, 800),
      );
      final size = tester.getSize(find.byType(TextButton));
      expect(size.height, greaterThanOrEqualTo(52));
      expect(size.width, 360);
    });

    testWidgets('is disabled when onPressed is null', (tester) async {
      await pumpVt(tester, const VtButton(label: 'Continue'));
      expect(tester.widget<TextButton>(find.byType(TextButton)).enabled, false);
    });

    testWidgets('calls onPressed when tapped', (tester) async {
      var taps = 0;
      await pumpVt(
        tester,
        VtButton(label: 'Continue', onPressed: () => taps++),
      );
      await tester.tap(find.text('Continue'));
      expect(taps, 1);
    });

    testWidgets('loading keeps the label, shows a spinner, ignores taps', (
      tester,
    ) async {
      var taps = 0;
      await pumpVt(
        tester,
        VtButton(
          label: 'Create plan',
          icon: Icons.add,
          loading: true,
          onPressed: () => taps++,
        ),
      );
      expect(find.text('Create plan'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.add), findsNothing);
      await tester.tap(find.text('Create plan'), warnIfMissed: false);
      expect(taps, 0);
    });

    testWidgets('every kind meets the 48 tap target', (tester) async {
      for (final kind in VtButtonKind.values) {
        await pumpVt(
          tester,
          VtButton(label: 'Go', kind: kind, onPressed: () {}),
        );
        expect(
          tester.getSize(find.byType(TextButton)).height,
          greaterThanOrEqualTo(kVtMinTap),
          reason: '$kind',
        );
      }
    });
  });

  group('VtChoiceChip', () {
    testWidgets('selected shows a check icon and announces selected', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVt(
        tester,
        VtChoiceChip(label: 'Peanuts', selected: true, onTap: () {}),
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(VtChoiceChip)),
        matchesSemantics(
          label: 'Peanuts',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('unselected has no check icon and is 48 high', (tester) async {
      var taps = 0;
      await pumpVt(
        tester,
        VtChoiceChip(label: 'Peanuts', selected: false, onTap: () => taps++),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      expect(
        tester.getSize(find.byType(VtChoiceChip)).height,
        greaterThanOrEqualTo(kVtMinTap),
      );
      await tester.tap(find.text('Peanuts'));
      expect(taps, 1);
    });
  });

  group('VtOptionCard', () {
    testWidgets('selected shows a tick and is a checked radio item', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVt(
        tester,
        VtOptionCard(
          title: 'Vegetarian',
          description: 'No meat or fish',
          selected: true,
          onTap: () {},
        ),
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      final data = tester
          .getSemantics(find.byType(VtOptionCard))
          .getSemanticsData();
      expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(data.flagsCollection.isChecked, CheckedState.isTrue);
      expect(data.label, contains('Vegetarian'));
      handle.dispose();
    });

    testWidgets('unselected has no tick', (tester) async {
      await pumpVt(
        tester,
        VtOptionCard(title: 'Vegetarian', selected: false, onTap: () {}),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      expect(
        tester.getSize(find.byType(VtOptionCard)).height,
        greaterThanOrEqualTo(64),
      );
    });
  });

  group('VtStepper', () {
    Future<List<int>> pumpStepper(WidgetTester tester, int value) async {
      final changes = <int>[];
      await pumpVt(
        tester,
        VtStepper(value: value, min: 1, max: 8, onChanged: changes.add),
      );
      return changes;
    }

    testWidgets('steps up and down inside the range', (tester) async {
      final changes = await pumpStepper(tester, 4);
      await tester.tap(find.bySemanticsLabel('Increase'));
      await tester.tap(find.bySemanticsLabel('Decrease'));
      expect(changes, [5, 3]);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('clamps at min', (tester) async {
      final changes = await pumpStepper(tester, 1);
      await tester.tap(find.bySemanticsLabel('Decrease'), warnIfMissed: false);
      expect(changes, isEmpty);
      await tester.tap(find.bySemanticsLabel('Increase'));
      expect(changes, [2]);
    });

    testWidgets('clamps at max', (tester) async {
      final changes = await pumpStepper(tester, 8);
      await tester.tap(find.bySemanticsLabel('Increase'), warnIfMissed: false);
      expect(changes, isEmpty);
      await tester.tap(find.bySemanticsLabel('Decrease'));
      expect(changes, [7]);
    });
  });

  group('VtTextField', () {
    testWidgets('shows error text with an icon in place of the helper', (
      tester,
    ) async {
      await pumpVt(
        tester,
        const Padding(
          padding: EdgeInsets.all(20),
          child: VtTextField(
            label: 'Email',
            helper: 'We only use this to sign you in.',
            error: 'Enter a valid email address',
          ),
        ),
      );
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('We only use this to sign you in.'), findsNothing);
    });

    testWidgets('shows the helper when there is no error', (tester) async {
      await pumpVt(
        tester,
        const VtTextField(label: 'Email', helper: 'Helper text'),
      );
      expect(find.text('Helper text'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(
        tester.getSize(find.byType(TextField)).height,
        greaterThanOrEqualTo(52),
      );
    });

    testWidgets('obscure field can be revealed', (tester) async {
      await pumpVt(tester, const VtTextField(label: 'Password', obscure: true));
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        true,
      );
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        false,
      );
      expect(find.byTooltip('Hide password'), findsOneWidget);
    });

    testWidgets('reports typed text', (tester) async {
      String? typed;
      await pumpVt(
        tester,
        VtTextField(label: 'Email', onChanged: (v) => typed = v),
      );
      await tester.enterText(find.byType(TextField), 'a@b.co');
      expect(typed, 'a@b.co');
    });
  });

  group('VtChecklistRow', () {
    TextStyle labelStyle(WidgetTester tester) =>
        tester.widget<Text>(find.text('Oat milk')).style!;

    testWidgets('checked row has strikethrough, a tick and checked semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVt(
        tester,
        VtChecklistRow(
          label: 'Oat milk',
          trailing: '1 litre',
          checked: true,
          onTap: () {},
        ),
      );
      expect(labelStyle(tester).decoration, TextDecoration.lineThrough);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.text('1 litre'), findsOneWidget);
      final data = tester
          .getSemantics(find.byType(VtChecklistRow))
          .getSemanticsData();
      expect(data.flagsCollection.isChecked, CheckedState.isTrue);
      handle.dispose();
    });

    testWidgets('unchecked row has neither and responds to taps', (
      tester,
    ) async {
      var taps = 0;
      await pumpVt(
        tester,
        VtChecklistRow(label: 'Oat milk', checked: false, onTap: () => taps++),
      );
      expect(labelStyle(tester).decoration, TextDecoration.none);
      expect(find.byIcon(Icons.check), findsNothing);
      await tester.tap(find.text('Oat milk'));
      expect(taps, 1);
    });
  });

  group('VtStepHeader', () {
    testWidgets('says which step and goes back', (tester) async {
      var backs = 0;
      await pumpVt(
        tester,
        VtStepHeader(step: 2, total: 5, onBack: () => backs++),
      );
      expect(find.text('Step 2 of 5'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      expect(backs, 1);
    });
  });

  group('VtBottomNav', () {
    testWidgets('has three labelled tabs and reports taps', (tester) async {
      final taps = <int>[];
      await pumpVt(tester, VtBottomNav(index: 0, onTap: taps.add));
      expect(find.text('Plans'), findsOneWidget);
      expect(find.text('Shopping'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      await tester.tap(find.text('Shopping'));
      await tester.tap(find.text('Profile'));
      expect(taps, [1, 2]);
    });
  });

  group('plan widgets', () {
    const day = DayPlan(
      day: 3,
      note: 'Soak the oats the night before.',
      meals: [
        Meal(
          slot: MealSlot.breakfast,
          name: 'Overnight oats',
          description: 'Oats with berries.',
        ),
        Meal(slot: MealSlot.dinner, name: 'Lentil dhal'),
        Meal(slot: MealSlot.snack, name: 'Apple'),
      ],
    );

    testWidgets('day section shows heading, meals, slots and note', (
      tester,
    ) async {
      await pumpVt(
        tester,
        const SingleChildScrollView(child: VtDaySection(day: day)),
      );
      expect(find.text('Day 3'), findsOneWidget);
      expect(find.text('Breakfast'), findsOneWidget);
      expect(find.text('Overnight oats'), findsOneWidget);
      expect(find.text('Dinner'), findsOneWidget);
      expect(find.text('Lentil dhal'), findsOneWidget);
      expect(find.text('Snack'), findsOneWidget);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Soak the oats the night before.'), findsOneWidget);
      expect(find.byType(VtSlotIcon), findsNWidgets(3));
      expect(find.text('Show more'), findsNothing);
    });

    testWidgets('long description is clamped behind Show more', (tester) async {
      final meal = Meal(
        slot: MealSlot.lunch,
        name: 'Soup',
        description: List.filled(60, 'simmer gently').join(' '),
      );
      await pumpVt(
        tester,
        SingleChildScrollView(child: VtMealRow(meal: meal)),
        size: const Size(360, 800),
      );
      final clamped = tester.getSize(find.byType(VtMealRow)).height;
      await tester.tap(find.text('Show more'));
      await tester.pump();
      expect(find.text('Show less'), findsOneWidget);
      expect(
        tester.getSize(find.byType(VtMealRow)).height,
        greaterThan(clamped),
      );
    });

    testWidgets('the avoid strip says what was asked for, never a promise', (
      tester,
    ) async {
      Future<void> shows(VtAvoidStrip strip, String text) async {
        await pumpVt(tester, strip);
        expect(
          find.text(text, findRichText: true),
          findsOneWidget,
          reason: text,
        );
        expect(find.byIcon(Icons.info_outline), findsOneWidget);
        expect(find.byIcon(Icons.check), findsNothing);
        expect(find.textContaining('Free from', findRichText: true),
            findsNothing);
      }

      const check = 'Check every meal and every label.';
      await shows(
        const VtAvoidStrip(foods: ['milk']),
        'You asked this plan to avoid milk. $check',
      );
      await shows(
        const VtAvoidStrip(foods: ['milk', 'eggs']),
        'You asked this plan to avoid milk and eggs. $check',
      );
      await shows(
        const VtAvoidStrip(foods: ['milk', 'eggs', 'peanuts']),
        'You asked this plan to avoid milk, eggs and peanuts. $check',
      );
      await shows(
        const VtAvoidStrip(foods: ['milk', 'Kiwi fruit'], typed: true),
        'You asked this plan to avoid: milk, Kiwi fruit. $check',
      );
      await shows(
        const VtAvoidStrip(foods: []),
        'No foods to avoid are saved with this plan. $check',
      );
    });

    testWidgets('the avoid strip is one sentence to a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpVt(
        tester,
        const VtAvoidStrip(
          foods: ['milk'],
          subtitle: 'Diet asked for: Vegan · 2 people',
        ),
      );
      expect(find.text('Diet asked for: Vegan · 2 people'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'You asked this plan to avoid milk. Check every meal and every '
          'label. Diet asked for: Vegan · 2 people',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('overlays', () {
    Future<void> pumpOpener(
      WidgetTester tester,
      void Function(BuildContext) open,
    ) => pumpVt(
      tester,
      Builder(
        builder: (context) =>
            VtButton(label: 'Open', onPressed: () => open(context)),
      ),
    );

    testWidgets('dialog completes true on confirm and false on cancel', (
      tester,
    ) async {
      final results = <bool>[];
      await pumpOpener(tester, (context) async {
        results.add(
          await showVtDialog(
            context,
            title: 'Delete this plan?',
            body: 'This cannot be undone.',
            confirmLabel: 'Delete',
            cancelLabel: 'Keep',
            destructive: true,
          ),
        );
      });

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this plan?'), findsOneWidget);
      expect(find.text('This cannot be undone.'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();

      expect(results, [true, false]);
      expect(find.text('Delete this plan?'), findsNothing);
    });

    testWidgets('sheet shows its content and returns a value', (tester) async {
      String? result;
      await pumpOpener(tester, (context) async {
        result = await showVtSheet<String>(
          context,
          builder: (sheet) => VtButton(
            label: 'Share',
            kind: VtButtonKind.secondary,
            onPressed: () => Navigator.of(sheet).pop('share'),
          ),
        );
      });
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(result, 'share');
    });

    testWidgets('snackbar floats, runs its action and leaves after 4 seconds', (
      tester,
    ) async {
      var undone = 0;
      await pumpOpener(tester, (context) {
        showVtSnackbar(
          context,
          'Plan deleted',
          actionLabel: 'Undo',
          onAction: () => undone++,
        );
      });
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Plan deleted'), findsOneWidget);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.behavior, SnackBarBehavior.floating);
      expect(bar.duration, const Duration(seconds: 4));

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Plan deleted'), findsNothing);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      expect(undone, 1);
    });
  });

  group('states', () {
    testWidgets('empty state shows title, body and action', (tester) async {
      var taps = 0;
      await pumpVt(
        tester,
        VtEmptyState(
          title: 'No plans yet',
          body: 'Answer five quick questions and get your first week.',
          actionLabel: 'Create my first plan',
          onAction: () => taps++,
        ),
      );
      expect(find.text('No plans yet'), findsOneWidget);
      expect(find.byType(VtLogoMark), findsOneWidget);
      await tester.tap(find.text('Create my first plan'));
      expect(taps, 1);
    });

    testWidgets('banner kinds each carry an icon', (tester) async {
      const icons = {
        VtBannerKind.info: Icons.info_outline,
        VtBannerKind.caution: Icons.warning_amber_rounded,
        VtBannerKind.error: Icons.error_outline,
      };
      for (final kind in VtBannerKind.values) {
        await pumpVt(tester, VtBanner(text: 'Heads up', kind: kind));
        expect(find.text('Heads up'), findsOneWidget);
        expect(find.byIcon(icons[kind]!), findsOneWidget);
      }
    });

    testWidgets('skeleton shimmers, and stops when animations are disabled', (
      tester,
    ) async {
      await pumpVt(tester, const VtSkeleton(width: 120));
      expect(tester.getSize(find.byType(VtSkeleton)), const Size(120, 12));
      expect(tester.hasRunningAnimations, isTrue);

      await pumpVt(
        tester,
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: VtSkeleton(width: 120),
        ),
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
