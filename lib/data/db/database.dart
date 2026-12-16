import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/plan_settings.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/shopping/aisles.dart';
import '../seed/tags.dart';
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
  ],
)
class AppDatabase extends _$AppDatabase {
  /// The app's database file, or [executor] (tests use an in-memory one).
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'meal_planner'));

  /// Bump this with every schema change, add a migration step and test it
  /// (see CLAUDE.md, "Hazards").
  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seed();
    },
    onUpgrade: (m, from, to) async {
      // v2 (1c): meal plans.
      if (from < 2) {
        await m.createTable(planPresets);
        await m.createTable(mealPlans);
        await m.createTable(plannedMeals);
        await m.createIndex(plannedMealsDay);
      }
      // v3 (1d): the shopping list's ticks, hand-added items and choices.
      if (from < 3) {
        await m.createTable(shoppingItems);
        await m.createTable(shoppingPrefs);
        await m.createIndex(shoppingItemsTrip);
      }
      // v4 (1c2): shopping periods, made from what was planned so far.
      if (from < 4) {
        await m.createTable(shoppingPeriods);
        await _periodsFromHistory();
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
