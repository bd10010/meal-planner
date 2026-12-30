import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/body/weight.dart';
import '../../domain/leftovers/leftovers.dart';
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
    SharedPantries,
    PantryMembers,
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
    SharedPlans,
    PlanMembers,
    MealEaters,
    SyncOutbox,
    SyncState,
    SyncApplying,
    ChosenRecipes,
    Leftovers,
    LeftoverUses,
    MealFormulas,
  ],
  include: {'sync.drift'},
)
class AppDatabase extends _$AppDatabase {
  /// The app's database file, or [executor] (tests use an in-memory one).
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'meal_planner'));

  /// Bump this with every schema change, add a migration step and test it
  /// (see CLAUDE.md, "Hazards").
  @override
  int get schemaVersion => 27;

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
        // The table as it was from v6 to v21, in plain SQL: today's has
        // v22's columns too (L-130).
        await customStatement(
          'CREATE TABLE "pantry_items" ("id" TEXT NOT NULL, '
          '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
          '"deleted_at" TEXT NULL, "name" TEXT NOT NULL, '
          '"item_key" TEXT NOT NULL, "quantity" REAL NULL, '
          '"unit" TEXT NULL, "share_left" REAL NOT NULL DEFAULT 1.0, '
          '"place" TEXT NOT NULL, "added_on" TEXT NOT NULL, '
          '"expires_on" TEXT NULL, "gone_at" TEXT NULL, '
          '"gone_reason" TEXT NULL, PRIMARY KEY (id))',
        );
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
      // v21 (5c-1, D-280, D-281): shared plans, their members, who's
      // eating, and the sync service's outbox, cursors and flag; shared
      // columns on planned meals; the outbox triggers. Plain SQL copied
      // from drift's own (L-087), and the triggers as they were at v21
      // ([_syncTriggersV21]), so a later change to `sync.drift` can't
      // change this step.
      if (step(21)) {
        for (final sql in [
          'CREATE TABLE "shared_plans" ("id" TEXT NOT NULL, '
              '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
              '"deleted_at" TEXT NULL, "name" TEXT NOT NULL, '
              '"start_day" TEXT NOT NULL, "end_day" TEXT NOT NULL, '
              '"owner_id" TEXT NOT NULL, "invite_code" TEXT NOT NULL, '
              'PRIMARY KEY(id))',
          'CREATE TABLE "plan_members" ("id" TEXT NOT NULL, '
              '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
              '"deleted_at" TEXT NULL, '
              '"plan_id" TEXT NOT NULL REFERENCES shared_plans(id), '
              '"profile_id" TEXT NOT NULL, PRIMARY KEY(id))',
          'ALTER TABLE planned_meals ADD COLUMN shared_plan_id TEXT NULL '
              'REFERENCES shared_plans(id)',
          'ALTER TABLE planned_meals ADD COLUMN claimed_by TEXT NULL',
          'ALTER TABLE planned_meals ADD COLUMN guests INTEGER NOT NULL '
              'DEFAULT 0',
          'ALTER TABLE planned_meals ADD COLUMN extra_servings INTEGER '
              'NOT NULL DEFAULT 0',
          'CREATE TABLE "meal_eaters" ("id" TEXT NOT NULL, '
              '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
              '"deleted_at" TEXT NULL, '
              '"meal_id" TEXT NOT NULL REFERENCES planned_meals(id), '
              '"profile_id" TEXT NOT NULL, '
              '"eating" INTEGER NOT NULL DEFAULT 1 CHECK (eating IN (0, 1)), '
              'PRIMARY KEY(id), UNIQUE(meal_id, profile_id))',
          'CREATE TABLE "sync_outbox" ("row_table" TEXT NOT NULL, '
              '"row_id" TEXT NOT NULL, "version" INTEGER NOT NULL DEFAULT 1, '
              '"queued_at" TEXT NOT NULL, PRIMARY KEY(row_table, row_id))',
          'CREATE TABLE "sync_state" ("server_table" TEXT NOT NULL, '
              '"cursor" TEXT NOT NULL, PRIMARY KEY(server_table))',
          'CREATE TABLE "sync_applying" ("id" INTEGER NOT NULL, '
              'PRIMARY KEY(id))',
          ..._syncTriggersV21,
        ]) {
          await customStatement(sql);
        }
      }
      // v22 (5c-3, D-291): shared pantries, their members, and which one
      // an item is in; its outbox triggers. Plain SQL (L-087).
      if (step(22)) {
        for (final sql in [
          'CREATE TABLE "shared_pantries" ("id" TEXT NOT NULL, '
              '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
              '"deleted_at" TEXT NULL, "name" TEXT NOT NULL, '
              '"invite_code" TEXT NOT NULL, PRIMARY KEY(id))',
          'CREATE TABLE "pantry_members" ("id" TEXT NOT NULL, '
              '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
              '"deleted_at" TEXT NULL, '
              '"pantry_id" TEXT NOT NULL REFERENCES shared_pantries(id), '
              '"profile_id" TEXT NOT NULL, PRIMARY KEY(id))',
          'ALTER TABLE pantry_items ADD COLUMN shared_pantry_id TEXT NULL '
              'REFERENCES shared_pantries(id)',
          'ALTER TABLE pantry_items ADD COLUMN added_by TEXT NULL',
          ..._syncTriggersV22,
        ]) {
          await customStatement(sql);
        }
      }
      // v23 (1d2, D-300): recipes to shop for without planning them. Plain
      // SQL (L-087).
      if (step(23)) {
        await customStatement(
          'CREATE TABLE "chosen_recipes" ("id" TEXT NOT NULL, '
          '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
          '"deleted_at" TEXT NULL, '
          '"recipe_id" TEXT NOT NULL REFERENCES recipes (id), '
          '"servings" INTEGER NOT NULL, '
          '"bought" TEXT NOT NULL DEFAULT \'[]\', PRIMARY KEY (id))',
        );
      }
      // v24 (5d, D-301): recipes others can see. The outbox triggers first,
      // then every recipe of yours that isn't deleted becomes Everyone, as
      // new ones start (the column was never shown before), which queues
      // it to go up once signed in.
      if (step(24)) {
        for (final sql in [
          'DROP TRIGGER recipes_sync_update',
          ..._syncTriggersV24,
          "UPDATE recipes SET visibility = 'public' "
              'WHERE own_food_id IS NULL AND deleted_at IS NULL '
              'AND owner_id IN (SELECT id FROM profiles WHERE is_me = 1)',
        ]) {
          await customStatement(sql);
        }
      }

      // v25 (5e, D-312): the recipe a saved copy came from.
      if (step(25)) await m.addColumn(recipes, recipes.copiedFrom);

      // v26 (3a, D-350): cooked dishes that are left over. Plain SQL
      // (L-087). It starts empty: what past meals left isn't known.
      if (step(26)) {
        const row =
            '"id" TEXT NOT NULL, "created_at" TEXT NOT NULL, '
            '"updated_at" TEXT NOT NULL, "deleted_at" TEXT NULL, ';
        for (final sql in const [
          'CREATE TABLE "leftovers" ($row'
              '"title" TEXT NOT NULL, '
              '"recipe_id" TEXT NULL REFERENCES recipes (id), '
              '"meal_id" TEXT NULL REFERENCES planned_meals (id), '
              '"counted" REAL NOT NULL DEFAULT 0.0, '
              '"servings_left" REAL NOT NULL, '
              '"made_on" TEXT NOT NULL, "place" TEXT NOT NULL, '
              '"expires_on" TEXT NULL, "gone_at" TEXT NULL, '
              '"gone_reason" TEXT NULL, PRIMARY KEY (id))',
          'CREATE INDEX leftovers_meal ON leftovers (meal_id)',
          'CREATE TABLE "leftover_uses" ($row'
              '"meal_id" TEXT NOT NULL REFERENCES planned_meals (id), '
              '"leftover_id" TEXT NOT NULL REFERENCES leftovers (id), '
              '"taken" REAL NOT NULL, '
              '"finished" INTEGER NOT NULL DEFAULT 0 '
              'CHECK ("finished" IN (0, 1)), PRIMARY KEY (id))',
          'CREATE INDEX leftover_uses_meal ON leftover_uses (meal_id)',
        ]) {
          await customStatement(sql);
        }
      }

      // v27 (1ai, D-415): meal formulas. Plain SQL (L-087). None to start.
      if (step(27)) {
        await customStatement(
          'CREATE TABLE "meal_formulas" ("id" TEXT NOT NULL, '
          '"created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, '
          '"deleted_at" TEXT NULL, "name" TEXT NOT NULL, '
          '"meals" TEXT NOT NULL DEFAULT \'\', '
          '"parts" TEXT NOT NULL DEFAULT \'[]\', PRIMARY KEY (id))',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// The outbox triggers as `sync.drift` had them at v21: upgrade step 21
  /// makes these (a new database gets `sync.drift`'s own).
  static final _syncTriggersV21 = [
    // Queues a row unless one is already waiting; then counts it again.
    "CREATE TRIGGER planned_meals_sync_insert AFTER INSERT ON planned_meals "
        "WHEN new.shared_plan_id IS NOT NULL "
        "AND NOT EXISTS (SELECT 1 FROM sync_applying) BEGIN "
        "$_queueMealV21 "
        "$_queueRecipeOfMealV21 END",
    "CREATE TRIGGER planned_meals_sync_update AFTER UPDATE ON planned_meals "
        "WHEN new.shared_plan_id IS NOT NULL "
        "AND NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND (old.day IS NOT new.day OR old.slot IS NOT new.slot "
        "OR old.position IS NOT new.position OR old.mode IS NOT new.mode "
        "OR old.recipe_id IS NOT new.recipe_id "
        "OR old.variant_id IS NOT new.variant_id "
        "OR old.title IS NOT new.title OR old.status IS NOT new.status "
        "OR old.leftover_of_id IS NOT new.leftover_of_id "
        "OR old.note IS NOT new.note OR old.deleted_at IS NOT new.deleted_at "
        "OR old.shared_plan_id IS NOT new.shared_plan_id "
        "OR old.claimed_by IS NOT new.claimed_by "
        "OR old.guests IS NOT new.guests "
        "OR old.extra_servings IS NOT new.extra_servings) BEGIN "
        "$_queueMealV21 END",
    "CREATE TRIGGER planned_meals_sync_recipe AFTER UPDATE ON planned_meals "
        "WHEN new.shared_plan_id IS NOT NULL "
        "AND NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND (old.recipe_id IS NOT new.recipe_id "
        "OR old.shared_plan_id IS NOT new.shared_plan_id) BEGIN "
        "$_queueRecipeOfMealV21 END",
    "CREATE TRIGGER meal_eaters_sync_insert AFTER INSERT ON meal_eaters "
        "WHEN NOT EXISTS (SELECT 1 FROM sync_applying) BEGIN "
        "${_queueV21('meal_eaters')} END",
    "CREATE TRIGGER meal_eaters_sync_update AFTER UPDATE ON meal_eaters "
        "WHEN NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND (old.eating IS NOT new.eating "
        "OR old.deleted_at IS NOT new.deleted_at) BEGIN "
        "${_queueV21('meal_eaters')} END",
    "CREATE TRIGGER recipes_sync_update AFTER UPDATE ON recipes "
        "WHEN NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND new.owner_id IN (SELECT p.id FROM profiles p WHERE p.is_me = 1) "
        "AND EXISTS (SELECT 1 FROM planned_meals pm "
        "WHERE pm.recipe_id = new.id AND pm.shared_plan_id IS NOT NULL "
        "AND pm.deleted_at IS NULL) BEGIN "
        "${_queueV21('recipes')} END",
  ];

  static const _queuedAtV21 = "strftime('%Y-%m-%dT%H:%M:%fZ', 'now')";
  static const _requeueV21 =
      'ON CONFLICT (row_table, row_id) DO UPDATE '
      'SET version = version + 1, queued_at = excluded.queued_at;';
  static String _queueV21(String table) =>
      'INSERT INTO sync_outbox (row_table, row_id, version, queued_at) '
      "VALUES ('$table', new.id, 1, $_queuedAtV21) $_requeueV21";
  static final _queueMealV21 = _queueV21('planned_meals');
  static const _queueRecipeOfMealV21 =
      'INSERT INTO sync_outbox (row_table, row_id, version, queued_at) '
      "SELECT 'recipes', r.id, 1, $_queuedAtV21 FROM recipes r "
      'WHERE r.id = new.recipe_id '
      'AND r.owner_id IN (SELECT p.id FROM profiles p WHERE p.is_me = 1) '
      '$_requeueV21';

  /// The pantry's outbox triggers, as `sync.drift` had them at v22.
  static final _syncTriggersV22 = [
    "CREATE TRIGGER pantry_items_sync_insert AFTER INSERT ON pantry_items "
        "WHEN new.shared_pantry_id IS NOT NULL "
        "AND NOT EXISTS (SELECT 1 FROM sync_applying) BEGIN "
        "${_queueV21('pantry_items')} END",
    "CREATE TRIGGER pantry_items_sync_update AFTER UPDATE ON pantry_items "
        "WHEN new.shared_pantry_id IS NOT NULL "
        "AND NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND (old.name IS NOT new.name OR old.item_key IS NOT new.item_key "
        "OR old.quantity IS NOT new.quantity OR old.unit IS NOT new.unit "
        "OR old.share_left IS NOT new.share_left "
        "OR old.place IS NOT new.place OR old.added_on IS NOT new.added_on "
        "OR old.expires_on IS NOT new.expires_on "
        "OR old.gone_at IS NOT new.gone_at "
        "OR old.gone_reason IS NOT new.gone_reason "
        "OR old.deleted_at IS NOT new.deleted_at "
        "OR old.shared_pantry_id IS NOT new.shared_pantry_id "
        "OR old.added_by IS NOT new.added_by) BEGIN "
        "${_queueV21('pantry_items')} END",
  ];

  /// The recipes' outbox triggers, as `sync.drift` had them at v24.
  static final _syncTriggersV24 = [
    "CREATE TRIGGER recipes_sync_insert AFTER INSERT ON recipes "
        "WHEN NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND new.own_food_id IS NULL AND new.visibility <> 'private' "
        "AND new.deleted_at IS NULL "
        "AND new.owner_id IN (SELECT p.id FROM profiles p WHERE p.is_me = 1) "
        "BEGIN ${_queueV21('recipes')} END",
    "CREATE TRIGGER recipes_sync_update AFTER UPDATE ON recipes "
        "WHEN NOT EXISTS (SELECT 1 FROM sync_applying) "
        "AND new.rating IS old.rating AND new.is_favorite IS old.is_favorite "
        "AND new.times_cooked IS old.times_cooked "
        "AND new.last_cooked_at IS old.last_cooked_at "
        "AND new.owner_id IN (SELECT p.id FROM profiles p WHERE p.is_me = 1) "
        "AND ((new.own_food_id IS NULL "
        "AND (new.visibility <> 'private' OR old.visibility <> 'private')) "
        "OR EXISTS (SELECT 1 FROM planned_meals pm "
        "WHERE pm.recipe_id = new.id AND pm.shared_plan_id IS NOT NULL "
        "AND pm.deleted_at IS NULL)) BEGIN "
        "${_queueV21('recipes')} END",
  ];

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
