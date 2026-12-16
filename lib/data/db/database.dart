import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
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
  ],
)
class AppDatabase extends _$AppDatabase {
  /// The app's database file, or [executor] (tests use an in-memory one).
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'meal_planner'));

  /// Bump this with every schema change, add a migration step and test it
  /// (see CLAUDE.md, "Hazards").
  @override
  int get schemaVersion => 3;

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
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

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
