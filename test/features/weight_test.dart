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

/// The app at [now] with [db], opened on More → Weight and graphs.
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
  await tester.tap(find.text('Weight and graphs'));
  await tester.pumpAndSettle();
  return alerts;
}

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
      await tester.tap(find.text('All'));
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
      // 500 kcal and 20 g protein eaten today, off the plan.
      await db
          .into(db.foodLog)
          .insert(
            FoodLogCompanion.insert(
              day: tue,
              slot: MealSlot.snack,
              name: 'Bagel',
              kcal: const Value(500),
              protein: const Value(20),
            ),
          );
      await pumpWeight(tester, db: db);
      expect(find.text('Average ≈ 500 kcal a day'), findsOneWidget);
      // Today's bar only: days before have nothing, days after are to come.
      await showOnPage(tester, find.byType(DayBarChart).first);
      final bars = tester.widget<DayBarChart>(find.byType(DayBarChart).first);
      expect(bars.values, [null, null, 500, null, null, null, null]);
      expect(bars.target, isNull);
      await showOnPage(tester, find.text('Average 20 g protein a day'));

      await showOnPage(tester, find.text('Targets'));
      expect(
        find.text('Not set: the app can work them out for you'),
        findsOneWidget,
      );
      await tester.tap(find.text('Targets'));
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
      expect(inSheet(find.text('≈ 2,150 kcal · 95 g protein')), findsOneWidget);
      await tester.tap(inSheet(find.text('Save')));
      await tester.pumpAndSettle();
      expect(find.text('Targets saved'), findsOneWidget);
      expect(
        find.text('≈ 2,150 kcal · 95 g protein a day, an estimate'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('Average ≈ 500 kcal a day · target ≈ 2,150 kcal'),
        -200,
        scrollable: pageList,
      );
      expect(
        find.text('Average 20 g protein a day · target 95 g protein'),
        findsOneWidget,
      );

      // The owner's own numbers win.
      await showOnPage(tester, find.text('Targets'));
      await tester.tap(find.text('Targets'));
      await tester.pumpAndSettle();
      final own = inSheet(find.text('Use my own numbers'));
      await tester.ensureVisible(own);
      await tester.tap(own);
      await tester.pumpAndSettle();
      final kcal = inSheet(find.widgetWithText(TextField, 'Calories'));
      await tester.ensureVisible(kcal);
      await tester.enterText(kcal, '2000');
      await tester.tap(inSheet(find.text('Save')));
      await tester.pumpAndSettle();
      expect(find.text('≈ 2,000 kcal a day, your own'), findsOneWidget);

      // The Month view: the day's target and weight.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(navTab('Plan'));
      await tester.pumpAndSettle();
      await openMonth(tester);
      expect(
        find.descendant(
          of: find.byType(DayTotals),
          matching: find.text('Target ≈ 2,000 kcal'),
        ),
        findsOneWidget,
      );
      expect(find.text('Weight 80.0 kg'), findsOneWidget);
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
