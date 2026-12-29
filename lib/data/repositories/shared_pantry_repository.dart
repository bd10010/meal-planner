import 'package:drift/drift.dart';

import '../../domain/pantry/pantry_choice.dart';
import '../db/database.dart';
import '../sync/sync_backend.dart';
import '../sync/sync_service.dart';
import 'pantry_repository.dart';
import 'shared_plan_repository.dart';

/// Shared pantries (5c-3, D-278, D-290, D-291): making, joining, renaming
/// and leaving them. These change only on the server (its RPCs), so they
/// need to be online; the food in them is `PantryRepository`'s, and works
/// offline.
///
/// A pantry has no owner. Whoever leaves, the food stays for the others.
class SharedPantryRepository {
  SharedPantryRepository(this._db, this._backend, this._sync, this._pantry);

  final AppDatabase _db;
  final SyncBackend _backend;
  final SyncService _sync;
  final PantryRepository _pantry;

  /// Makes a shared pantry called [name]. [bringMine]: the food in My
  /// pantry goes into it. [useForMyMeals]: your own meals use it from now
  /// on. Returns its id.
  Future<String> create({
    required String name,
    bool bringMine = false,
    bool useForMyMeals = false,
  }) async {
    final id = newId();
    final row = await _call('create_shared_pantry', {
      'p_id': id,
      'p_name': name.trim(),
    });
    await _sync.applyServerPantry(rpcRow(row));
    await _settleIn(id, bringMine: bringMine, useForMyMeals: useForMyMeals);
    return id;
  }

  /// Joins the pantry with invite [code] (any case, dashes and spaces
  /// ignored), with the same choices as [create]. Returns its id.
  Future<String> join(
    String code, {
    bool bringMine = false,
    bool useForMyMeals = false,
  }) async {
    final row = rpcRow(await _call('join_shared_pantry', {'p_code': code}));
    await _sync.applyServerPantry(row);
    final id = row['id']! as String;
    await _settleIn(id, bringMine: bringMine, useForMyMeals: useForMyMeals);
    return id;
  }

  Future<void> _settleIn(
    String id, {
    required bool bringMine,
    required bool useForMyMeals,
  }) => _db.transaction(() async {
    if (bringMine) await _pantry.bringMine(id);
    if (useForMyMeals) await _pantry.pick(null, PantryChoice.shared(id));
  });

  Future<void> rename(String pantryId, String name) async {
    await _call('rename_shared_pantry', {
      'p_pantry': pantryId,
      'p_name': name.trim(),
    });
    await _sync.syncNow();
  }

  /// Leaves [pantryId]: the food stays for the others (D-290) and goes
  /// from this phone. Changes still waiting go up first. Joining again
  /// with its code undoes it.
  Future<void> leave(String pantryId) async {
    await _sync.syncNow();
    await _call('leave_shared_pantry', {'p_pantry': pantryId});
    await _sync.forgetPantry(pantryId);
  }

  /// Stops sharing [pantryId], for the last person in it: the food moves
  /// to My pantry. Returns the moved items, for [undoStopSharing].
  Future<PantryMove> stopSharing(String pantryId) async {
    await _sync.syncNow();
    // Read before the server hears: once it does, a sync may drop the
    // pantry's food from this phone at any moment.
    final food =
        await (_db.select(_db.pantryItems)..where(
              (i) =>
                  i.sharedPantryId.equals(pantryId) &
                  i.deletedAt.isNull() &
                  i.goneAt.isNull(),
            ))
            .get();
    await _call('delete_shared_pantry', {'p_pantry': pantryId});
    return _db.transaction(() async {
      final moved = await _pantry.copyInto(food, null);
      await _sync.forgetPantry(pantryId);
      return moved;
    });
  }

  Future<void> undoStopSharing(String pantryId, PantryMove moved) async {
    final row = await _call('restore_shared_pantry', {'p_pantry': pantryId});
    await _sync.applyServerPantry(rpcRow(row));
    await _pantry.undoMove(moved);
  }

  /// The pantry [pantryId], or null when it's gone from this phone.
  Future<SharedPantryRow?> pantry(String pantryId) =>
      (_db.select(_db.sharedPantries)
            ..where((p) => p.id.equals(pantryId) & p.deletedAt.isNull()))
          .getSingleOrNull();

  /// The pantry [pantryId]'s people, you first, then by name.
  Stream<List<PlanPerson>> watchPeople(String pantryId) {
    final m = _db.pantryMembers, p = _db.profiles;
    final q = _db.select(m).join([
      leftOuterJoin(p, p.id.equalsExp(m.profileId)),
    ])..where(m.pantryId.equals(pantryId) & m.deletedAt.isNull());
    return q.watch().map(
      (rows) => peopleOf([
        for (final row in rows)
          (row.readTable(m).profileId, row.readTableOrNull(p)),
      ]),
    );
  }

  Future<Object?> _call(String rpc, Map<String, Object?> params) async {
    try {
      return await _backend.rpc(rpc, params);
    } on SyncOffline {
      throw const SharedPlanException(offlineMessage);
    } on SyncRejected catch (e) {
      throw SharedPlanException(switch (e.key) {
        'no_pantry' => 'No pantry has that code.',
        'not_member' => "You're not in that pantry any more.",
        'last_member' =>
          "Nobody else is in it now. Stop sharing it instead: you'll keep "
              'the food.',
        'not_alone' => 'Someone else is in it now. You can leave it instead.',
        _ => sharingMessage(e),
      });
    }
  }
}
