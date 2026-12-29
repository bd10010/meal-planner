import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';

/// What the outbox holds, as `table:row id → version`.
Future<Map<String, int>> outbox(AppDatabase db) async => {
  for (final r
      in await db
          .customSelect(
            'SELECT row_table, row_id, version FROM sync_outbox '
            'ORDER BY row_table, row_id',
          )
          .get())
    '${r.read<String>('row_table')}:${r.read<String>('row_id')}': r.read<int>(
      'version',
    ),
};

/// The outbox triggers (`sync.drift`, D-271), checked on [db], which must
/// hold the me profile `me` and its recipe `r1` (and may hold more). Run
/// on a new database and on one upgraded to v21, so both have the same
/// triggers.
Future<void> checkSyncTriggers(AppDatabase db) async {
  Future<void> sql(String s) => db.customStatement(s);
  const at = "'2027-01-02T12:00:00.000'";
  await sql('DELETE FROM sync_outbox');
  await sql(
    'INSERT INTO profiles (id, created_at, updated_at, display_name, is_me) '
    "VALUES ('sam', $at, $at, 'Sam', 0)",
  );
  await sql(
    'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
    "VALUES ('samsR', $at, $at, 'sam', 'Brownies')",
  );
  await sql(
    'INSERT INTO shared_plans (id, created_at, updated_at, name, start_day, '
    "end_day, owner_id, invite_code) VALUES ('game', $at, $at, 'Game night', "
    "'2027-01-09', '2027-01-09', 'me', 'K7QM4X2P')",
  );
  Future<void> addMeal(String id, {String? plan, String? recipe}) => sql(
    'INSERT INTO planned_meals (id, created_at, updated_at, day, slot, mode, '
    'recipe_id, servings, people, shared_plan_id) VALUES '
    "('$id', $at, $at, '2027-01-09', 'dinner', 'cook', "
    "${recipe == null ? 'NULL' : "'$recipe'"}, 2, 1, "
    "${plan == null ? 'NULL' : "'$plan'"})",
  );

  // Your own dish: nothing goes up.
  await addMeal('own', recipe: 'r1');
  await sql("UPDATE planned_meals SET note = 'x' WHERE id = 'own'");
  expect(await outbox(db), isEmpty, reason: 'own dishes stay on the phone');

  // A shared dish with your recipe: the dish and the recipe.
  await addMeal('tacos', plan: 'game', recipe: 'r1');
  expect(await outbox(db), {'planned_meals:tacos': 1, 'recipes:r1': 1});

  // A shared dish with Sam's recipe: only the dish (Sam sends the recipe).
  await addMeal('brownies', plan: 'game', recipe: 'samsR');
  expect((await outbox(db)).keys, isNot(contains('recipes:samsR')));

  // A shared column changes: queued again (version 2). A phone's own
  // column (portion, people, servings, locked) changes: not queued.
  await sql("UPDATE planned_meals SET claimed_by = 'me' WHERE id = 'tacos'");
  await sql(
    'UPDATE planned_meals SET portion = 1.5, people = 3, servings = 3, '
    "locked = 1 WHERE id = 'brownies'",
  );
  // The same value written again isn't a change either.
  await sql("UPDATE planned_meals SET claimed_by = 'me' WHERE id = 'tacos'");
  var box = await outbox(db);
  expect(box['planned_meals:tacos'], 2);
  expect(box['planned_meals:brownies'], 1);

  // Your own dish moved onto the plan: it goes up with its recipe.
  await sql('DELETE FROM sync_outbox');
  await sql(
    "UPDATE planned_meals SET shared_plan_id = 'game' WHERE id = 'own'",
  );
  expect(await outbox(db), {'planned_meals:own': 1, 'recipes:r1': 1});

  // Your recipe edited while a shared dish uses it: queued. Sam's: not.
  await sql('DELETE FROM sync_outbox');
  await sql("UPDATE recipes SET title = 'Fish tacos' WHERE id = 'r1'");
  await sql("UPDATE recipes SET title = 'Fudge brownies' WHERE id = 'samsR'");
  expect(await outbox(db), {'recipes:r1': 1});

  // Who's eating: an insert and a change, not the same value again.
  await sql('DELETE FROM sync_outbox');
  await sql(
    'INSERT INTO meal_eaters (id, created_at, updated_at, meal_id, '
    "profile_id, eating) VALUES ('e1', $at, $at, 'tacos', 'sam', 0)",
  );
  await sql("UPDATE meal_eaters SET eating = 0 WHERE id = 'e1'");
  expect(await outbox(db), {'meal_eaters:e1': 1});
  await sql("UPDATE meal_eaters SET eating = 1 WHERE id = 'e1'");
  expect(await outbox(db), {'meal_eaters:e1': 2});

  // While sync applies server rows, nothing is queued.
  await sql('DELETE FROM sync_outbox');
  await sql('INSERT INTO sync_applying (id) VALUES (1)');
  await addMeal('fromServer', plan: 'game', recipe: 'r1');
  await sql("UPDATE planned_meals SET guests = 2 WHERE id = 'tacos'");
  await sql("UPDATE recipes SET title = 'Tacos' WHERE id = 'r1'");
  await sql(
    'INSERT INTO meal_eaters (id, created_at, updated_at, meal_id, '
    "profile_id) VALUES ('e2', $at, $at, 'tacos', 'me')",
  );
  expect(await outbox(db), isEmpty, reason: 'applying server rows');
  await sql('DELETE FROM sync_applying');

  // A deleted shared dish goes up as a delete (D-005).
  await sql("UPDATE planned_meals SET deleted_at = $at WHERE id = 'brownies'");
  expect(await outbox(db), {'planned_meals:brownies': 1});
}

/// The recipes' outbox triggers (v24, D-301), checked on [db] as
/// [checkSyncTriggers] is, with its me profile `me`: yours go up unless
/// they're Only me.
Future<void> checkRecipeTriggers(AppDatabase db) async {
  Future<void> sql(String s) => db.customStatement(s);
  const at = "'2027-01-02T12:00:00.000'";
  await sql('DELETE FROM sync_outbox');
  await sql(
    'INSERT OR IGNORE INTO profiles (id, created_at, updated_at, '
    "display_name, is_me) VALUES ('alex', $at, $at, 'Alex', 0)",
  );
  Future<void> add(
    String id, {
    String owner = 'me',
    String visibility = 'public',
    bool item = false,
  }) => sql(
    'INSERT INTO recipes (id, created_at, updated_at, owner_id, title, '
    "visibility, own_food_id) VALUES ('$id', $at, $at, '$owner', '$id', "
    "'$visibility', ${item ? "'chips'" : 'NULL'})",
  );
  Future<void> change(String id, String what) =>
      sql("UPDATE recipes SET $what WHERE id = '$id'");
  Future<void> clear() => sql('DELETE FROM sync_outbox');

  // New: everyone's and friends' go up. Not Only me, a single item, or
  // someone else's.
  await add('soup');
  await add('stew', visibility: 'friends');
  await add('secret', visibility: 'private');
  await add('chips', item: true);
  await add('theirs', owner: 'alex');
  expect(await outbox(db), {'recipes:soup': 1, 'recipes:stew': 1});

  // Changed: the same ones.
  await clear();
  for (final id in ['soup', 'stew', 'secret', 'chips', 'theirs']) {
    await change(id, "title = '$id 2'");
  }
  expect(await outbox(db), {'recipes:soup': 1, 'recipes:stew': 1});

  // What's yours alone sends nothing.
  await clear();
  for (final what in [
    'rating = 5',
    'is_favorite = 1',
    'times_cooked = 1',
    'last_cooked_at = $at',
  ]) {
    await change('soup', what);
  }
  expect(await outbox(db), isEmpty, reason: 'ratings stay on the phone');

  // Becoming Only me goes up once more (to be emptied there), then never.
  await change('soup', "visibility = 'private'");
  expect(await outbox(db), {'recipes:soup': 1});
  await clear();
  await change('soup', "title = 'My soup'");
  expect(await outbox(db), isEmpty);
  // And back; and deleted.
  await change('soup', "visibility = 'public'");
  await change('soup', 'deleted_at = $at');
  expect(await outbox(db), {'recipes:soup': 2});
  await clear();

  // Not while applying server rows.
  await sql('INSERT INTO sync_applying (id) VALUES (1)');
  await add('fromServer');
  await change('stew', "title = 'Stew'");
  await sql('DELETE FROM sync_applying');
  expect(await outbox(db), isEmpty, reason: 'applying server rows');
}

/// The pantry's outbox triggers (v22, D-291), checked on [db] as
/// [checkSyncTriggers] is: only a shared pantry's food goes up.
Future<void> checkPantryTriggers(AppDatabase db) async {
  Future<void> sql(String s) => db.customStatement(s);
  const at = "'2027-01-02T12:00:00.000'";
  await sql('DELETE FROM sync_outbox');
  await sql(
    'INSERT INTO shared_pantries (id, created_at, updated_at, name, '
    "invite_code) VALUES ('flat', $at, $at, 'Apartment', 'K7QM4X2P')",
  );
  Future<void> add(String id, {String? pantry}) => sql(
    'INSERT INTO pantry_items (id, created_at, updated_at, name, item_key, '
    'place, added_on, shared_pantry_id) VALUES '
    "('$id', $at, $at, 'milk', 'milk', 'fridge', '2027-01-02', "
    "${pantry == null ? 'NULL' : "'$pantry'"})",
  );

  // My pantry's food stays on the phone, whatever happens to it.
  await add('mine');
  await sql("UPDATE pantry_items SET share_left = 0.5 WHERE id = 'mine'");
  expect(await outbox(db), isEmpty, reason: 'My pantry stays on the phone');

  // Shared food: put in, then once more for each real change.
  await add('ours', pantry: 'flat');
  expect(await outbox(db), {'pantry_items:ours': 1});
  await sql("UPDATE pantry_items SET share_left = 0.5 WHERE id = 'ours'");
  await sql("UPDATE pantry_items SET share_left = 0.5 WHERE id = 'ours'");
  expect(await outbox(db), {'pantry_items:ours': 2});
  for (final (i, change) in [
    "name = 'oat milk'",
    "item_key = 'oat milk'",
    'quantity = 2',
    "unit = 'cup'",
    "place = 'freezer'",
    "added_on = '2027-01-01'",
    "expires_on = '2027-01-09'",
    'gone_at = $at',
    "gone_reason = 'used'",
    "added_by = 'me'",
    'deleted_at = $at',
  ].indexed) {
    await sql("UPDATE pantry_items SET $change WHERE id = 'ours'");
    expect(await outbox(db), {'pantry_items:ours': 3 + i}, reason: change);
  }

  // My food brought into the shared pantry goes up.
  await sql('DELETE FROM sync_outbox');
  await sql(
    "UPDATE pantry_items SET shared_pantry_id = 'flat' WHERE id = 'mine'",
  );
  expect(await outbox(db), {'pantry_items:mine': 1});

  // While sync applies server rows, nothing is queued.
  await sql('DELETE FROM sync_outbox');
  await sql('INSERT INTO sync_applying (id) VALUES (1)');
  await add('fromServer', pantry: 'flat');
  await sql("UPDATE pantry_items SET share_left = 0.1 WHERE id = 'mine'");
  expect(await outbox(db), isEmpty, reason: 'applying server rows');
  await sql('DELETE FROM sync_applying');
}

/// The v21 columns' values on an existing dish.
Future<List<Object?>> sharedColumnsOf(AppDatabase db, String mealId) async {
  final r = await db
      .customSelect(
        'SELECT shared_plan_id, claimed_by, guests, extra_servings '
        'FROM planned_meals WHERE id = ?',
        variables: [Variable(mealId)],
      )
      .getSingle();
  return [
    r.readNullable<String>('shared_plan_id'),
    r.readNullable<String>('claimed_by'),
    r.read<int>('guests'),
    r.read<int>('extra_servings'),
  ];
}
