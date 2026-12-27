import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/body/weight.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/receipts/receipt_match.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/shopping/aisles.dart';
import '../seed/tags.dart';
import 'old_sample_costs.dart';
import 'tables.dart';

export 'tables.dart' show newId;

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Profiles,
    Recipes,
    Tags,
    RecipeTags,
    RecipeVariants,
    RecipeSteps,
    Ingredients,
    RecipeIngredients,
    RecipeTools,
    Comments,
    Likes,
    PlanPresets,
    MealPlans,
    PlannedMeals,
    ShoppingItems,
    ShoppingPrefs,
    ShoppingPeriods,
    PantryItems,
    PantryUses,
    AppSettings,
    Receipts,
    ReceiptLines,
    ReceiptAliases,
    FoodLog,
    MealTimes,
    WeightLog,
    OwnFoods,
    RecipeSides,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// The app's database file, or [executor] (tests use an in-memory one).
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'meal_planner'));

  /// Bump this with every schema change, add a migration step and test it
  /// (see CLAUDE.md, "Hazards").
  @override
  int get schemaVersion => 20;

  /// v19's step (D-241): `own_foods` again with `kcal`, `protein`, `fat`
  /// and `carbs` nullable, every other column as it was; a food whose four
  /// numbers are all 0 had them left blank (the sheet showed 0 as blank
  /// and saved blank as 0), so they become null, in its item recipe too.
  Future<void> _ownFoodNumbersNullable() async {
    final row = await customSelect(
      "SELECT sql FROM sqlite_master WHERE type = 'table' "
      "AND name = 'own_foods'",
    ).getSingle();
    var create = row.read<String>('sql');
    final head = RegExp(r'^CREATE TABLE\s+"?own_foods"?');
    if (!head.hasMatch(create)) throw StateError('own_foods: $create');
    create = create.replaceFirst(head, 'CREATE TABLE "own_foods_v19"');
    for (final c in const ['kcal', 'protein', 'fat', 'carbs']) {
      final column = RegExp(
        '"?$c"? REAL NOT NULL DEFAULT (?:\\(?0(?:\\.0)?\\)?)',
      );
      if (!column.hasMatch(create)) throw StateError('own_foods.$c: $create');
      create = create.replaceFirst(column, '"$c" REAL NULL');
    }
    await customStatement(create);
    await customStatement('INSERT INTO own_foods_v19 SELECT * FROM own_foods');
    await customStatement('DROP TABLE own_foods');
    await customStatement('ALTER TABLE own_foods_v19 RENAME TO own_foods');
    await customStatement(
      'UPDATE own_foods SET kcal = NULL, protein = NULL, fat = NULL, '
      'carbs = NULL WHERE kcal = 0 AND protein = 0 AND fat = 0 AND carbs = 0',
    );
    await customStatement(
      'UPDATE recipes SET calories_per_serving = NULL, '
      'protein_grams_per_serving = NULL, fat_grams_per_serving = NULL, '
      'carbs_grams_per_serving = NULL WHERE own_food_id IN '
      '(SELECT id FROM own_foods WHERE kcal IS NULL)',
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seed();
    },
    onUpgrade: (m, from, to) async {
      // Each step runs when the upgrade passes its version. The migration
      // tests stop at older versions ([to] < [schemaVersion]), so a step
      // must not run past [to] (L-087).
      bool step(int version) => from < version && version <= to;

      // v2 (1c): meal plans.
      if (step(2)) {
        await m.createTable(planPresets);
        await m.createTable(mealPlans);
        // The table as it was from v2 to v14, in plain SQL: today's has
        // v15's `portion` too (L-130).
        await customStatement(
          'CREATE TABLE "planned_meals" ("id" TEXT NOT NULL, '
          '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
          '"deleted_at" TEXT NULL, "day" TEXT NOT NULL, '
          '"slot" TEXT NOT NULL, "position" INTEGER NOT NULL DEFAULT 0, '
          '"mode" TEXT NOT NULL, '
          '"recipe_id" TEXT NULL REFERENCES recipes (id), '
          '"variant_id" TEXT NULL, "title" TEXT NULL, '
          '"servings" INTEGER NOT NULL, "people" INTEGER NOT NULL, '
          '"locked" INTEGER NOT NULL DEFAULT 0 CHECK ("locked" IN (0, 1)), '
          '"status" TEXT NOT NULL DEFAULT \'planned\', '
          '"leftover_of_id" TEXT NULL REFERENCES planned_meals (id), '
          '"plan_id" TEXT NULL REFERENCES meal_plans (id), '
          '"note" TEXT NULL, PRIMARY KEY (id))',
        );
        await m.createIndex(plannedMealsDay);
      }
      // v3 (1d): the shopping list's ticks, hand-added items and choices.
      if (step(3)) {
        await m.createTable(shoppingItems);
        await m.createTable(shoppingPrefs);
        await m.createIndex(shoppingItemsTrip);
      }
      // v4 (1c2): shopping periods, made from what was planned so far.
      if (step(4)) {
        await m.createTable(shoppingPeriods);
        await _periodsFromHistory();
      }
      // v5 (1h): a recipe's own nutrition per serving (D-083, D-085); the
      // samples' guessed costs go (D-080). Plain SQL, so later changes to
      // the table can't break this step (D-041).
      if (step(5)) {
        for (final column in [
          'calories_per_serving REAL NULL',
          'protein_grams_per_serving REAL NULL',
          'fat_grams_per_serving REAL NULL',
          'carbs_grams_per_serving REAL NULL',
          'nutrition_source TEXT NULL',
        ]) {
          await customStatement('ALTER TABLE recipes ADD COLUMN $column');
        }
        await _clearSampleCosts();
      }
      // v6 (2a): the pantry, what cooking takes from it, and the phone's
      // settings (D-065).
      if (step(6)) {
        await m.createTable(pantryItems);
        await m.createTable(pantryUses);
        await m.createIndex(pantryUsesMeal);
        await m.createTable(appSettings);
      }
      // v7 (2b): scanned receipts, their lines (the price history) and
      // what the owner said each text is (D-067).
      if (step(7)) {
        await m.createTable(receipts);
        await m.createTable(receiptLines);
        await m.createIndex(receiptLinesKey);
        await m.createTable(receiptAliases);
        await m.createIndex(receiptAliasesText);
      }
      // v8 (3b): the food log (D-090) and meal times (D-091).
      if (step(8)) {
        await m.createTable(foodLog);
        await m.createIndex(foodLogDay);
        await m.createTable(mealTimes);
        await m.createIndex(mealTimesDay);
      }
      // v9 (3c): weight (D-102).
      if (step(9)) {
        await m.createTable(weightLog);
        await m.createIndex(weightLogDay);
      }
      // v10 (1i): the owner's own ingredients (D-104).
      if (step(10)) {
        // The table as it was at v10, in plain SQL: today's has v14's
        // `meals` too (L-087).
        await customStatement(
          'CREATE TABLE "own_foods" ("id" TEXT NOT NULL, '
          '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
          '"deleted_at" TEXT NULL, "name" TEXT NOT NULL, '
          '"amount" TEXT NOT NULL, "kcal" REAL NOT NULL DEFAULT 0.0, '
          '"protein" REAL NOT NULL DEFAULT 0.0, '
          '"fat" REAL NOT NULL DEFAULT 0.0, '
          '"carbs" REAL NOT NULL DEFAULT 0.0, "price_cents" INTEGER NULL, '
          '"price_amount" TEXT NULL, PRIMARY KEY(id))',
        );
      }
      // v11 (1j): meal parts are recipes of their own kind (D-106). Plain
      // SQL, as drift writes the column (L-087, D-041).
      if (step(11)) {
        await customStatement(
          "ALTER TABLE recipes ADD COLUMN kind TEXT NOT NULL DEFAULT 'recipe'",
        );
      }
      // v12: no more meal parts (D-107): every row of `recipes` is a
      // recipe again, so the column goes (SQLite 3.35+, bundled by
      // sqlite3_flutter_libs). What was a meal part shows as a recipe.
      if (step(12)) {
        await customStatement('ALTER TABLE recipes DROP COLUMN kind');
      }
      // v13 (1c3): the sides a recipe goes with, and how many (D-115).
      // Plain SQL that copies drift's own column text (L-087).
      if (step(13)) {
        for (final column in [
          'side_count INTEGER NOT NULL DEFAULT 0',
          'only_listed_sides INTEGER NOT NULL DEFAULT 0 '
              'CHECK ("only_listed_sides" IN (0, 1))',
        ]) {
          await customStatement('ALTER TABLE recipes ADD COLUMN $column');
        }
        await m.createTable(recipeSides);
      }
      // v14 (1m): single items (D-108): the meals an own ingredient may be
      // planned for, and the one-line recipe standing for it. Plain SQL
      // (L-087). The recipes themselves are made when the app starts
      // (`OwnFoodRepository.publish`).
      if (step(14)) {
        await customStatement(
          "ALTER TABLE own_foods ADD COLUMN meals TEXT NOT NULL DEFAULT ''",
        );
        await customStatement(
          'ALTER TABLE recipes ADD COLUMN own_food_id TEXT NULL',
        );
      }
      // v15 (1q): the owner's portion of a planned meal (D-140). Plain SQL
      // (L-087).
      if (step(15)) {
        await customStatement(
          'ALTER TABLE planned_meals ADD COLUMN portion REAL NOT NULL '
          'DEFAULT 1.0',
        );
      }
      // v16 (1t): restaurant and store food (D-180): where it's bought and
      // whether it's a store's or a restaurant's. Plain SQL (L-087).
      if (step(16)) {
        await customStatement(
          "ALTER TABLE own_foods ADD COLUMN place TEXT NOT NULL DEFAULT ''",
        );
        await customStatement(
          "ALTER TABLE own_foods ADD COLUMN bought TEXT NOT NULL DEFAULT ''",
        );
      }

      // v17 (1w, D-210): a single item may be a drink.
      if (step(17)) {
        await customStatement(
          "ALTER TABLE own_foods ADD COLUMN course TEXT NOT NULL DEFAULT ''",
        );
      }
      // v18 (1y): versions of a recipe (D-230): the dish they share and
      // the order they were added. Plain SQL (L-087).
      if (step(18)) {
        await customStatement(
          'ALTER TABLE recipes ADD COLUMN dish_id TEXT NULL',
        );
        await customStatement(
          'ALTER TABLE recipes ADD COLUMN version_order INTEGER NOT NULL '
          'DEFAULT 0',
        );
      }
      // v19 (1z, D-241): an own food's numbers may be unknown (null), not
      // 0. SQLite can't drop NOT NULL from a column, so the table is made
      // again from its own CREATE statement with the four numbers
      // nullable: whatever other columns it has by then (v17's) come
      // along. Plain SQL (L-087).
      if (step(19)) {
        await _ownFoodNumbersNullable();
      }
      // v20 (5b): a profile's account, once signed in (D-272, D-277).
      // Plain SQL (L-087).
      if (step(20)) {
        await customStatement(
          'ALTER TABLE profiles ADD COLUMN user_id TEXT NULL',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Fills the new shopping periods from the saved plans, the meals and
  /// the shopping list's items (D-040, `periodsFromHistory`). Reads with
  /// plain SQL, so a later change to these tables can't break this step.
  Future<void> _periodsFromHistory() async {
    Future<List<QueryRow>> rows(String sql) => customSelect(sql).get();
    final plans = [
      for (final r in await rows(
        'SELECT start_day, end_day FROM meal_plans WHERE deleted_at IS NULL',
      ))
        PlanPeriod(
          Day.parse(r.read<String>('start_day')),
          Day.parse(r.read<String>('end_day')),
        ),
    ];
    final days = [
      for (final r in await rows(
        'SELECT DISTINCT day FROM planned_meals WHERE deleted_at IS NULL',
      ))
        Day.parse(r.read<String>('day')),
      for (final r in await rows(
        'SELECT DISTINCT trip_end FROM shopping_items '
        'WHERE deleted_at IS NULL',
      ))
        Day.parse(r.read<String>('trip_end')),
    ];

    // The shopping weekday the weekly trips used (D-036): the default
    // preset's, else the last used, else Sunday.
    var weekday = const PlanSettings().shoppingDay;
    final preset = await rows(
      'SELECT settings FROM plan_presets WHERE deleted_at IS NULL '
      'ORDER BY is_default DESC, is_last_used DESC, LOWER(name) LIMIT 1',
    );
    if (preset.isNotEmpty) {
      try {
        weekday = PlanSettings.fromJson(
          jsonDecode(preset.single.read<String>('settings'))
              as Map<String, Object?>,
        ).shoppingDay;
      } on Object {
        // Unreadable settings: keep Sunday.
      }
    }

    final periods = periodsFromHistory(
      plans: plans,
      days: days,
      shoppingWeekday: weekday,
    );
    await batch((b) {
      b.insertAll(shoppingPeriods, [
        for (final p in periods)
          ShoppingPeriodsCompanion.insert(startDay: p.start, endDay: p.end),
      ]);
    });
  }

  /// Clears each sample recipe's cost while it's still the one it was saved
  /// with ([oldSampleCostCents]); a cost the owner changed stays.
  Future<void> _clearSampleCosts() async {
    for (final MapEntry(key: title, value: cents)
        in oldSampleCostCents.entries) {
      await customStatement(
        'UPDATE recipes SET cost_per_serving_cents = NULL '
        "WHERE source_type = 'sample' AND title = ? "
        'AND cost_per_serving_cents = ?',
        [title, cents],
      );
    }
  }

  /// The owner's profile and the starter tags.
  Future<void> _seed() async {
    await into(profiles).insert(
      ProfilesCompanion.insert(displayName: 'Me', isMe: const Value(true)),
    );
    await batch((b) {
      b.insertAll(tags, [
        for (final MapEntry(key: kind, value: names) in seedTags.entries)
          for (final name in names)
            TagsCompanion.insert(kind: kind, name: name),
      ]);
    });
  }
}
