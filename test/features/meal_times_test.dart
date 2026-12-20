import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/reminders/meal_reminders.dart';
import 'package:meal_planner/features/calendar/reminder_providers.dart';
import 'package:meal_planner/services/meal_alerts.dart';

import '../helpers.dart';

/// Tuesday 22 December 2026, noon; a period Mon 21 – Sun 27.
DateTime now() => DateTime(2026, 12, 22, 12);
final mon = Day(2026, 12, 21);
final tue = Day(2026, 12, 22);

/// Records what the app asks to be scheduled.
class FakeMealAlerts implements MealAlerts {
  final syncs = <List<MealReminder>>[];

  List<MealReminder> get last => syncs.last;

  @override
  Future<void> sync(List<MealReminder> reminders) async => syncs.add(reminders);
}

/// The app with Chili (45 min) on today's dinner.
Future<(AppDatabase, FakeMealAlerts)> pumpWithChili(WidgetTester tester) async {
  final db = testDatabase();
  final plans = PlanRepository(db, now: now);
  await PeriodRepository(db, plans).addPeriod(mon, Day(2026, 12, 27));
  final chili = await addRecipe(db, 'Chili', minutes: 45);
  await plans.addMeal(
    day: tue,
    slot: MealSlot.dinner,
    recipeId: chili,
    servings: 2,
    people: 1,
  );
  final alerts = FakeMealAlerts();
  await pumpApp(
    tester,
    db: db,
    overrides: [
      clockProvider.overrideWithValue(now),
      mealAlertsProvider.overrideWithValue(alerts),
    ],
  );
  return (db, alerts);
}

Future<void> openMore(WidgetTester tester, String row) async {
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(row));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the app schedules a start reminder for a cooked meal; '
      'Meal times lists it and the usual times', (tester) async {
    final (_, alerts) = await pumpWithChili(tester);
    final start = alerts.last.single;
    expect(start.kind, ReminderKind.start);
    expect(start.at, DateTime(2026, 12, 22, 17, 35));
    expect(start.title, 'Start Chili in 10 min');

    await openMore(tester, 'Meal times');
    expect(find.widgetWithText(ListTile, 'Breakfast'), findsOneWidget);
    expect(find.text('8:00 am'), findsOneWidget);
    expect(find.text('6:30 pm'), findsOneWidget);
    expect(find.text('Start Chili in 10 min'), findsOneWidget);
    expect(
      find.text('Today, 5:35 pm · 45 min, to eat at 6:30 pm.'),
      findsOneWidget,
    );
  });

  testWidgets("a day's own time on the Calendar: start at, reminders off, "
      'back to the usual time', (tester) async {
    final (db, alerts) = await pumpWithChili(tester);
    await openMore(tester, 'Calendar');

    final dinnerTime = find.text('6:30 pm');
    await scrollTo(tester, dinnerTime);
    await tester.tap(dinnerTime);
    await tester.pumpAndSettle();
    expect(find.text('Dinner, Tue 22 Dec'), findsOneWidget);
    expect(find.text('Your usual time'), findsOneWidget);
    expect(find.text('Start Chili in 10 min'), findsOneWidget);

    // "Start cooking at": the time the reminder worked out, 5:45 pm.
    await tester.tap(find.text('Start cooking at'));
    await tester.pumpAndSettle();
    expect(find.text('5:45 pm'), findsOneWidget);
    expect(find.text('This day only'), findsOneWidget);
    expect(alerts.last.single.at, DateTime(2026, 12, 22, 17, 35));
    expect(
      alerts.last.single.body,
      "You planned to start today's dinner at 5:45 pm.",
    );

    await tester.tap(find.text('Remind me'));
    await tester.pumpAndSettle();
    expect(alerts.last, isEmpty);
    expect(find.text('Reminders are off for this meal.'), findsOneWidget);

    await tester.tap(find.text('Back to the usual time (6:30 pm)'));
    await tester.pumpAndSettle();
    expect(alerts.last.single.body, '45 min, to eat at 6:30 pm.');
    expect(await db.select(db.mealTimes).get(), hasLength(1));
    expect((await db.select(db.mealTimes).getSingle()).deletedAt, isNotNull);

    // The day's header shows the time set.
    await tester.tapAt(const Offset(200, 100)); // close the sheet
    await tester.pumpAndSettle();
    expect(find.text('6:30 pm'), findsOneWidget);
  });

  testWidgets('changing the usual dinner time moves the reminder', (
    tester,
  ) async {
    final (db, alerts) = await pumpWithChili(tester);
    await MealTimeRepository(db).setUsual(MealSlot.dinner, 19 * 60);
    await tester.pumpAndSettle();
    expect(alerts.last.single.at, DateTime(2026, 12, 22, 18, 5));
  });
}
