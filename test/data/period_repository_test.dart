import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/plan_settings.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

late AppDatabase db;
late PlanRepository plans;
late PeriodRepository periods;
late ShoppingRepository shop;
late String chili;

Day dec(int day) => Day(2026, 12, day);

Future<String> meal(
  Day day, {
  MealMode mode = MealMode.cook,
  String? leftoverOf,
  int servings = 1,
}) async {
  final id = await plans.addMeal(
    day: day,
    slot: MealSlot.dinner,
    mode: mode,
    recipeId: chili,
    servings: servings,
    people: 1,
  );
  if (leftoverOf != null) {
    await (db.update(db.plannedMeals)..where((m) => m.id.equals(id))).write(
      PlannedMealsCompanion(leftoverOfId: Value(leftoverOf)),
    );
  }
  return id;
}

/// The live meals' days, in order.
Future<List<Day>> mealDays() async => [
  for (final m
      in await (db.select(db.plannedMeals)
            ..where((m) => m.deletedAt.isNull())
            ..orderBy([(m) => OrderingTerm.asc(m.day)]))
          .get())
    m.day,
];

Future<PlannedMeal> mealRow(String id) =>
    (db.select(db.plannedMeals)..where((m) => m.id.equals(id))).getSingle();

void main() {
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    plans = PlanRepository(db);
    periods = PeriodRepository(db, plans);
    shop = ShoppingRepository(db);
    chili = await RecipeRepository(
      db,
    ).saveRecipe(const RecipeDraft(title: 'Chili', servings: 2));
  });
  tearDown(() => db.close());

  test('periods are listed by start; overlaps and bad lengths are '
      'refused', () async {
    final b = await periods.addPeriod(dec(20), dec(26));
    final a = await periods.addPeriod(dec(15), dec(19));
    expect(await periods.periods(), [a, b]);
    expect(await periods.watchPeriods().first, [a, b]);

    await expectLater(
      periods.addPeriod(dec(26), dec(30)),
      throwsA(isA<PeriodOverlap>().having((e) => e.other.id, 'other', b.id)),
    );
    await expectLater(periods.addPeriod(dec(27), dec(26)), throwsArgumentError);
    // 28 days is the longest.
    await periods.addPeriod(dec(27), Day(2027, 1, 23));
    await expectLater(
      periods.addPeriod(Day(2027, 1, 24), Day(2027, 2, 21)),
      throwsArgumentError,
    );
    expect(await periods.periods(), hasLength(3));
  });

  test('new dates delete the meals left outside, with their leftovers, '
      'move the list with the last day, and Undo puts it all back', () async {
    final p = await periods.addPeriod(dec(20), dec(26));
    await meal(dec(20));
    final cooked = await meal(dec(25), servings: 2);
    final leftovers = await meal(
      dec(26),
      mode: MealMode.leftovers,
      leftoverOf: cooked,
    );
    // A cooked meal kept inside, whose leftovers fall outside: it's made
    // for fewer.
    final kept = await meal(dec(22), servings: 2);
    final keptLeftovers = await meal(
      dec(23),
      mode: MealMode.leftovers,
      leftoverOf: kept,
    );
    await shop.setTicked(dec(26), 'onion', true);
    final added = await shop.addItem(dec(26), 'paper towels');

    final edit = await periods.changeDates(p.id, dec(20), dec(22));
    expect(edit.before, p);
    expect(edit.mealIds, unorderedEquals([cooked, leftovers, keptLeftovers]));
    expect(await mealDays(), [dec(20), dec(22)]);
    expect((await mealRow(kept)).servings, 1);
    expect((await periods.periods()).single.end, dec(22));
    final items = await shop.watchItems(dec(22)).first;
    expect(items.map((i) => i.itemKey), containsAll(['onion']));
    expect(items.map((i) => i.id), contains(added));

    await periods.undo(edit);
    expect((await periods.periods()).single, p);
    expect(await mealDays(), [dec(20), dec(22), dec(23), dec(25), dec(26)]);
    expect((await mealRow(kept)).servings, 2);
    expect(await shop.watchItems(dec(26)).first, hasLength(2));
  });

  test('new dates that overlap another period are refused; moving a '
      'period earlier is fine', () async {
    final a = await periods.addPeriod(dec(15), dec(19));
    final b = await periods.addPeriod(dec(20), dec(26));
    await expectLater(
      periods.changeDates(b.id, dec(19), dec(26)),
      throwsA(isA<PeriodOverlap>()),
    );
    await periods.changeDates(a.id, dec(10), dec(16));
    expect((await periods.periods()).first.start, dec(10));
  });

  test('deleting a period deletes its meals; Undo brings both back', () async {
    final p = await periods.addPeriod(dec(20), dec(26));
    final other = await periods.addPeriod(dec(27), dec(30));
    await meal(dec(21));
    await meal(dec(26));
    await meal(dec(27));

    final edit = await periods.deletePeriod(p.id);
    expect(edit.mealIds, hasLength(2));
    expect(await periods.periods(), [other]);
    expect(await mealDays(), [dec(27)]);

    await periods.undo(edit);
    expect(await periods.periods(), [p, other]);
    expect(await mealDays(), [dec(21), dec(26), dec(27)]);
  });

  test('Undo is refused if another period took the days meanwhile', () async {
    final p = await periods.addPeriod(dec(20), dec(26));
    final edit = await periods.deletePeriod(p.id);
    await periods.addPeriod(dec(24), dec(28));
    await expectLater(periods.undo(edit), throwsA(isA<PeriodOverlap>()));
  });

  test(
    'saving a plan gives its days without a period one of their own',
    () async {
      await periods.addPeriod(dec(15), dec(22));
      final week = PlanPeriod(dec(21), dec(27));
      await plans.savePlan(
        period: week,
        shoppingDay: dec(20),
        settings: const PlanSettings(),
        seed: 1,
        meals: [
          PlannedMealDraft(
            day: dec(24),
            slot: MealSlot.dinner,
            mode: MealMode.cook,
            recipeId: chili,
            servings: 1,
            people: 1,
          ),
        ],
      );
      expect(
        [for (final p in await periods.periods()) '${p.start}..${p.end}'],
        ['2026-12-15..2026-12-22', '2026-12-23..2026-12-27'],
      );
    },
  );

  test('deleting several meals at once: leftovers go with their meal; '
      'leftovers alone make their meal for fewer', () async {
    final a = await meal(dec(21), servings: 2);
    final aLeft = await meal(dec(22), mode: MealMode.leftovers, leftoverOf: a);
    final b = await meal(dec(23), servings: 2);
    final bLeft = await meal(dec(24), mode: MealMode.leftovers, leftoverOf: b);

    final ids = await plans.deleteMeals([a, bLeft]);
    expect(ids, unorderedEquals([a, aLeft, bLeft]));
    expect((await mealRow(b)).servings, 1);
    // Nothing chosen, nothing deleted.
    expect(await plans.deleteMeals(const []), isEmpty);

    await plans.restoreMeals(ids);
    expect(await mealDays(), hasLength(4));
    expect((await mealRow(b)).servings, 2);
  });
}
