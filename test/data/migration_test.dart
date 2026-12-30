import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/domain/body/weight.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/planner.dart'
    show FormulaPart, MealFormula;
import 'package:meal_planner/domain/receipts/receipt_match.dart';
import 'package:meal_planner/domain/reminders/meal_reminders.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/data/repositories/chosen_recipe_repository.dart';
import 'package:meal_planner/data/repositories/formula_repository.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/plan_repository.dart';
import 'package:meal_planner/data/repositories/recipe_repository.dart';

import '../generated_migrations/schema.dart';
import '../generated_migrations/schema_v1.dart' as v1;
import '../generated_migrations/schema_v2.dart' as v2;
import '../generated_migrations/schema_v3.dart' as v3;
import '../generated_migrations/schema_v4.dart' as v4;
import '../generated_migrations/schema_v5.dart' as v5;
import '../generated_migrations/schema_v6.dart' as v6;
import '../generated_migrations/schema_v7.dart' as v7;
import '../generated_migrations/schema_v8.dart' as v8;
import '../generated_migrations/schema_v9.dart' as v9;
import '../generated_migrations/schema_v10.dart' as v10;
import '../generated_migrations/schema_v11.dart' as v11;
import '../generated_migrations/schema_v12.dart' as v12;
import '../generated_migrations/schema_v13.dart' as v13;
import '../generated_migrations/schema_v14.dart' as v14;
import '../generated_migrations/schema_v15.dart' as v15;
import '../generated_migrations/schema_v16.dart' as v16;
import '../generated_migrations/schema_v17.dart' as v17;
import '../generated_migrations/schema_v19.dart' as v19;
import '../generated_migrations/schema_v20.dart' as v20;
import '../generated_migrations/schema_v21.dart' as v21;
import '../generated_migrations/schema_v22.dart' as v22;
import '../generated_migrations/schema_v23.dart' as v23;
import '../generated_migrations/schema_v24.dart' as v24;
import '../generated_migrations/schema_v25.dart' as v25;
import '../generated_migrations/schema_v26.dart' as v26;
import 'sync_trigger_checks.dart';

/// Schema upgrades, checked against the snapshots in `drift_schemas/`.
/// After a schema change: bump `schemaVersion`, add the step, then
/// `dart run drift_dev schema dump lib/data/db/database.dart drift_schemas/`
/// and `dart run drift_dev schema generate drift_schemas/
/// test/generated_migrations/`, and add a test here.
void main() {
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v1 → v2 adds the meal plan tables and keeps the recipes', () async {
    final schema = await verifier.schemaAt(1);
    final old = v1.DatabaseAtV1(schema.newConnection());
    const at = "'2026-12-14T12:00:00.000'";
    await old.customStatement(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await old.customStatement(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Toast')",
    );
    await old.customStatement(
      'INSERT INTO tags (id, created_at, updated_at, kind, name) '
      "VALUES ('t1', $at, $at, 'mealType', 'Breakfast')",
    );
    await old.customStatement(
      "INSERT INTO recipe_tags (recipe_id, tag_id) VALUES ('r1', 't1')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 2);

    // Plain SQL for recipes in tests that stop at an old version: today's
    // row class may read columns added later, L-116.
    final recipe = await db
        .customSelect('SELECT title, servings FROM recipes')
        .getSingle();
    expect(recipe.read<String>('title'), 'Toast');
    expect(recipe.read<int>('servings'), 4);
    expect(await db.select(db.recipeTags).get(), hasLength(1));
    // Plain SQL: today's row class has v15's `portion` (L-125).
    expect(
      await db.customSelect('SELECT id FROM planned_meals').get(),
      isEmpty,
    );
    expect(await db.select(db.planPresets).get(), isEmpty);
    await db.close();
  });

  test('v2 → v3 adds the shopping tables and keeps the plan', () async {
    final schema = await verifier.schemaAt(2);
    final old = v2.DatabaseAtV2(schema.newConnection());
    const at = "'2026-12-15T12:00:00.000'";
    await old.customStatement(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await old.customStatement(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await old.customStatement(
      'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, '
      'mode, recipe_id, servings, people) '
      "VALUES ('m1', $at, $at, '2026-12-21', 'dinner', 'cook', 'r1', 2, 1)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 3);

    // Plain SQL: today's row class has v15's `portion` (L-125).
    final meal = await db
        .customSelect('SELECT recipe_id, day FROM planned_meals')
        .getSingle();
    expect(meal.read<String>('recipe_id'), 'r1');
    expect(meal.read<String>('day'), '2026-12-21');
    expect(await db.select(db.shoppingItems).get(), isEmpty);
    expect(await db.select(db.shoppingPrefs).get(), isEmpty);
    await db.close();
  });

  test('v3 → v4 makes shopping periods from the plans, meals and list '
      '(D-040)', () async {
    final schema = await verifier.schemaAt(3);
    final old = v3.DatabaseAtV3(schema.newConnection());
    const at = "'2026-12-15T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    // The default preset shops on Saturday (6).
    await sql(
      'INSERT INTO plan_presets (id, created_at, updated_at, name, settings, '
      "is_default) VALUES ('p1', $at, $at, 'School week', "
      '\'{"shoppingDay":6}\', 1)',
    );
    // A plan for the rest of the week, Tue 15 – Sun 20, shopped Tue 15,
    // with a meal; a plan saved again for the same days (it overlaps).
    for (final id in ['plan1', 'plan2']) {
      await sql(
        'INSERT INTO meal_plans (id, created_at, updated_at, start_day, '
        'end_day, shopping_day, settings, seed) '
        "VALUES ('$id', $at, $at, '2026-12-15', '2026-12-20', "
        "'2026-12-15', '{}', 1)",
      );
    }
    Future<void> meal(String id, String day, {String? deleted}) => sql(
      'INSERT INTO planned_meals (id, created_at, updated_at, deleted_at, '
      'day, slot, mode, recipe_id, servings, people) '
      "VALUES ('$id', $at, $at, ${deleted ?? 'NULL'}, '$day', 'dinner', "
      "'cook', 'r1', 2, 1)",
    );
    await meal('m1', '2026-12-16');
    // Added by hand next Tuesday, outside any plan.
    await meal('m2', '2026-12-22');
    // A deleted meal makes no period.
    await meal('m3', '2027-01-12', deleted: at);
    // A tick on the plan's list.
    await sql(
      'INSERT INTO shopping_items (id, created_at, updated_at, trip_end, '
      "item_key, checked_at) VALUES ('t1', $at, $at, '2026-12-20', "
      "'onion', $at)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 4);

    final periods = await (db.select(
      db.shoppingPeriods,
    )..orderBy([(p) => OrderingTerm.asc(p.startDay)])).get();
    expect(
      [for (final p in periods) '${p.startDay}..${p.endDay}'],
      // The plan's days, then the weekly trip (shop Saturday: Sunday to
      // Saturday) around the meal added by hand, from the plan's end.
      ['2026-12-15..2026-12-20', '2026-12-21..2026-12-26'],
    );
    expect(periods.every((p) => p.deletedAt == null), isTrue);
    // Everything else is as it was; the tick still ends the first period.
    expect(
      await db.customSelect('SELECT id FROM planned_meals').get(),
      hasLength(3),
    );
    final tick = await db.select(db.shoppingItems).getSingle();
    expect(tick.tripEnd, Day(2026, 12, 20));
    expect(tick.tripEnd, periods.first.endDay);
    await db.close();
  });

  test('v4 → v5 adds nutrition per serving and clears the samples\' '
      'guessed costs (D-080, D-083)', () async {
    final schema = await verifier.schemaAt(4);
    final old = v4.DatabaseAtV4(schema.newConnection());
    const at = "'2026-12-16T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    Future<void> recipe(String id, String title, String source, int? cents) =>
        sql(
          'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
          'source_type, cost_per_serving_cents) '
          "VALUES ('$id', $at, $at, 'me', '$title', '$source', "
          "${cents ?? 'NULL'})",
        );
    // A sample still at its seed cost: cleared.
    await recipe('r1', 'Chili con carne', 'sample', 230);
    // A sample whose cost the owner changed: kept.
    await recipe('r2', 'Beef tacos', 'sample', 300);
    // The owner's own recipe that happens to share a sample's name and
    // cost: kept.
    await recipe('r3', 'Greek salad', 'manual', 230);
    // An import with a cost typed in: kept.
    await recipe('r4', 'Lasagna', 'url', 410);
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 5);

    // Plain SQL: today's row class reads columns added later (L-116).
    final rows = {
      for (final r in await db.customSelect('SELECT * FROM recipes').get())
        r.read<String>('id'): r.data,
    };
    expect(rows['r1']!['cost_per_serving_cents'], isNull);
    expect(rows['r2']!['cost_per_serving_cents'], 300);
    expect(rows['r3']!['cost_per_serving_cents'], 230);
    expect(rows['r4']!['cost_per_serving_cents'], 410);
    for (final r in rows.values) {
      expect(r['calories_per_serving'], isNull);
      expect(r['protein_grams_per_serving'], isNull);
      expect(r['fat_grams_per_serving'], isNull);
      expect(r['carbs_grams_per_serving'], isNull);
      expect(r['nutrition_source'], isNull);
    }

    // The new columns take numbers and a source.
    await (db.update(db.recipes)..where((r) => r.id.equals('r4'))).write(
      const RecipesCompanion(
        caloriesPerServing: Value(448),
        proteinGramsPerServing: Value(30),
        fatGramsPerServing: Value(21),
        carbsGramsPerServing: Value(37.5),
        nutritionSource: Value(NutritionSource.site),
      ),
    );
    final lasagna = await db
        .customSelect(
          'SELECT carbs_grams_per_serving AS carbs, nutrition_source AS source '
          "FROM recipes WHERE id = 'r4'",
        )
        .getSingle();
    expect(lasagna.read<double>('carbs'), 37.5);
    expect(lasagna.read<String>('source'), NutritionSource.site.name);
    await db.close();
  });

  test('v5 → v6 adds the pantry and settings, and keeps the meals', () async {
    final schema = await verifier.schemaAt(5);
    final old = v5.DatabaseAtV5(schema.newConnection());
    const at = "'2026-12-17T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      'calories_per_serving) '
      "VALUES ('r1', $at, $at, 'me', 'Chili', 520)",
    );
    await sql(
      'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, '
      'mode, recipe_id, servings, people, status) '
      "VALUES ('m1', $at, $at, '2026-12-18', 'dinner', 'cook', 'r1', 2, 1, "
      "'made')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 6);

    final meal = await db
        .customSelect('SELECT recipe_id, day FROM planned_meals')
        .getSingle();
    expect(meal.read<String>('day'), '2026-12-18');
    expect(meal.read<String>('recipe_id'), 'r1');
    final chili = await db
        .customSelect('SELECT calories_per_serving AS kcal FROM recipes')
        .getSingle();
    expect(chili.read<double>('kcal'), 520);
    expect(await db.select(db.pantryItems).get(), isEmpty);
    expect(await db.select(db.appSettings).get(), isEmpty);

    // The new tables take rows: an item, what a meal took, a setting.
    await db
        .into(db.pantryItems)
        .insert(
          PantryItemsCompanion.insert(
            id: const Value('p1'),
            name: 'milk',
            itemKey: 'milk',
            quantity: const Value(1),
            unit: const Value('gallon'),
            place: PantryPlace.fridge,
            addedOn: Day(2026, 12, 19),
            expiresOn: Value(Day(2026, 12, 26)),
          ),
        );
    await db
        .into(db.pantryUses)
        .insert(
          PantryUsesCompanion.insert(mealId: 'm1', itemId: 'p1', taken: 0.125),
        );
    await db
        .into(db.appSettings)
        .insert(
          AppSettingsCompanion.insert(name: 'auto_made_since', value: 'x'),
        );
    final milk = await db.select(db.pantryItems).getSingle();
    expect(milk.shareLeft, 1);
    expect(milk.expiresOn, Day(2026, 12, 26));
    expect(milk.goneReason, isNull);
    expect((await db.select(db.pantryUses).getSingle()).finished, isFalse);
    await db.close();
  });

  test('v6 → v7 adds receipts, and keeps the pantry and settings', () async {
    final schema = await verifier.schemaAt(6);
    final old = v6.DatabaseAtV6(schema.newConnection());
    const at = "'2026-12-17T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO pantry_items (id, created_at, updated_at, name, item_key, '
      'quantity, unit, share_left, place, added_on, expires_on) '
      "VALUES ('p1', $at, $at, 'milk', 'milk', 1, 'gallon', 0.5, 'fridge', "
      "'2026-12-17', '2026-12-24')",
    );
    await sql(
      "INSERT INTO app_settings (name, value, updated_at) "
      "VALUES ('auto_made_since', '2026-12-17', $at)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 7);

    final milk = await db.select(db.pantryItems).getSingle();
    expect(
      (milk.name, milk.shareLeft, milk.expiresOn),
      ('milk', 0.5, Day(2026, 12, 24)),
    );
    expect((await db.select(db.appSettings).getSingle()).value, '2026-12-17');
    expect(await db.select(db.receipts).get(), isEmpty);

    // The new tables take rows: a receipt, a line that added the milk, and
    // an answer.
    await db
        .into(db.receipts)
        .insert(
          ReceiptsCompanion.insert(
            id: const Value('r1'),
            store: const Value('Kroger'),
            shoppedOn: Day(2026, 12, 17),
          ),
        );
    await db
        .into(db.receiptLines)
        .insert(
          ReceiptLinesCompanion.insert(
            receiptId: 'r1',
            position: 0,
            printed: 'KRO WHOLE MILK GAL',
            cents: 349,
            kind: ReceiptKind.food,
            pantryItemId: const Value('p1'),
          ),
        );
    await db
        .into(db.receiptAliases)
        .insert(
          ReceiptAliasesCompanion.insert(
            store: 'Kroger',
            printedKey: 'kro whole milk gal',
            name: const Value('whole milk'),
          ),
        );
    final line = await db.select(db.receiptLines).getSingle();
    expect(
      (line.kind, line.savedCents, line.pantryItemId),
      (ReceiptKind.food, 0, 'p1'),
    );
    expect((await db.select(db.receiptAliases).getSingle()).name, 'whole milk');
    await db.close();
  });

  test(
    'v7 → v8 adds the food log and meal times, and keeps the meals and receipts',
    () async {
      final schema = await verifier.schemaAt(7);
      final old = v7.DatabaseAtV7(schema.newConnection());
      const at = "'2026-12-20T12:00:00.000'";
      Future<void> sql(String s) => old.customStatement(s);
      await sql(
        'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, '
        'mode, title, servings, people) '
        "VALUES ('m1', $at, $at, '2026-12-19', 'dinner', 'eatOut', "
        "'Pizza', 1, 1)",
      );
      await sql(
        'INSERT INTO receipts (id, created_at, updated_at, store, shopped_on) '
        "VALUES ('r1', $at, $at, 'Kroger', '2026-12-18')",
      );
      await old.close();

      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 8);

      final meal = await db
          .customSelect('SELECT title, day FROM planned_meals')
          .getSingle();
      expect(
        (meal.read<String>('title'), meal.read<String>('day')),
        ('Pizza', '2026-12-19'),
      );
      expect((await db.select(db.receipts).getSingle()).store, 'Kroger');
      expect(await db.select(db.foodLog).get(), isEmpty);

      // The new table takes rows: what was eaten of the meal, and an apple.
      await db
          .into(db.foodLog)
          .insert(
            FoodLogCompanion.insert(
              day: Day(2026, 12, 19),
              slot: MealSlot.dinner,
              mealId: const Value('m1'),
              name: 'Pizza',
              kcal: const Value(900),
            ),
          );
      await db
          .into(db.foodLog)
          .insert(
            FoodLogCompanion.insert(
              day: Day(2026, 12, 19),
              slot: MealSlot.snack,
              name: '1 apple',
              servings: const Value(2),
              estimated: const Value(true),
            ),
          );
      final rows = await (db.select(
        db.foodLog,
      )..orderBy([(r) => OrderingTerm.asc(r.name)])).get();
      expect(
        [for (final r in rows) (r.name, r.servings, r.kcal, r.estimated)],
        [('1 apple', 2.0, null, true), ('Pizza', 1.0, 900.0, false)],
      );
      await db
          .into(db.mealTimes)
          .insert(
            MealTimesCompanion.insert(
              day: Day(2026, 12, 19),
              slot: MealSlot.dinner,
              kind: MealTimeKind.startAt,
              minutes: 17 * 60,
            ),
          );
      final time = await db.select(db.mealTimes).getSingle();
      expect(
        (time.kind, time.minutes, time.remind),
        (MealTimeKind.startAt, 1020, true),
      );
      await db.close();
    },
  );

  test('v8 → v9 adds weight, and keeps the food log and settings', () async {
    final schema = await verifier.schemaAt(8);
    final old = v8.DatabaseAtV8(schema.newConnection());
    const at = "'2026-12-20T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO food_log (id, created_at, updated_at, day, slot, name, '
      "servings, estimated) VALUES ('f1', $at, $at, '2026-12-19', 'snack', "
      "'1 apple', 1, 1)",
    );
    await sql(
      'INSERT INTO app_settings (name, value, updated_at) '
      "VALUES ('meal_time_dinner', '1110', $at)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 9);

    expect((await db.select(db.foodLog).getSingle()).name, '1 apple');
    expect((await db.select(db.appSettings).getSingle()).value, '1110');
    expect(await db.select(db.weightLog).get(), isEmpty);

    await db
        .into(db.weightLog)
        .insert(
          WeightLogCompanion.insert(day: Day(2026, 12, 20), grams: 78200),
        );
    final w = await db.select(db.weightLog).getSingle();
    expect(
      (w.day, w.grams, w.source, w.deletedAt),
      (Day(2026, 12, 20), 78200, WeightSource.app, null),
    );
    await db.close();
  });

  test('v9 → v10 adds own ingredients, and keeps weight and recipes', () async {
    final schema = await verifier.schemaAt(9);
    final old = v9.DatabaseAtV9(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    await old.customStatement(
      'INSERT INTO weight_log (id, created_at, updated_at, day, grams, '
      "source) VALUES ('w1', $at, $at, '2026-12-20', 78200, 'app')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 10);

    expect((await db.select(db.weightLog).getSingle()).grams, 78200);
    // Plain SQL: today's row class has v14's `meals` (L-125).
    Future<List<QueryRow>> foods() => db
        .customSelect(
          'SELECT name, amount, kcal, price_cents, deleted_at FROM own_foods',
        )
        .get();
    expect(await foods(), isEmpty);
    await db.customStatement(
      'INSERT INTO own_foods (id, created_at, updated_at, name, amount) '
      "VALUES ('o1', '2026-12-21T12:00:00.000', "
      "'2026-12-21T12:00:00.000', 'protein bar', '1 bar')",
    );
    final f = (await foods()).single;
    expect(
      (
        f.read<String>('name'),
        f.read<String>('amount'),
        f.read<double>('kcal'),
        f.read<int?>('price_cents'),
        f.read<String?>('deleted_at'),
      ),
      ('protein bar', '1 bar', 0.0, null, null),
    );
    await db.close();
  });
  test('v10 → v11 adds recipes.kind, every recipe a recipe', () async {
    final schema = await verifier.schemaAt(10);
    final old = v10.DatabaseAtV10(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      "servings) VALUES ('r1', $at, $at, 'me', 'Chili', 6)",
    );
    await sql(
      'INSERT INTO own_foods (id, created_at, updated_at, name, amount, kcal) '
      "VALUES ('o1', $at, $at, 'protein bar', '1 bar', 190)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 11);

    // Plain SQL: the column is gone from today's row class (v12, D-107).
    final r = await db
        .customSelect('SELECT title, servings, kind FROM recipes')
        .getSingle();
    expect(
      (
        r.read<String>('title'),
        r.read<int>('servings'),
        r.read<String>('kind'),
      ),
      ('Chili', 6, 'recipe'),
    );
    expect(
      (await db.customSelect('SELECT kcal FROM own_foods').getSingle())
          .read<double>('kcal'),
      190,
    );
    await db.close();
  });

  test('v11 → v12 drops recipes.kind: meal parts become recipes', () async {
    final schema = await verifier.schemaAt(11);
    final old = v11.DatabaseAtV11(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      "servings, kind) VALUES ('r1', $at, $at, 'me', 'Chili', 6, 'recipe')",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      "servings, kind) VALUES ('p1', $at, $at, 'me', 'PB&J sandwich', 1, "
      "'part')",
    );
    await sql(
      'INSERT INTO ingredients (id, created_at, updated_at, name) '
      "VALUES ('i1', $at, $at, 'peanut butter')",
    );
    await sql(
      'INSERT INTO recipe_ingredients (id, recipe_id, position, ingredient_id, '
      "name, raw_text) VALUES ('ri1', 'p1', 0, 'i1', 'peanut butter', "
      "'2 tbsp peanut butter')",
    );
    await sql(
      'INSERT INTO food_log (id, created_at, updated_at, day, slot, '
      "recipe_id, servings, name) VALUES ('f1', $at, $at, '2026-12-21', "
      "'lunch', 'p1', 1, 'PB&J sandwich')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 12);

    // Plain SQL: today's row class has v13's columns (L-087).
    Future<List<String>> strings(String q) async => [
      for (final r in await db.customSelect(q).get())
        r.data.values.first as String,
    ];
    expect(
      (await strings(
        'SELECT title FROM recipes WHERE deleted_at IS NULL',
      )).toSet(),
      {'Chili', 'PB&J sandwich'},
    );
    expect(
      await strings(
        "SELECT raw_text FROM recipe_ingredients WHERE recipe_id = 'p1'",
      ),
      ['2 tbsp peanut butter'],
    );
    expect(await strings('SELECT recipe_id FROM food_log'), ['p1']);
    await db.close();
  });

  test('v12 → v13 adds sides: none, and an empty "Goes with"', () async {
    final schema = await verifier.schemaAt(12);
    final old = v12.DatabaseAtV12(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chicken Parmesan')",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r2', $at, $at, 'me', 'Garlic bread')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 13);

    // Plain SQL: today's row class has v14's columns (L-087, L-125).
    final row = await db
        .customSelect(
          'SELECT side_count, only_listed_sides FROM recipes '
          "WHERE id = 'r1'",
        )
        .getSingle();
    expect(row.read<int>('side_count'), 0);
    expect(row.read<int>('only_listed_sides'), 0);
    await db.customStatement(
      'INSERT INTO recipe_sides (id, recipe_id, position, side_recipe_id) '
      "VALUES ('s1', 'r1', 0, 'r2')",
    );
    final sides = await db
        .customSelect('SELECT side_recipe_id FROM recipe_sides')
        .get();
    expect([for (final r in sides) r.read<String>('side_recipe_id')], ['r2']);
    await db.close();
  });

  test('v13 → v14: own ingredients get meals (none), recipes ownFoodId; '
      'the item recipes are made at start', () async {
    final schema = await verifier.schemaAt(13);
    final old = v13.DatabaseAtV13(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await sql(
      'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
      "kcal, protein) VALUES ('f1', $at, $at, 'Chips', '1 bag (28 g)', "
      '150, 2)',
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 14);
    // Plain SQL: today's row class has v16's columns (L-125).
    final meals = await db.customSelect('SELECT meals FROM own_foods').get();
    expect(meals.single.read<String>('meals'), '');
    await db.close();

    // The item recipes are made at start, on today's schema.
    final today = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(today, today.schemaVersion);
    final foods = OwnFoodRepository(today);
    final chips = (await foods.all()).single;
    expect(chips.meals, isEmpty);
    await foods.publish();
    final recipes = await today.select(today.recipes).get();
    expect(
      {for (final r in recipes) r.title: r.ownFoodId},
      {'Chili': null, 'Chips': 'f1'},
    );
    // The Library still has only the recipe.
    expect(await RecipeRepository(today).watchCount().first, 1);
    await today.close();
  });

  test('v14 → v15: planned meals get the owner\'s portion, 1 serving '
      '(D-140)', () async {
    final schema = await verifier.schemaAt(14);
    final old = v14.DatabaseAtV14(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await sql(
      'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, '
      'mode, recipe_id, servings, people) '
      "VALUES ('m1', $at, $at, '2026-12-23', 'dinner', 'cook', 'r1', 2, 2)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 15);

    // Plain SQL: v21 added columns to planned_meals (L-125).
    Future<QueryRow> meal() => db
        .customSelect(
          'SELECT recipe_id, servings, people, portion FROM planned_meals',
        )
        .getSingle();
    final m = await meal();
    expect(
      (
        m.read<String>('recipe_id'),
        m.read<int>('servings'),
        m.read<int>('people'),
        m.read<double>('portion'),
      ),
      ('r1', 2, 2, 1.0),
    );
    // A half takes.
    await db.customStatement(
      "UPDATE planned_meals SET portion = 1.5 WHERE id = 'm1'",
    );
    expect((await meal()).read<double>('portion'), 1.5);
    await db.close();
  });

  test('v15 → v16: own foods get a place and bought (none): Ingredients as '
      'they were (D-180)', () async {
    final schema = await verifier.schemaAt(15);
    final old = v15.DatabaseAtV15(schema.newConnection());
    const at = "'2026-12-21T12:00:00.000'";
    await old.customStatement(
      'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
      "kcal, protein, meals) VALUES ('f1', $at, $at, 'Chips', "
      "'1 bag (28 g)', 150, 2, 'lunch')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 16);
    // Plain SQL: today's row class has v17's columns (L-125).
    final chips = (await db
        .customSelect('SELECT name, place, bought, meals FROM own_foods')
        .getSingle());
    expect(
      (
        chips.read<String>('name'),
        chips.read<String>('place'),
        chips.read<String>('bought'),
        chips.read<String>('meals'),
      ),
      ('Chips', '', '', 'lunch'),
    );
    await db.close();
  });

  test('v16 → v17: own foods get a course (food): none is a drink, My '
      'foods as they were (D-210)', () async {
    final schema = await verifier.schemaAt(16);
    final old = v16.DatabaseAtV16(schema.newConnection());
    const at = "'2026-12-22T12:00:00.000'";
    await old.customStatement(
      'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
      "kcal, protein, meals, place, bought) VALUES ('f1', $at, $at, "
      "'Milk', '1 cup (244 g)', 122, 8, 'breakfast', '', '')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 17);
    final foods = OwnFoodRepository(db);
    final milk = (await foods.all()).single;
    expect(
      (milk.name, milk.course, milk.bought),
      ('Milk', ItemCourse.food, null),
    );
    expect(milk.meals, {MealSlot.breakfast});
    // Marked a drink, it reads as one.
    await db.customStatement("UPDATE own_foods SET course = 'drink'");
    expect((await foods.all()).single.isDrink, isTrue);
    await db.close();
  });

  test('v17 → v18: recipes get no dish and version order 0: no versions '
      '(D-230)', () async {
    final schema = await verifier.schemaAt(17);
    final old = v17.DatabaseAtV17(schema.newConnection());
    const at = "'2026-12-22T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 18);
    final chili = await db.select(db.recipes).getSingle();
    expect((chili.title, chili.dishId, chili.versionOrder), ('Chili', null, 0));
    await db.close();
  });

  group("v16 → v19: an own food's numbers may be unknown (D-241)", () {
    const at = "'2026-12-22T12:00:00.000'";

    Future<void> fill(Future<void> Function(String) sql) async {
      await sql(
        'INSERT INTO profiles (id, created_at, updated_at, display_name, '
        "is_me) VALUES ('me', $at, $at, 'Me', 1)",
      );
      // Left blank (saved as 0 before v19), typed in, and calories only.
      await sql(
        'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
        "meals) VALUES ('f1', $at, $at, 'Grandma cookies', '1 cookie', "
        "'lunch')",
      );
      await sql(
        'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
        'kcal, protein, fat, carbs, price_cents) VALUES '
        "('f2', $at, $at, 'Chips', '1 bag (28 g)', 150, 2, 10, 15, 199)",
      );
      await sql(
        'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
        "kcal) VALUES ('f3', $at, $at, 'Soup', '1 can', 200)",
      );
      // The item recipes, as publish made them.
      for (final (id, food, kcal) in [
        ('r1', 'f1', '0'),
        ('r2', 'f2', '150'),
        ('r3', 'f3', '200'),
      ]) {
        await sql(
          'INSERT INTO recipes (id, created_at, updated_at, owner_id, '
          'title, calories_per_serving, protein_grams_per_serving, '
          "own_food_id) VALUES ('$id', $at, $at, 'me', '$id', $kcal, 0, "
          "'$food')",
        );
      }
    }

    test('all four 0 becomes unknown, in the item recipe too; typed '
        'numbers stay', () async {
      final schema = await verifier.schemaAt(16);
      final old = v16.DatabaseAtV16(schema.newConnection());
      await fill(old.customStatement);
      await old.close();

      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 19);
      final foods = {
        for (final f in await OwnFoodRepository(db).all()) f.id: f,
      };
      final cookies = foods['f1']!;
      expect(
        (cookies.kcal, cookies.protein, cookies.fat, cookies.carbs),
        (null, null, null, null),
      );
      expect(cookies.meals, {MealSlot.lunch});
      final chips = foods['f2']!;
      expect(
        (chips.kcal, chips.protein, chips.fat, chips.carbs, chips.priceCents),
        (150.0, 2.0, 10.0, 15.0, 199),
      );
      // Calories but nothing else: the zeros may be real; kept.
      expect((foods['f3']!.kcal, foods['f3']!.protein), (200.0, 0.0));
      final recipes = {
        for (final r in await db.select(db.recipes).get())
          r.id: (r.caloriesPerServing, r.proteinGramsPerServing),
      };
      expect(recipes, {
        'r1': (null, null),
        'r2': (150.0, 0.0),
        'r3': (200.0, 0.0),
      });
      // Blank is saved as blank now, and 0 as 0.
      await db.customStatement(
        'INSERT INTO own_foods (id, created_at, updated_at, name, amount, '
        "kcal) VALUES ('f4', $at, $at, 'Water', '1 cup', 0)",
      );
      final water = (await OwnFoodRepository(
        db,
      ).all()).firstWhere((f) => f.id == 'f4');
      expect((water.kcal, water.protein), (0.0, null));
      await db.close();
    });

    test('the table is made again from what it has: v17\'s column comes '
        'along', () async {
      // From v17 (1w's `course`): the rebuild must keep it.
      final schema = await verifier.schemaAt(17);
      final old = v17.DatabaseAtV17(schema.newConnection());
      await fill(old.customStatement);
      await old.customStatement(
        "UPDATE own_foods SET course = 'drink' WHERE id = 'f2'",
      );
      await old.close();

      final db = AppDatabase(schema.newConnection());
      final rows = await db
          .customSelect('SELECT id, course, kcal FROM own_foods ORDER BY id')
          .get();
      expect(
        [
          for (final r in rows)
            (
              r.read<String>('id'),
              r.read<String>('course'),
              r.read<double?>('kcal'),
            ),
        ],
        [('f1', '', null), ('f2', 'drink', 150.0), ('f3', '', 200.0)],
      );
      final sql = await db
          .customSelect(
            "SELECT sql FROM sqlite_master WHERE name = 'own_foods'",
          )
          .getSingle();
      expect(sql.read<String>('sql'), isNot(contains('NOT NULL DEFAULT 0')));
      await db.close();
    });
  });

  test('v19 → v20: profiles get an account (none): the phone never signed '
      'in, recipes keep their owner (D-277)', () async {
    final schema = await verifier.schemaAt(19);
    final old = v19.DatabaseAtV19(schema.newConnection());
    const at = "'2026-12-27T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Me', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 20);
    // Plain SQL: only the newest version's test reads with row classes
    // (L-125).
    final me = await db
        .customSelect('SELECT id, display_name, is_me, user_id FROM profiles')
        .getSingle();
    expect(
      (
        me.read<String>('id'),
        me.read<String>('display_name'),
        me.read<bool>('is_me'),
        me.readNullable<String>('user_id'),
      ),
      ('me', 'Me', true, null),
    );
    final chili = await db
        .customSelect('SELECT title, owner_id FROM recipes')
        .getSingle();
    expect(
      (chili.read<String>('title'), chili.read<String>('owner_id')),
      ('Chili', 'me'),
    );
    await db.close();
  });

  test('v20 → v21: shared plans and the outbox; every dish stays your own, '
      'nothing is queued, and the triggers work (5c-1, D-281)', () async {
    final schema = await verifier.schemaAt(20);
    final old = v20.DatabaseAtV20(schema.newConnection());
    const at = "'2027-01-02T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me, '
      "user_id) VALUES ('me', $at, $at, 'Ben', 1, 'u1')",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Tacos')",
    );
    await sql(
      'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, mode, '
      'recipe_id, servings, people, portion) VALUES '
      "('m1', $at, $at, '2027-01-03', 'dinner', 'cook', 'r1', 4, 2, 1.5)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 21);
    expect(await sharedColumnsOf(db, 'm1'), [null, null, 0, 0]);
    final m1 = await db.select(db.plannedMeals).getSingle();
    expect(
      (m1.recipeId, m1.servings, m1.people, m1.portion, m1.sharedPlanId),
      ('r1', 4, 2, 1.5, null),
    );
    expect(await outbox(db), isEmpty);
    expect(await db.select(db.sharedPlans).get(), isEmpty);
    expect(await db.select(db.syncState).get(), isEmpty);
    expect(await db.select(db.syncApplying).get(), isEmpty);
    await checkSyncTriggers(db);
    await db.close();
  });

  test('v21 → v22: shared pantries; the food at home stays in My pantry, '
      'nothing is queued, and the triggers work (5c-3, D-291)', () async {
    final schema = await verifier.schemaAt(21);
    final old = v21.DatabaseAtV21(schema.newConnection());
    const at = "'2026-12-28T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me, '
      "user_id) VALUES ('me', $at, $at, 'Ben', 1, 'u1')",
    );
    await sql(
      'INSERT INTO pantry_items (id, created_at, updated_at, name, item_key, '
      'quantity, unit, share_left, place, added_on, expires_on) VALUES '
      "('milk', $at, $at, 'milk', 'milk', 1, 'gal', 0.5, 'fridge', "
      "'2026-12-26', '2027-01-02')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 22);
    final milk = await db
        .customSelect(
          'SELECT name, quantity, share_left, expires_on, shared_pantry_id, '
          'added_by FROM pantry_items',
        )
        .getSingle();
    expect(
      (
        milk.read<String>('name'),
        milk.read<double>('quantity'),
        milk.read<double>('share_left'),
        milk.read<String>('expires_on'),
        milk.readNullable<String>('shared_pantry_id'),
        milk.readNullable<String>('added_by'),
      ),
      ('milk', 1.0, 0.5, '2027-01-02', null, null),
    );
    expect(await outbox(db), isEmpty);
    await checkPantryTriggers(db);
    await db.close();
  });

  test('v22 → v23: chosen recipes, none yet; the shopping list keeps its '
      'ticks (1d2, D-300)', () async {
    final schema = await verifier.schemaAt(22);
    final old = v22.DatabaseAtV22(schema.newConnection());
    const at = "'2026-12-28T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Ben', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      "servings) VALUES ('r1', $at, $at, 'me', 'Chili', 6)",
    );
    await sql(
      'INSERT INTO shopping_items (id, created_at, updated_at, trip_end, '
      "item_key, checked_at) VALUES ('t1', $at, $at, '2027-01-03', 'onion', "
      '$at)',
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);
    expect(await db.select(db.chosenRecipes).get(), isEmpty);
    final tick = await db
        .customSelect('SELECT item_key, checked_at FROM shopping_items')
        .getSingle();
    expect(tick.read<String>('item_key'), 'onion');
    expect(tick.readNullable<String>('checked_at'), isNotNull);

    await db.close();

    // The repository reads recipes with today's columns (L-125).
    final today = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(today, today.schemaVersion);
    final chosen = ChosenRecipeRepository(today);
    await chosen.choose({'r1': null});
    final chili = (await chosen.watch().first).single;
    expect((chili.title, chili.servings), ('Chili', 6));
    expect(chili.bought, isEmpty);
    await today.close();
  });

  test('v23 → v24: your recipes become Everyone and wait to go up; single '
      'items, deleted ones and other people\'s stay as they were, and the '
      'triggers work (5d, D-301)', () async {
    final schema = await verifier.schemaAt(23);
    final old = v23.DatabaseAtV23(schema.newConnection());
    const at = "'2026-12-29T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Ben', 1), ('sam', $at, $at, 'Sam', 0)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, deleted_at, owner_id, '
      'title, own_food_id, rating) VALUES '
      "('r1', $at, $at, NULL, 'me', 'Chili', NULL, 5), "
      "('old', $at, $at, $at, 'me', 'Old soup', NULL, NULL), "
      "('item1', $at, $at, NULL, 'me', 'Chips', 'f1', NULL), "
      "('samsR', $at, $at, NULL, 'sam', 'Brownies', NULL, NULL)",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 24);
    final rows = await db
        .customSelect('SELECT id, visibility, rating FROM recipes ORDER BY id')
        .get();
    expect(
      {
        for (final r in rows)
          r.read<String>('id'): r.read<String>('visibility'),
      },
      {
        'item1': 'private',
        'old': 'private',
        'r1': 'public',
        'samsR': 'private',
      },
    );
    expect(
      rows.singleWhere((r) => r.read<String>('id') == 'r1').read<int>('rating'),
      5,
    );
    expect(await outbox(db), {'recipes:r1': 1});
    await checkRecipeTriggers(db);
    // The rule for shared dishes still holds. (Its recipes are Only me.)
    await db.customStatement(
      "UPDATE recipes SET visibility = 'private' WHERE id = 'r1'",
    );
    await db.customStatement("DELETE FROM recipes WHERE id = 'samsR'");
    await db.customStatement("DELETE FROM profiles WHERE id = 'sam'");
    await checkSyncTriggers(db);
    await db.close();
  });

  test('v24 → v25: recipes stay as they were, with no original; nothing '
      'waits to go up, and the triggers work (5e, D-312)', () async {
    final schema = await verifier.schemaAt(24);
    final old = v24.DatabaseAtV24(schema.newConnection());
    const at = "'2026-12-29T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Ben', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
      "visibility, rating) VALUES ('r1', $at, $at, 'me', 'Chili', "
      "'private', 5)",
    );
    await sql('DELETE FROM sync_outbox');
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 25);
    final r = await db.select(db.recipes).getSingle();
    expect((r.title, r.rating, r.copiedFrom), ('Chili', 5, null));
    expect(await outbox(db), isEmpty);
    await checkRecipeTriggers(db);
    await db.close();
  });

  test('v25 → v26: the leftovers list starts empty and works; the meals stay '
      'as they were (3a, D-350)', () async {
    final schema = await verifier.schemaAt(25);
    final old = v25.DatabaseAtV25(schema.newConnection());
    const at = "'2026-12-29T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Ben', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await sql(
      'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, '
      'mode, recipe_id, servings, people, status) VALUES '
      "('old', $at, $at, '2026-12-28', 'dinner', 'cook', 'r1', 4, 1, 'made'), "
      "('new', $at, $at, '2026-12-29', 'dinner', 'cook', 'r1', 4, 1, "
      "'planned')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 26);
    expect(await db.select(db.leftovers).get(), isEmpty);
    expect(await db.select(db.plannedMeals).get(), hasLength(2));
    await PlanRepository(db).setStatus('new', MealStatus.made);
    final dish = await db.select(db.leftovers).getSingle();
    expect((dish.title, dish.servingsLeft), ('Chili', 3.0));
    await db.close();
  });

  test('v26 → v27: no meal formulas to start, and one can be saved; the '
      'recipes stay (1ai, D-415)', () async {
    final schema = await verifier.schemaAt(26);
    final old = v26.DatabaseAtV26(schema.newConnection());
    const at = "'2026-12-30T12:00:00.000'";
    Future<void> sql(String s) => old.customStatement(s);
    await sql(
      'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
      "VALUES ('me', $at, $at, 'Ben', 1)",
    );
    await sql(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Chili')",
    );
    await old.close();

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 27);
    expect((await db.select(db.recipes).getSingle()).title, 'Chili');
    final repo = FormulaRepository(db);
    expect(await repo.all(), isEmpty);
    const f = MealFormula(
      id: '',
      name: 'Chili night',
      meals: {MealSlot.dinner},
      parts: [
        FormulaPart(recipeIds: ['r1']),
      ],
    );
    final id = await repo.save(f);
    expect((await repo.all()).single, f.copyWith(id: id));
    await db.close();
  });
}
