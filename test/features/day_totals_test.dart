import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/log/day_log.dart';
import 'package:meal_planner/domain/planner/aim.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/plan/day_totals.dart';

final today = Day(2026, 12, 15);

LogEntry dish(String title, [FoodNumbers per = FoodNumbers.none]) => LogEntry(
  slot: MealSlot.dinner,
  title: title,
  state: EntryState.planned,
  perServing: per,
);

final stew = dish(
  'Stew',
  const FoodNumbers(kcal: 2380, protein: 116, fat: 0.3, carbs: 308, cents: 998),
);

DayLog tomorrow(List<LogEntry> entries) =>
    DayLog(today.add(1), future: true, entries: entries);

/// "Calories 2,380 of 2,450" for each number.
List<String> full(DayLog log, [PlanTargets? targets]) => [
  for (final n in dayNumbers(log, targets)) '${n.label} ${n.full}',
];

Future<void> pumpRow(
  WidgetTester tester,
  DayLog log, {
  PlanTargets? targets,
  bool enabled = true,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: DayTotalsRow(
        log: log,
        targets: targets,
        today: today,
        enabled: enabled,
      ),
    ),
  ),
);

void main() {
  test('each number against its target, where there is one', () {
    expect(full(tomorrow([stew]), const PlanTargets(kcal: 2450, protein: 95)), [
      'Calories 2,380 of 2,450',
      'Protein 116 of 95 g',
      'Fat <1 g',
      'Carbs 308 g',
      'Cost \$10.00',
    ]);
  });

  test('a bar is never past full, and there is none without a target', () {
    final n = dayNumbers(
      tomorrow([stew]),
      const PlanTargets(kcal: 4760, protein: 95),
    );
    expect([for (final x in n) x.share], [0.5, 1.0, null, null, null]);
  });

  test('"+" when some food lacks the number; its names once each; "–" when '
      'no food has it; no cost without a price', () {
    final some = dayNumbers(
      tomorrow([
        stew,
        dish('Soup'),
        dish('Soup'),
        dish('Tea', const FoodNumbers(kcal: 0)),
      ]),
      null,
    );
    expect(some.first.short, '2,380+');
    expect(some.first.missing, ['Soup']);
    expect(some[1].short, '116+ g');
    expect(some[1].missing, ['Soup', 'Tea']);
    expect(some.last.short, '\$10.00+');

    final one = dayNumbers(
      tomorrow([dish('Toast', const FoodNumbers(kcal: 200))]),
      null,
    );
    expect([for (final x in one) x.short], ['200', '–', '–', '–']);
  });

  testWidgets('a bar only under the numbers with a target; read out as one '
      'sentence', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpRow(
      tester,
      tomorrow([stew]),
      targets: const PlanTargets(kcal: 2450, protein: 95),
    );
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
    expect(
      find.bySemanticsLabel(RegExp('^≈.2,380 of 2,450.kcal · 116 of 95.g')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('nothing on a day with no food; no tap while selecting', (
    tester,
  ) async {
    await pumpRow(tester, tomorrow([]));
    expect(find.byType(Text), findsNothing);

    await pumpRow(tester, tomorrow([stew]), enabled: false);
    await tester.tap(find.text('2,380'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('the biggest font size still fits', (tester) async {
    tester.view.physicalSize = const Size(384, 832);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpRow(
      tester,
      tomorrow([stew, dish('Soup')]),
      targets: const PlanTargets(kcal: 2450),
    );
    await tester.tap(find.text('2,380+'));
    await tester.pumpAndSettle();
    expect(find.text('No calories for Soup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
