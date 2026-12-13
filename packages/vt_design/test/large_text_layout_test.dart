import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vt_design/vt_design.dart';

import 'helpers/pump.dart';

/// Review Focus 3: system text at 200% on a 360dp-wide screen. Chips wrap,
/// buttons grow and nothing clips. A layout overflow surfaces as a Flutter
/// error, which fails the test via [WidgetTester.takeException].
void main() {
  const screen = Size(360, 800);

  Future<void> pumpLarge(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
  }) => pumpVt(
    tester,
    SingleChildScrollView(child: child),
    textScale: 2,
    size: screen,
    brightness: brightness,
  );

  testWidgets('button, chips and checklist row do not overflow', (
    tester,
  ) async {
    const chips = [
      'Milk',
      'Eggs',
      'Peanuts',
      'Tree nuts',
      'Crustaceans and molluscs',
      'Sesame',
    ];
    await pumpLarge(
      tester,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(VtSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VtButton(
                  label: 'Create my first weekly meal plan',
                  icon: Icons.add,
                  onPressed: () {},
                ),
                const SizedBox(height: VtSpace.x4),
                VtButton(
                  label: 'Creating your plan',
                  loading: true,
                  onPressed: () {},
                ),
                const SizedBox(height: VtSpace.x4),
                Wrap(
                  spacing: VtSpace.x2,
                  runSpacing: VtSpace.x2,
                  children: [
                    for (var i = 0; i < chips.length; i++)
                      VtChoiceChip(
                        label: chips[i],
                        selected: i.isEven,
                        onTap: () {},
                      ),
                  ],
                ),
              ],
            ),
          ),
          VtChecklistRow(
            label: 'Chopped tomatoes in rich tomato juice',
            trailing: '2 x 400 g tins',
            checked: false,
            onTap: () {},
          ),
          VtChecklistRow(
            label: 'Wholemeal bread',
            trailing: '1 loaf',
            checked: true,
            onTap: () {},
          ),
        ],
      ),
    );
    expect(tester.takeException(), isNull);

    // The button grew past its minimum instead of clipping its label.
    expect(
      tester.getSize(find.byType(TextButton).first).height,
      greaterThan(VtButton.minHeight),
    );
    // Chips wrapped onto more than one line.
    final tops = tester
        .widgetList(find.byType(VtChoiceChip))
        .map((w) => tester.getTopLeft(find.byWidget(w)).dy)
        .toSet();
    expect(tops.length, greaterThan(1));
    // Nothing is wider than the screen.
    for (final chip in find.byType(VtChoiceChip).evaluate()) {
      expect(chip.size!.width, lessThanOrEqualTo(screen.width));
    }
  });

  testWidgets('every other component survives 200% text at 360dp', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await pumpLarge(
        tester,
        brightness: brightness,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            VtStepHeader(step: 2, total: 5, onBack: () {}),
            Padding(
              padding: const EdgeInsets.all(VtSpace.gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VtStepper(value: 10, min: 1, max: 12, onChanged: (_) {}),
                  const VtTextField(
                    label: 'Email address',
                    error: 'Enter a valid email address to continue',
                    obscure: true,
                  ),
                  VtOptionCard(
                    title: 'Vegetarian',
                    description: 'No meat or fish, with eggs and dairy',
                    selected: true,
                    onTap: () {},
                  ),
                  VtOptionCard(
                    title: 'Pescatarian',
                    selected: false,
                    onTap: () {},
                  ),
                  const VtAvoidStrip(
                    foods: ['milk', 'eggs', 'peanuts', 'sesame'],
                    subtitle: 'Vegetarian · 4 people',
                  ),
                  const VtDaySection(
                    day: DayPlan(
                      day: 1,
                      note: 'Batch cook the dhal for Thursday.',
                      meals: [
                        Meal(
                          slot: MealSlot.breakfast,
                          name: 'Overnight oats with berries',
                          description: 'Oats soaked in oat milk.',
                        ),
                        Meal(slot: MealSlot.snack, name: 'Apple'),
                      ],
                    ),
                  ),
                  const VtNoteBlock(text: 'May contain nuts.', warn: true),
                  const VtBanner(
                    text: 'You have 1 free plan left this month.',
                    kind: VtBannerKind.caution,
                  ),
                  VtEmptyState(
                    title: 'We could not create your plan',
                    body: 'Your answers are saved and no free plan was used.',
                    actionLabel: 'Try again',
                    onAction: () {},
                    error: true,
                  ),
                  const VtSkeleton(),
                ],
              ),
            ),
            VtStickyBar(
              child: VtButton(
                label: 'Shopping list · 24 items',
                onPressed: () {},
              ),
            ),
            VtBottomNav(index: 1, onTap: (_) {}),
          ],
        ),
      );
      expect(tester.takeException(), isNull, reason: '$brightness');
    }
  });

  testWidgets('dialog and snackbar survive 200% text at 360dp', (tester) async {
    await pumpVt(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            VtButton(
              label: 'Dialog',
              onPressed: () => showVtDialog(
                context,
                title: 'Delete your account and all saved plans?',
                body:
                    'This cannot be undone. Your subscription is not cancelled.',
                confirmLabel: 'Delete my account',
                cancelLabel: 'Keep my account',
                destructive: true,
              ),
            ),
            VtButton(
              label: 'Snack',
              onPressed: () => showVtSnackbar(
                context,
                'Shopping list copied to the clipboard',
                actionLabel: 'Undo',
                onAction: () {},
              ),
            ),
          ],
        ),
      ),
      textScale: 2,
      size: screen,
    );
    await tester.tap(find.text('Snack'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Dialog'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Keep my account'), findsOneWidget);
  });
}
