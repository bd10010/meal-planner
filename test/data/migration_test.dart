import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';

import '../generated_migrations/schema.dart';
import '../generated_migrations/schema_v1.dart' as v1;
import '../generated_migrations/schema_v2.dart' as v2;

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

    final recipe = await db.select(db.recipes).getSingle();
    expect(recipe.title, 'Toast');
    expect(recipe.servings, 4);
    expect(await db.select(db.recipeTags).get(), hasLength(1));
    expect(await db.select(db.plannedMeals).get(), isEmpty);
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

    final meal = await db.select(db.plannedMeals).getSingle();
    expect(meal.recipeId, 'r1');
    expect(meal.day.iso, '2026-12-21');
    expect(await db.select(db.shoppingItems).get(), isEmpty);
    expect(await db.select(db.shoppingPrefs).get(), isEmpty);
    await db.close();
  });
}
