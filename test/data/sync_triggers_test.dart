import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';

import 'sync_trigger_checks.dart';

/// The outbox triggers on a new database (`sync.drift`, made by
/// `createAll`). `migration_test.dart` runs the same checks after the
/// v20 → v21, v21 → v22 and v23 → v24 upgrades.
void main() {
  test('the outbox queues shared rows only, once per change, never while '
      'applying server rows (D-271)', () async {
    final db = AppDatabase(NativeDatabase.memory());
    // The seeded me profile, with an id the checks know.
    await db.customStatement("UPDATE profiles SET id = 'me' WHERE is_me = 1");
    const at = "'2027-01-02T12:00:00.000'";
    await db.customStatement(
      'INSERT INTO recipes (id, created_at, updated_at, owner_id, title) '
      "VALUES ('r1', $at, $at, 'me', 'Tacos')",
    );
    await checkSyncTriggers(db);
    await checkPantryTriggers(db);
    await checkRecipeTriggers(db);
    await db.close();
  });
}
