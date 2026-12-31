import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/reminders/meal_reminders.dart';

late AppDatabase db;
late MealTimeRepository times;
late PlanRepository plans;

/// Monday 21 December 2026, 9:00; a period Mon 21 – Sun 27.
final clock = DateTime(2026, 12, 21, 9);
final mon = Day(2026, 12, 21);
final sun = Day(2026, 12, 27);

Future<String> recipe(
  String title, {
  String ingredients = '',
  List<String> steps = const [],
  int? total,
  int? prep,
  int? lead,
  String? notes,
  List<VariantDraft> variants = const [],
}) => RecipeRepository(db).saveRecipe(
  RecipeDraft(
    title: title,
    servings: 2,
    totalMinutes: total,
    prepMinutes: prep,
    leadTimeMinutes: lead,
    advancePrepNotes: notes,
    variants: variants,
    ingredients: ingredientDraftsFromText(ingredients, newId: newId),
    steps: [for (final s in steps) StepDraft(id: newId(), text: s)],
  ),
);

Future<String> meal(
  Day day,
  String recipeId, {
  MealSlot slot = MealSlot.dinner,
  MealMode mode = MealMode.cook,
  String? variantId,
}) => plans.addMeal(
  day: day,
  slot: slot,
  mode: mode,
  recipeId: recipeId,
  variantId: variantId,
  servings: 2,
  people: 1,
);

void main() {
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    times = MealTimeRepository(db, now: () => clock);
    plans = PlanRepository(db, now: () => clock);
    await PeriodRepository(db, plans).addPeriod(mon, sun);
  });
  tearDown(() => db.close());

  test('usual times: the defaults, then the owner\'s', () async {
    expect(await times.watchUsual().first, defaultMealMinutes);
    await times.setUsual(MealSlot.dinner, 19 * 60);
    await times.setUsual(MealSlot.dinner, 19 * 60 + 15);
    final usual = await times.watchUsual().first;
    expect(usual[MealSlot.dinner], 19 * 60 + 15);
    expect(usual[MealSlot.lunch], 12 * 60 + 30);
  });

  test('a day\'s own time: set, changed (one row), cleared', () async {
    await times.setTime(
      mon,
      MealSlot.dinner,
      kind: MealTimeKind.startAt,
      minutes: 17 * 60,
    );
    await times.setTime(
      mon,
      MealSlot.dinner,
      kind: MealTimeKind.startAt,
      minutes: 17 * 60 + 30,
      remind: false,
    );
    final own = await times.watchTimes(mon, sun).first;
    expect(own.length, 1);
    final usual = await times.watchUsual().first;
    final t = mealTimeOf(usual, own, mon, MealSlot.dinner);
    expect(
      (t.kind, t.minutes, t.remind, t.usual),
      (MealTimeKind.startAt, 1050, false, false),
    );
    expect(mealTimeOf(usual, own, mon, MealSlot.lunch).usual, isTrue);
    expect(
      (await db.select(db.mealTimes).get()).length,
      1,
      reason: 'changed in place',
    );

    await times.clearTime(mon, MealSlot.dinner);
    expect(await times.watchTimes(mon, sun).first, isEmpty);
  });

  test('dishes: times, the way to cook\'s time, preheat, prep ahead', () async {
    final roast = await recipe(
      'Roast chicken',
      total: 90,
      prep: 40,
      lead: 120,
      notes: 'Brine the chicken.',
      steps: ['Pat dry.', 'Preheat the oven to 425°F. Roast.'],
      variants: [
        VariantDraft(id: newId(), name: 'Air fryer', totalMinutes: 50),
      ],
    );
    final detail = (await RecipeRepository(db).loadRecipe(roast))!;
    final airFryer = detail.variants.single.id;
    await meal(mon, roast);
    await meal(mon.add(1), roast, variantId: airFryer);
    final dishes = await times.watchDishes(mon, sun).first;
    expect(dishes.length, 2);
    final d = dishes.first;
    expect(
      (d.title, d.totalMinutes, d.prepMinutes, d.leadMinutes, d.prepNotes),
      ('Roast chicken', 90, 40, 120, 'Brine the chicken.'),
    );
    expect(d.preheat, 'Preheat the oven to 425°F');
    expect(d.thaw, isEmpty);
    expect(dishes.last.totalMinutes, 50, reason: "the air fryer's time");
  });

  test(
    'only cooked meals still planned; leftovers and made ones aren\'t',
    () async {
      final chili = await recipe('Chili', total: 45);
      await meal(mon, chili, mode: MealMode.leftovers);
      final made = await meal(mon, chili, slot: MealSlot.lunch);
      await plans.setStatus(made, MealStatus.made);
      final skipped = await meal(mon.add(1), chili);
      await plans.setStatus(skipped, MealStatus.skipped);
      expect(await times.watchDishes(mon, sun).first, isEmpty);
    },
  );

  test('thaw: food kept frozen for a meal late in the period', () async {
    final fish = await recipe(
      'Salmon',
      ingredients: '1 lb salmon fillets\n1 lemon',
      total: 20,
    );
    await meal(mon, fish);
    await meal(sun, fish);
    final dishes = await times.watchDishes(mon, sun).first;
    expect(dishes.first.thaw, isEmpty, reason: 'fresh on the shopping day');
    expect(dishes.last.thaw, ['the salmon fillets']);
  });

  group('a meal is over (D-455)', () {
    Future<bool> over(int hour, int minute, Day day, MealSlot slot) =>
        MealTimeRepository(
          db,
          now: () => DateTime(2026, 12, 21, hour, minute),
        ).isOver(day, slot);

    test('an hour after its usual time; earlier days are, later ones '
        'aren\'t', () async {
      expect(await over(8, 59, mon, MealSlot.breakfast), isFalse);
      expect(await over(9, 0, mon, MealSlot.breakfast), isTrue);
      expect(await over(19, 0, mon, MealSlot.dinner), isFalse);
      expect(await over(19, 30, mon, MealSlot.dinner), isTrue);
      expect(await over(0, 30, mon.add(-1), MealSlot.dinner), isTrue);
      expect(await over(23, 59, mon.add(1), MealSlot.breakfast), isFalse);
    });

    test('by the owner\'s usual time, and a day\'s own before that', () async {
      await times.setUsual(MealSlot.breakfast, 10 * 60);
      expect(await over(10, 59, mon, MealSlot.breakfast), isFalse);
      expect(await over(11, 0, mon, MealSlot.breakfast), isTrue);
      await times.setTime(
        mon,
        MealSlot.breakfast,
        kind: MealTimeKind.eatAt,
        minutes: 12 * 60,
      );
      expect(await over(12, 59, mon, MealSlot.breakfast), isFalse);
      expect(await over(13, 0, mon, MealSlot.breakfast), isTrue);
      // Starting to cook at noon: half an hour more.
      await times.setTime(
        mon,
        MealSlot.breakfast,
        kind: MealTimeKind.startAt,
        minutes: 12 * 60,
      );
      expect(await over(13, 29, mon, MealSlot.breakfast), isFalse);
      expect(await over(13, 30, mon, MealSlot.breakfast), isTrue);
    });
  });
}
