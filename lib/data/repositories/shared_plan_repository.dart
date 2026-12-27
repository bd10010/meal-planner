import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/planner/aim.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import '../sync/sync_backend.dart';
import '../sync/sync_service.dart';

/// Why a shared-plan action didn't work, in words for the person.
class SharedPlanException implements Exception {
  const SharedPlanException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The id of [profileId]'s who's-eating row for the dish [mealId]: the
/// same on every phone (a UUIDv5), so two phones tapping the same person
/// write one row.
String eaterId(String mealId, String profileId) =>
    const Uuid().v5(_eaterNamespace, '$mealId/$profileId');

const _eaterNamespace = '6f1d3c5e-9a7b-4c2d-8e1f-5a6b7c8d9e0f';

/// Shared plans (5c-1, D-278 to D-281): making, joining, leaving and
/// owning them. Plans and members change only on the server (its RPCs);
/// the result comes back through the sync service. Dishes on them are
/// written here and in `PlanRepository`, and the outbox takes them up.
class SharedPlanRepository {
  SharedPlanRepository(this._db, this._backend, this._sync);

  final AppDatabase _db;
  final SyncBackend _backend;
  final SyncService _sync;

  /// Makes a shared plan for [start] to [end] (its name, or the dates
  /// when blank). With [bringMyMeals], your own dishes on those days move
  /// onto it, unclaimed (D-280). Returns its id. Needs the server, which
  /// makes the invite code.
  Future<String> create({
    required String name,
    required Day start,
    required Day end,
    bool bringMyMeals = false,
  }) async {
    final id = newId();
    final row = await _call('create_shared_plan', {
      'p_id': id,
      'p_name': name.trim().isEmpty ? _datesName(start, end) : name.trim(),
      'p_start_day': start.iso,
      'p_end_day': end.iso,
    });
    await _sync.applyServerPlan(_row(row));
    if (bringMyMeals) await _bring(id, start, end);
    return id;
  }

  /// Joins the plan with invite [code] (any case, dashes and spaces
  /// ignored). Returns its id.
  Future<String> join(String code) async {
    final row = _row(await _call('join_shared_plan', {'p_code': code}));
    await _sync.applyServerPlan(row);
    return row['id']! as String;
  }

  /// Leaves [planId]: the dishes you were eating stay on your own plan as
  /// copies (D-273, D-280); the plan and the rest go from this phone.
  Future<void> leave(String planId) async {
    await _call('leave_shared_plan', {'p_plan': planId});
    await _db.transaction(() async {
      await _copyMine(planId);
      await _sync.forgetPlan(planId);
    });
  }

  /// Deletes [planId] for everyone (the owner only): its dishes go from
  /// every plan (D-280). [restore] undoes it.
  Future<void> delete(String planId) async {
    await _call('delete_shared_plan', {'p_plan': planId});
    await _sync.syncNow();
  }

  Future<void> restore(String planId) async {
    await _call('restore_shared_plan', {'p_plan': planId});
    await _sync.syncNow();
  }

  /// Hands [planId] to [profileId] (the owner only).
  Future<void> makeOwner(String planId, String profileId) async {
    await _call('make_plan_owner', {'p_plan': planId, 'p_profile': profileId});
    await _sync.syncNow();
  }

  /// A new name and dates (the owner only).
  Future<void> update(
    String planId, {
    required String name,
    required Day start,
    required Day end,
  }) async {
    await _call('update_shared_plan', {
      'p_plan': planId,
      'p_name': name.trim().isEmpty ? _datesName(start, end) : name.trim(),
      'p_start_day': start.iso,
      'p_end_day': end.iso,
    });
    await _sync.syncNow();
  }

  /// Your own live dishes from [start] to [end] go onto [planId],
  /// unclaimed. The triggers queue them and their recipes.
  Future<void> _bring(String planId, Day start, Day end) async {
    await _db.transaction(() async {
      await (_db.update(_db.plannedMeals)..where(
            (m) =>
                m.sharedPlanId.isNull() &
                m.deletedAt.isNull() &
                m.day.isBiggerOrEqualValue(start.iso) &
                m.day.isSmallerOrEqualValue(end.iso),
          ))
          .write(
            PlannedMealsCompanion(
              sharedPlanId: Value(planId),
              claimedBy: const Value(null),
              planId: const Value(null),
              locked: const Value(false),
              updatedAt: Value(DateTime.now()),
            ),
          );
      await refreshSharedServings(_db, [planId]);
    });
  }

  /// Copies the dishes of [planId] you're eating into your own plan: new
  /// ids, for you alone, your portion kept; leftovers keep pointing at
  /// their dish when it's copied too.
  Future<void> _copyMine(String planId) async {
    final me = (await (_db.select(
      _db.profiles,
    )..where((p) => p.isMe.equals(true))).getSingle()).id;
    final meals =
        await (_db.select(_db.plannedMeals)..where(
              (m) => m.sharedPlanId.equals(planId) & m.deletedAt.isNull(),
            ))
            .get();
    final off = {
      for (final e
          in await (_db.select(_db.mealEaters)..where(
                (e) =>
                    e.profileId.equals(me) &
                    e.eating.equals(false) &
                    e.deletedAt.isNull(),
              ))
              .get())
        e.mealId,
    };
    final mine = [
      for (final m in meals)
        if (!off.contains(m.id)) m,
    ];
    final copyOf = {for (final m in mine) m.id: newId()};
    int servingsOf(PlannedMeal m) => wholeServings(eaters(1, m.portion));
    final now = DateTime.now();
    for (final m in mine) {
      final leftovers = m.mode == MealMode.cook
          ? [
              for (final l in mine)
                if (l.leftoverOfId == m.id) servingsOf(l),
            ].fold(0, (a, b) => a + b)
          : 0;
      await _db
          .into(_db.plannedMeals)
          .insert(
            PlannedMealsCompanion.insert(
              id: Value(copyOf[m.id]!),
              day: m.day,
              slot: m.slot,
              position: Value(m.position),
              mode: m.mode,
              recipeId: Value(m.recipeId),
              variantId: Value(m.variantId),
              title: Value(m.title),
              servings: servingsOf(m) + leftovers,
              portion: Value(m.portion),
              people: 1,
              status: Value(m.status),
              leftoverOfId: Value(copyOf[m.leftoverOfId]),
              note: Value(m.note),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    }
  }

  /// The server's answer, or the reason it said no in plain words.
  Future<Object?> _call(String rpc, Map<String, Object?> params) async {
    try {
      return await _backend.rpc(rpc, params);
    } on SyncOffline {
      throw const SharedPlanException(
        "You're offline. Check the internet connection and try again.",
      );
    } on SyncRejected catch (e) {
      throw SharedPlanException(switch (e.key) {
        'no_plan' => 'No plan has that code.',
        'not_owner' => 'Only the plan\'s owner can do that.',
        'not_member' => "You're not in that plan any more.",
        'owner_cannot_leave' =>
          'Make someone else the owner first, or delete the plan.',
        'no_profile' => 'Sign in again, then try once more.',
        _ => "The server couldn't do that (${e.detail ?? e.key}).",
      });
    }
  }

  static ServerRow _row(Object? v) => switch (v) {
    final Map<String, Object?> m => m,
    final Map m => m.cast<String, Object?>(),
    final List l when l.isNotEmpty && l.first is Map =>
      (l.first as Map).cast<String, Object?>(),
    _ => throw const SharedPlanException("The server's answer was empty."),
  };

  /// "Sat 9 Jan" or "Sat 9 – Sun 10 Jan": the name when none is given.
  static String _datesName(Day start, Day end) {
    String day(Day d) => '${_weekdays[d.weekday - 1]} ${d.day}';
    final month = _months[end.month - 1];
    if (start == end) return '${day(start)} $month';
    return start.month == end.month
        ? '${day(start)} – ${day(end)} $month'
        : '${day(start)} ${_months[start.month - 1]} – ${day(end)} $month';
  }

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}
