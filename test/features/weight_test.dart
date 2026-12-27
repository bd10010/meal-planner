import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/body/weight.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/calendar/calendar_screen.dart';
import 'package:meal_planner/features/weight/charts.dart';
import 'package:meal_planner/features/weight/weight_providers.dart';
import 'package:meal_planner/features/weight/weight_screen.dart';

import '../data/weight_repository_test.dart' show FakeWeighInAlerts;
import '../helpers.dart';

/// Tuesday 22 December 2026, noon: today's 7:30 reminder has passed.
DateTime noon() => DateTime(2026, 12, 22, 12);
final tue = Day(2026, 12, 22);

Finder inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

Finder onPage(Finder f) =>
    find.descendant(of: find.byType(WeightScreen), matching: f);

Finder get pageList => onPage(find.byType(Scrollable)).first;

Future<void> showOnPage(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: pageList);
  await centre(tester, f);
}

/// Scrolls [f] to the middle of the page, so a tap can't miss at an edge.
Future<void> centre(WidgetTester tester, Finder f) async {
  await Scrollable.ensureVisible(tester.element(f), alignment: 0.5);
  await tester.pumpAndSettle();
}

/// The app at [now] with [db], opened on More → Progress.
Future<FakeWeighInAlerts> pumpWeight(
  WidgetTester tester, {
  required AppDatabase db,
  DateTime Function() now = noon,
}) async {
  final alerts = FakeWeighInAlerts();
  await pumpApp(
    tester,
    db: db,
    overrides: [
      clockProvider.overrideWithValue(now),
      weighInAlertsProvider.overrideWithValue(alerts),
    ],
  );
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Progress'));
  await tester.pumpAndSettle();
  return alerts;
}

/// [targetsText]'s words: no-break spaces hold each number to its unit.
String nb(String s) => s.replaceAll(RegExp(r'(?<! ·) (?!·)'), '\u00a0');

/// Food eaten on [day], off the plan.
Future<void> eat(
  AppDatabase db,
  Day day, {
  required double kcal,
  required double protein,
  double? fat,
  double? carbs,
}) => db
    .into(db.foodLog)
    .insert(
      FoodLogCompanion.insert(
        day: day,
        slot: MealSlot.snack,
        name: 'Snack',
        kcal: Value(kcal),
        protein: Value(protein),
        fat: Value(fat),
        carbs: Value(carbs),
      ),
    );

/// Types [text] into the weight sheet and saves.
Future<void> typeWeight(WidgetTester tester, String text) async {
  await tester.enterText(inSheet(find.byType(TextField)), text);
  await tester.tap(inSheet(find.text('Save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    "More → Weight and graphs: add today's weight, Undo, a typo, the unit",
    (tester) async {
      final db = testDatabase();
      await pumpWeight(tester, db: db);
      expect(
        find.text(
          "No weigh-ins yet. Add today's weight below, or type it into the "
          '7:30 am reminder.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text("Add today's weight"));
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Weight · Today')), findsOneWidget);
      await typeWeight(tester, '172.4');
      expect(find.text('Saved 172.4 lb for today'), findsOneWidget);
      expect(onPage(find.text('172.4 lb')), findsWidgets);
      expect(find.text('Today: 172.4 lb'), findsOneWidget);
      expect(await WeightRepository(db).all(), [WeighIn(tue, 78199)]);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(await WeightRepository(db).all(), isEmpty);
      expect(find.text("Add today's weight"), findsOneWidget);

      // A typo stays in the sheet; a unit typed wins.
      await tester.tap(find.text("Add today's weight"));
      await tester.pumpAndSettle();
      await typeWeight(tester, 'abc');
      expect(inSheet(find.text('Type a number')), findsOneWidget);
      await typeWeight(tester, '78.2 kg');
      expect(find.text('Saved 172.4 lb for today'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // Kilograms, from the sheet: the number in the box follows, and the
      // setting changes.
      await tester.tap(find.text('Today: 172.4 lb'));
      await tester.pumpAndSettle();
      await tester.tap(
        inSheet(
          find.descendant(
            of: find.byType(SegmentedButton<WeightUnit>),
            matching: find.text('kg'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(inSheet(find.byType(TextField)))
            .controller!
            .text,
        '78.2',
      );
      expect(await SettingsRepository(db).unit(), WeightUnit.kg);
      await tester.tap(inSheet(find.text('Save')));
      await tester.pumpAndSettle();
      expect(find.text('Saved 78.2 kg for today'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // Back to pounds, from the settings.
      final lb = onPage(
        find.descendant(
          of: find.byType(SegmentedButton<WeightUnit>),
          matching: find.text('lb'),
        ),
      );
      await showOnPage(tester, lb);
      await tester.tap(lb);
      await tester.pumpAndSettle();
      expect(await SettingsRepository(db).unit(), WeightUnit.lb);
      await tester.scrollUntilVisible(
        find.text('Today: 172.4 lb'),
        -200,
        scrollable: pageList,
      );
      expect(find.text('Today: 172.4 lb'), findsOneWidget);
    },
  );

  testWidgets(
    'the weigh-ins: trend, change a week, a dot tapped, change one, swipe '
    'to delete with Undo',
    (tester) async {
      final db = testDatabase();
      final repo = WeightRepository(db);
      // 100 g a day lighter for the two weeks before today.
      for (var i = 1; i <= 14; i++) {
        await repo.set(tue.add(-i), 80000 + 100 * i);
      }
      await pumpWeight(tester, db: db);
      expect(
        find.textContaining('lb a week over the last 2 weeks'),
        findsOneWidget,
      );
      expect(find.textContaining('Trend · last weigh-in'), findsOneWidget);
      expect(find.text("Add today's weight"), findsOneWidget);

      // The chart: 14 dots this month; a tap reads one out.
      expect(
        tester.widget<WeightChart>(find.byType(WeightChart)).points,
        hasLength(14),
      );
      await tester.tap(find.byType(WeightChart));
      await tester.pumpAndSettle();
      expect(find.textContaining('· trend '), findsOneWidget);
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tap a dot'), findsOneWidget);

      // The newest 7, then all of them.
      final yesterday = find.text(weightText(80100, WeightUnit.lb));
      await showOnPage(tester, yesterday);
      expect(find.text('Yesterday · Mon 21 Dec'), findsOneWidget);
      await showOnPage(tester, find.text('Show all 14'));
      await tester.tap(find.text('Show all 14'));
      await tester.pumpAndSettle();
      await showOnPage(tester, find.text(weightText(81400, WeightUnit.lb)));

      // Change yesterday's.
      await tester.scrollUntilVisible(yesterday, -200, scrollable: pageList);
      await centre(tester, yesterday);
      await tester.tap(yesterday);
      await tester.pumpAndSettle();
      expect(inSheet(find.text('Weight · Yesterday')), findsOneWidget);
      expect(inSheet(find.text('Delete')), findsOneWidget);
      // The number there is selected: typing replaces it.
      final value = tester
          .widget<TextField>(inSheet(find.byType(TextField)))
          .controller!
          .value;
      expect(value.text, '176.6');
      expect(
        value.selection,
        const TextSelection(baseOffset: 0, extentOffset: 5),
      );
      await typeWeight(tester, '176');
      expect(find.text('Saved 176.0 lb for yesterday'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // Swipe it away; Undo.
      final changed = find.text('176.0 lb');
      await showOnPage(tester, changed);
      await tester.drag(changed, const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Deleted the weight for yesterday'), findsOneWidget);
      expect(await repo.on(tue.add(-1)), isNull);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(await repo.on(tue.add(-1)), WeighIn(tue.add(-1), 79832));
    },
  );

  testWidgets(
    'the reminder: 7:30 each day, none on a day with a weight, another '
    'time, off',
    (tester) async {
      final db = testDatabase();
      final alerts = await pumpWeight(
        tester,
        db: db,
        now: () => DateTime(2026, 12, 22, 7),
      );
      expect(alerts.synced.last.$1.first, DateTime(2026, 12, 22, 7, 30));
      expect(alerts.synced.last.$1, hasLength(weighInDays));
      expect(alerts.synced.last.$2, WeightUnit.lb);

      await tester.tap(find.text("Add today's weight"));
      await tester.pumpAndSettle();
      await typeWeight(tester, '172');
      expect(alerts.synced.last.$1.first, DateTime(2026, 12, 23, 7, 30));

      await showOnPage(tester, find.text('Reminder time'));
      expect(onPage(find.text('7:30 am')), findsOneWidget);
      await SettingsRepository(db).setWeighInMinutes(6 * 60 + 45);
      await tester.pumpAndSettle();
      expect(onPage(find.text('6:45 am')), findsOneWidget);
      expect(alerts.synced.last.$1.first, DateTime(2026, 12, 23, 6, 45));

      await tester.tap(find.text('Daily weigh-in reminder'));
      await tester.pumpAndSettle();
      expect(alerts.synced.last.$1, isEmpty);
      expect(find.text('Reminder time'), findsNothing);
      expect(await SettingsRepository(db).weighInMinutes(), isNull);

      // Kilograms: the reminder asks in kg.
      await SettingsRepository(db).setWeighInMinutes(450);
      await SettingsRepository(db).setWeightUnit(WeightUnit.kg);
      await tester.pumpAndSettle();
      expect(alerts.synced.last.$2, WeightUnit.kg);
    },
  );

  testWidgets(
    'targets: worked out in the sheet; on the graphs and the Month view',
    (tester) async {
      final db = testDatabase();
      await SettingsRepository(db).setWeightUnit(WeightUnit.kg);
      await WeightRepository(db).set(tue, 80000);
      // A bagel eaten today, off the plan.
      await eat(db, tue, kcal: 500, protein: 20, fat: 4, carbs: 95);
      await pumpWeight(tester, db: db);
      expect(find.text('Average ≈ 500 kcal a day'), findsOneWidget);
      // Today's point only: the days before have nothing.
      final kcalChart = find.byType(DayLineChart).first;
      await showOnPage(tester, kcalChart);
      final chart = tester.widget<DayLineChart>(kcalChart);
      expect([for (final p in chart.points) (p.day, p.value)], [(tue, 500.0)]);
      expect(chart.target, isNull);
      await showOnPage(tester, find.text('Average 20 g protein a day'));
      await showOnPage(tester, find.text('Average 4 g fat a day'));
      await showOnPage(tester, find.text('Average 95 g carbs a day'));

      await showOnPage(tester, find.text('Nutrition targets'));
      expect(
        find.text('Not set: the app can work them out for you'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nutrition targets'));
      await tester.pumpAndSettle();
      expect(
        inSheet(find.text('Fill in the rest to see your targets.')),
        findsOneWidget,
      );
      await tester.tap(inSheet(find.text('Male')));
      await tester.enterText(
        inSheet(find.widgetWithText(TextField, 'Year born')),
        '2000',
      );
      await tester.enterText(
        inSheet(find.widgetWithText(TextField, 'Height')),
        '180',
      );
      final sitting = inSheet(find.text('Mostly sitting'));
      await tester.ensureVisible(sitting);
      await tester.tap(sitting);
      await tester.pumpAndSettle();
      expect(
        inSheet(
          find.text(nb('≈ 2,150 kcal · 95 g protein · 70 g fat · 285 g carbs')),
        ),
        findsOneWidget,
      );
      await tester.tap(inSheet(find.text('Save')));
      await tester.pumpAndSettle();
      expect(find.text('Targets saved'), findsOneWidget);
      expect(
        find.text(
          '${nb('≈ 2,150 kcal · 95 g protein · 70 g fat · 285 g carbs')} a day, '
          'an estimate',
        ),
        findsOneWidget,
      );

      // Each chart's target: the card's words and the dashed line.
      for (final words in [
        'Average 95 g carbs a day · target 285 g carbs',
        'Average 4 g fat a day · target 70 g fat',
        'Average 20 g protein a day · target 95 g protein',
        'Average ≈ 500 kcal a day · target ≈ 2,150 kcal',
      ]) {
        await tester.scrollUntilVisible(
          find.text(words),
          -200,
          scrollable: pageList,
        );
      }
      expect(
        [
          for (final c in tester.widgetList<DayLineChart>(
            find.byType(DayLineChart, skipOffstage: false),
          ))
            c.target,
        ],
        [2150, 95, 70, 285],
      );

      // The owner's own numbers win.
      await showOnPage(tester, find.text('Nutrition targets'));
      await tester.tap(find.text('Nutrition targets'));
      await tester.pumpAndSettle();
      final own = inSheet(find.text('Set my own'));
      await tester.ensureVisible(own);
      await tester.tap(own);
      await tester.pumpAndSettle();
      final kcal = inSheet(find.widgetWithText(TextField, 'Calories'));
      await tester.ensureVisible(kcal);
      await tester.enterText(kcal, '2000');
      // Fat typed too; protein and carbs left blank: no target there.
      final fat = inSheet(find.widgetWithText(TextField, 'Fat'));
      await tester.ensureVisible(fat);
      await tester.enterText(fat, '60');
      await tester.tap(inSheet(find.text('Save')));
      await tester.pumpAndSettle();
      expect(
        find.text('${nb('≈ 2,000 kcal · 60 g fat')} a day, your own'),
        findsOneWidget,
      );

      // The Month view: the day's target and weight.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(navTab('Plan'));
      await tester.pumpAndSettle();
      await openMonth(tester);
      expect(
        find.descendant(
          of: find.byType(DayTotals),
          matching: find.text('Target ${nb('≈ 2,000 kcal · 60 g fat')}'),
        ),
        findsOneWidget,
      );
      expect(find.text('Weight 80.0 kg'), findsOneWidget);
    },
  );

  testWidgets(
    'the charts: one switch for all; a day picked on every food chart; a '
    'point a week for 3 months',
    (tester) async {
      final db = testDatabase();
      final weights = WeightRepository(db);
      await weights.set(tue.add(-2), 80000);
      await weights.set(tue.add(-10), 80500);
      await eat(db, tue, kcal: 500, protein: 20);
      await eat(db, tue.add(-1), kcal: 2000, protein: 100);
      await eat(db, tue.add(-3), kcal: 1500, protein: 80);
      await eat(db, Day(2026, 11, 12), kcal: 1800, protein: 90);
      await pumpWeight(tester, db: db);

      // Month: the weight chart from 23 Nov; a point a day, broken where a
      // day has nothing (the 20th).
      final weight = tester.widget<WeightChart>(find.byType(WeightChart));
      expect((weight.from, weight.to), (Day(2026, 11, 23), tue));
      expect(weight.points, hasLength(2));
      final kcal = find.byType(DayLineChart).first;
      await showOnPage(tester, kcal);
      expect(
        [
          for (final p in tester.widget<DayLineChart>(kcal).points)
            (p.day.day, p.value, p.gapBefore),
        ],
        [(19, 1500.0, false), (21, 2000.0, true), (22, 500.0, false)],
      );
      expect(find.text('Average ≈ 1,330 kcal a day'), findsOneWidget);

      // A tap at the right end picks today, on every food chart.
      await tester.tapAt(tester.getRect(kcal).centerRight - const Offset(9, 0));
      await tester.pumpAndSettle();
      expect(find.text('Tue 22 Dec · ≈ 500 kcal'), findsOneWidget);
      expect(find.text('Tue 22 Dec · 20 g protein'), findsOneWidget);

      // Week: the weight chart's 7 days hold one weigh-in.
      await tester.scrollUntilVisible(
        find.text('Week'),
        -200,
        scrollable: pageList,
      );
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<WeightChart>(find.byType(WeightChart)).points,
        hasLength(1),
      );
      expect(find.text('Tue 22 Dec · ≈ 500 kcal'), findsNothing);

      // 3 months: a point a week, at the middle of its days; 12 Nov counts.
      await tester.tap(find.text('3 mo'));
      await tester.pumpAndSettle();
      await showOnPage(tester, kcal);
      expect(
        [
          for (final p in tester.widget<DayLineChart>(kcal).points)
            (p.first.day, p.last.day, p.value, p.gapBefore),
        ],
        [
          (8, 14, 1800.0, false),
          (13, 19, 1500.0, true),
          (20, 22, 1250.0, false),
        ],
      );
      expect(find.text('Average ≈ 1,450 kcal a day'), findsOneWidget);
      expect(find.text('Tap the line for a week.'), findsNWidgets(2));
      await tester.tapAt(tester.getRect(kcal).centerRight - const Offset(9, 0));
      await tester.pumpAndSettle();
      expect(find.text('20–22 Dec · ≈ 1,250 kcal a day'), findsOneWidget);

      // Nothing for fat: a line of nothing, and words that say so.
      await showOnPage(tester, find.text('Fat'));
      expect(
        find.text('Nothing logged in the last 3 months'),
        findsNWidgets(2),
      );
    },
  );

  testWidgets(
    "the Month view: a day's weight, typed there; none for days to come",
    (tester) async {
      final db = testDatabase();
      await pumpApp(
        tester,
        db: db,
        overrides: [
          clockProvider.overrideWithValue(noon),
          weighInAlertsProvider.overrideWithValue(FakeWeighInAlerts()),
        ],
      );
      await openMonth(tester);
      final weight = find.byType(DayWeight);
      await tester.ensureVisible(weight);
      expect(
        find.descendant(of: weight, matching: find.text('Weight')),
        findsOneWidget,
      );
      await tester.tap(weight);
      await tester.pumpAndSettle();
      await typeWeight(tester, '172');
      expect(find.text('Saved 172.0 lb for today'), findsOneWidget);
      expect(find.text('Weight 172.0 lb'), findsOneWidget);

      // Yesterday: none yet; tomorrow: no row at all.
      Finder cell(Day d) =>
          find.byWidgetPredicate((w) => w is DayCell && w.day == d);
      await tester.tap(cell(tue.add(-1)));
      await tester.pumpAndSettle();
      expect(find.byType(DayWeight), findsOneWidget);
      expect(find.text('Weight 172.0 lb'), findsNothing);
      await tester.tap(cell(tue.add(1)));
      await tester.pumpAndSettle();
      expect(find.byType(DayWeight), findsNothing);

      // More shows the last weigh-in.
      await tester.tap(navTab('More'));
      await tester.pumpAndSettle();
      expect(find.text('Last: 172.0 lb, Tue 22 Dec'), findsOneWidget);
    },
  );
}
