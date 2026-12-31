import 'dart:math';

import 'package:drift/drift.dart';

import '../../domain/planner/aim.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/sharing/social.dart' show PlanInvite;
import '../db/database.dart';
import '../sharing/shared_meals.dart';

export '../sharing/shared_meals.dart' show eaterId;
import '../sync/sync_backend.dart';
import '../sync/sync_service.dart';

const offlineMessage =
    "You're offline. Check the internet connection and try again.";

/// The server's refusals that plans and pantries share, in words.
String sharingMessage(SyncRejected e) => switch (e.key) {
  'no_profile' => 'Sign in again, then try once more.',
  _ => "The server couldn't do that (${e.detail ?? e.key}).",
};

/// The row an RPC returned.
ServerRow rpcRow(Object? v) => switch (v) {
  final Map<String, Object?> m => m,
  final Map m => m.cast<String, Object?>(),
  final List l when l.isNotEmpty && l.first is Map =>
    (l.first as Map).cast<String, Object?>(),
  _ => throw const SharedPlanException("The server's answer was empty."),
};

/// Members' profiles as people: you first, then by name.
List<PlanPerson> peopleOf(List<(String, Profile?)> members) =>
    [
      for (final (id, profile) in members)
        PlanPerson(
          profileId: id,
          name: profile?.displayName ?? '',
          isMe: profile?.isMe ?? false,
        ),
    ]..sort(
      (a, b) => a.isMe != b.isMe
          ? (a.isMe ? -1 : 1)
          : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );

/// Why a shared plan's or pantry's action didn't work, in words for the
/// person.
class SharedPlanException implements Exception {
  const SharedPlanException(this.message);
  final String message;

  @override
  String toString() => message;
}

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
      'p_name': name.trim().isEmpty ? datesName(start, end) : name.trim(),
      'p_start_day': start.iso,
      'p_end_day': end.iso,
    });
    await _sync.applyServerPlan(rpcRow(row));
    if (bringMyMeals) await _bring(id, start, end);
    return id;
  }

  /// Joins the plan with invite [code] (any case, dashes and spaces
  /// ignored). Returns its id.
  Future<String> join(String code) async {
    final row = rpcRow(await _call('join_shared_plan', {'p_code': code}));
    await _sync.applyServerPlan(row);
    return row['id']! as String;
  }

  // -------------------------------------------------------------------
  // Inviting friends without a code (5h, D-345).

  /// The invites waiting for your answer, newest first.
  Future<List<PlanInvite>> invites() async => [
    if (await _call('my_plan_invites', const {}) case final List list)
      for (final i in list)
        if (i is Map) PlanInvite.fromJson(Map<String, Object?>.from(i)),
  ];

  /// Who has been asked onto [planId] and hasn't answered: profile ids.
  Future<Set<String>> invited(String planId) async => {
    if (await _call('plan_invited', {'p_plan': planId}) case final List list)
      for (final id in list)
        if (id is String) id,
  };

  /// Asks a friend onto [planId]; they see it under Plan → Shared.
  Future<void> invite(String planId, String profileId) =>
      _call('invite_to_plan', {'p_plan': planId, 'p_profile': profileId});

  Future<void> uninvite(String planId, String profileId) =>
      _call('uninvite_from_plan', {'p_plan': planId, 'p_profile': profileId});

  /// Yes to an invite: you're on the plan. Returns its id.
  Future<String> acceptInvite(String inviteId) async {
    final row = rpcRow(
      await _call('answer_plan_invite', {'p_invite': inviteId, 'p_yes': true}),
    );
    await _sync.applyServerPlan(row);
    return row['id']! as String;
  }

  /// No to an invite. Nobody is told.
  Future<void> declineInvite(String inviteId) =>
      _call('answer_plan_invite', {'p_invite': inviteId, 'p_yes': false});

  /// Leaves [planId]: the dishes you were eating stay on your own plan as
  /// copies (D-273, D-280); the plan and the rest go from this phone. The
  /// owner says who owns it from now on ([newOwner], D-435).
  Future<void> leave(String planId, {String? newOwner}) async {
    if (newOwner != null) await _handOver(planId, newOwner);
    try {
      await _call('leave_shared_plan', {'p_plan': planId});
    } on SharedPlanException {
      // Handed over but still in it: this phone should know whose it is.
      if (newOwner != null) await _sync.syncNow();
      rethrow;
    }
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
    await _call('make_plan_owner', {
      'p_plan': planId,
      'p_profile': profileId,
    }, say: _theyLeft);
    await _sync.syncNow();
  }

  /// [makeOwner] on the way out. Not the owner any more is fine: an
  /// earlier try got this far and then lost the connection.
  Future<void> _handOver(String planId, String profileId) async {
    try {
      await _backend.rpc('make_plan_owner', {
        'p_plan': planId,
        'p_profile': profileId,
      });
    } on SyncOffline {
      throw const SharedPlanException(offlineMessage);
    } on SyncRejected catch (e) {
      if (e.key != 'not_owner') throw _saidNo(e, _theyLeft);
    }
  }

  /// Handing the plan over, "not a member" is about the other person.
  static const _theyLeft = {'not_member': "They aren't on that plan any more."};

  /// A new name and dates (the owner only).
  Future<void> update(
    String planId, {
    required String name,
    required Day start,
    required Day end,
  }) async {
    await _call('update_shared_plan', {
      'p_plan': planId,
      'p_name': name.trim().isEmpty ? datesName(start, end) : name.trim(),
      'p_start_day': start.iso,
      'p_end_day': end.iso,
    });
    await _sync.syncNow();
  }

  // -------------------------------------------------------------------
  // What the Shared tab shows.

  /// The live shared plans you're in, by first day.
  Stream<List<SharedPlanRow>> watchPlans() =>
      (_db.select(_db.sharedPlans)
            ..where(
              (p) => p.id.isInQuery(myPlansQuery(_db)) & p.deletedAt.isNull(),
            )
            ..orderBy([
              (p) => OrderingTerm.asc(p.startDay),
              (p) => OrderingTerm.asc(p.name),
            ]))
          .watch();

  /// The plan [planId], or null when it's gone or you're not in it.
  Future<SharedPlanRow?> plan(String planId) =>
      (_db.select(_db.sharedPlans)..where(
            (p) =>
                p.id.equals(planId) &
                p.id.isInQuery(myPlansQuery(_db)) &
                p.deletedAt.isNull(),
          ))
          .getSingleOrNull();

  /// [planId]'s people, you first, then by name.
  Stream<List<PlanPerson>> watchPeople(String planId) =>
      _peopleQuery(planId).watch().map(_peopleIn);

  Future<List<PlanPerson>> people(String planId) async =>
      _peopleIn(await _peopleQuery(planId).get());

  JoinedSelectStatement<HasResultSet, dynamic> _peopleQuery(String planId) {
    final m = _db.planMembers, p = _db.profiles;
    return _db.select(m).join([leftOuterJoin(p, p.id.equalsExp(m.profileId))])
      ..where(m.planId.equals(planId) & m.deletedAt.isNull());
  }

  List<PlanPerson> _peopleIn(List<TypedResult> rows) => peopleOf([
    for (final row in rows)
      (
        row.readTable(_db.planMembers).profileId,
        row.readTableOrNull(_db.profiles),
      ),
  ]);

  /// Who's tapped off each dish of [planId]: dish id → profile ids.
  Stream<Map<String, Set<String>>> watchOff(String planId) {
    final e = _db.mealEaters, m = _db.plannedMeals;
    final q = _db.select(e).join([innerJoin(m, m.id.equalsExp(e.mealId))])
      ..where(
        m.sharedPlanId.equals(planId) &
            e.eating.equals(false) &
            e.deletedAt.isNull(),
      );
    return q.watch().map((rows) {
      final off = <String, Set<String>>{};
      for (final row in rows) {
        final r = row.readTable(e);
        off.putIfAbsent(r.mealId, () => {}).add(r.profileId);
      }
      return off;
    });
  }

  // -------------------------------------------------------------------
  // Dishes on a shared plan.

  /// Adds a dish to [planId] by hand, unclaimed, after the slot's other
  /// dishes. Returns its id.
  Future<String> addDish({
    required String planId,
    required Day day,
    required MealSlot slot,
    MealMode mode = MealMode.cook,
    String? recipeId,
    String? variantId,
    String? title,
  }) => _db.transaction(() async {
    final now = DateTime.now();
    final last =
        await (_db.selectOnly(_db.plannedMeals)
              ..addColumns([_db.plannedMeals.position.max()])
              ..where(
                _db.plannedMeals.day.equalsValue(day) &
                    _db.plannedMeals.slot.equalsValue(slot) &
                    _db.plannedMeals.deletedAt.isNull(),
              ))
            .map((r) => r.read(_db.plannedMeals.position.max()))
            .getSingle();
    final id = newId();
    await _db
        .into(_db.plannedMeals)
        .insert(
          PlannedMealsCompanion.insert(
            id: Value(id),
            day: day,
            slot: slot,
            position: Value(last == null ? 0 : last + 1),
            mode: mode,
            recipeId: Value(recipeId),
            variantId: Value(variantId),
            title: Value(title),
            servings: 1,
            people: 1,
            sharedPlanId: Value(planId),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    await refreshSharedServings(_db, [planId]);
    return id;
  });

  /// Whether [profileId] eats the dish [mealId] (D-278).
  Future<void> setEating(String mealId, String profileId, bool eating) =>
      setEatingOf(_db, mealId, profileId, eating);

  /// People eating [mealId] who aren't in the app.
  Future<void> setGuests(String mealId, int guests) => _writeShared(
    mealId,
    PlannedMealsCompanion(guests: Value(max(0, guests))),
  );

  /// Servings the cook adds on top of the worked-out ones (D-281). The
  /// total never goes below 1.
  Future<void> setExtraServings(String mealId, int extra) => _writeShared(
    mealId,
    PlannedMealsCompanion(extraServings: Value(extra.clamp(-99, 99))),
  );

  /// "I'll make it" on each of [mealIds]: their food goes on your list
  /// (D-279).
  Future<void> claim(Iterable<String> mealIds) async {
    final me = await _meId();
    await _db.transaction(() async {
      for (final id in mealIds) {
        await _writeShared(id, PlannedMealsCompanion(claimedBy: Value(me)));
      }
    });
  }

  /// "Not me": the dish is nobody's again (only if it was yours).
  Future<void> unclaim(String mealId) async {
    final me = await _meId();
    final meal = await _meal(mealId);
    if (meal?.claimedBy != me) return;
    await _writeShared(
      mealId,
      const PlannedMealsCompanion(claimedBy: Value(null)),
    );
  }

  /// "Just me": the dish leaves the shared plan (for everyone) and stays
  /// on your own plan as a copy. Returns the copy's id, for [undoJustMe].
  Future<String> justMe(String mealId) => _db.transaction(() async {
    final meal = (await _meal(mealId))!;
    final copy = await _ownCopy(meal);
    await _softDelete([mealId]);
    await refreshSharedServings(_db, [meal.sharedPlanId!]);
    return copy;
  });

  Future<void> undoJustMe(String mealId, String copyId) =>
      _db.transaction(() async {
        await _restore([mealId]);
        await (_db.update(_db.plannedMeals)..where((m) => m.id.equals(copyId)))
            .write(PlannedMealsCompanion(deletedAt: Value(DateTime.now())));
        final plan = (await _meal(mealId))?.sharedPlanId;
        if (plan != null) await refreshSharedServings(_db, [plan]);
      });

  /// "Put on Game night": your own dish [mealId] moves onto [planId],
  /// unclaimed (as a new row; your own goes). Returns the new id, for
  /// [undoPutOn].
  Future<String> putOn(String mealId, String planId) =>
      _db.transaction(() async {
        final meal = (await _meal(mealId))!;
        final now = DateTime.now();
        final id = newId();
        await _db
            .into(_db.plannedMeals)
            .insert(
              PlannedMealsCompanion.insert(
                id: Value(id),
                day: meal.day,
                slot: meal.slot,
                position: Value(meal.position),
                mode: meal.mode,
                recipeId: Value(meal.recipeId),
                variantId: Value(meal.variantId),
                title: Value(meal.title),
                servings: 1,
                people: 1,
                portion: Value(meal.portion),
                status: Value(meal.status),
                note: Value(meal.note),
                sharedPlanId: Value(planId),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
        await (_db.update(_db.plannedMeals)..where((m) => m.id.equals(mealId)))
            .write(PlannedMealsCompanion(deletedAt: Value(now)));
        await refreshSharedServings(_db, [planId]);
        return id;
      });

  Future<void> undoPutOn(String ownId, String sharedId) =>
      _db.transaction(() async {
        await _softDelete([sharedId]);
        await (_db.update(_db.plannedMeals)..where((m) => m.id.equals(ownId)))
            .write(const PlannedMealsCompanion(deletedAt: Value(null)));
        final plan = (await _meal(sharedId))?.sharedPlanId;
        if (plan != null) await refreshSharedServings(_db, [plan]);
      });

  /// "Delete for everyone": the dishes [ids] and their leftovers go from
  /// the shared plan. Returns every id deleted, for [restoreDishes].
  Future<List<String>> deleteDishes(Iterable<String> ids) =>
      _db.transaction(() async {
        final leftovers =
            await (_db.select(_db.plannedMeals)..where(
                  (m) =>
                      m.leftoverOfId.isIn(ids) &
                      m.sharedPlanId.isNotNull() &
                      m.deletedAt.isNull(),
                ))
                .get();
        final all = {...ids, for (final m in leftovers) m.id}.toList();
        await _softDelete(all);
        await _refreshPlansOf(all);
        return all;
      });

  Future<void> restoreDishes(List<String> ids) => _db.transaction(() async {
    await _restore(ids);
    await _refreshPlansOf(ids);
  });

  Future<void> _writeShared(String mealId, PlannedMealsCompanion c) =>
      _db.transaction(() async {
        await (_db.update(_db.plannedMeals)
              ..where((m) => m.id.equals(mealId) & m.sharedPlanId.isNotNull()))
            .write(c.copyWith(updatedAt: Value(DateTime.now())));
        await _refreshPlansOf([mealId]);
      });

  Future<void> _refreshPlansOf(List<String> mealIds) async {
    final plans = {
      for (final m in await (_db.select(
        _db.plannedMeals,
      )..where((m) => m.id.isIn(mealIds))).get())
        ?m.sharedPlanId,
    };
    await refreshSharedServings(_db, plans);
  }

  Future<void> _softDelete(List<String> ids) async {
    final now = DateTime.now();
    await (_db.update(_db.plannedMeals)..where((m) => m.id.isIn(ids))).write(
      PlannedMealsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> _restore(List<String> ids) =>
      (_db.update(_db.plannedMeals)..where((m) => m.id.isIn(ids))).write(
        PlannedMealsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// A copy of the shared dish [m] as your own: for you alone, your
  /// portion kept.
  Future<String> _ownCopy(PlannedMeal m, {String? leftoverOfId}) async {
    final id = newId();
    final now = DateTime.now();
    await _db
        .into(_db.plannedMeals)
        .insert(
          PlannedMealsCompanion.insert(
            id: Value(id),
            day: m.day,
            slot: m.slot,
            position: Value(m.position),
            mode: m.mode,
            recipeId: Value(m.recipeId),
            variantId: Value(m.variantId),
            title: Value(m.title),
            servings: wholeServings(eaters(1, m.portion)),
            portion: Value(m.portion),
            people: 1,
            status: Value(m.status),
            leftoverOfId: Value(leftoverOfId),
            note: Value(m.note),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    return id;
  }

  Future<PlannedMeal?> _meal(String id) => (_db.select(
    _db.plannedMeals,
  )..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<String> _meId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).id;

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
  /// [say] has the words for this call's own reasons.
  Future<Object?> _call(
    String rpc,
    Map<String, Object?> params, {
    Map<String, String> say = const {},
  }) async {
    try {
      return await _backend.rpc(rpc, params);
    } on SyncOffline {
      throw const SharedPlanException(offlineMessage);
    } on SyncRejected catch (e) {
      throw _saidNo(e, say);
    }
  }

  static SharedPlanException _saidNo(SyncRejected e, Map<String, String> say) =>
      SharedPlanException(
        say[e.key] ??
            switch (e.key) {
              'no_plan' => 'No plan has that code.',
              'no_invite' => "This invite doesn't count any more.",
              'not_friends' =>
                "You aren't friends any more. Send a code instead.",
              'plan_deleted' => 'This plan was deleted.',
              'not_owner' => 'Only the plan\'s owner can do that.',
              'not_member' => "You're not in that plan any more.",
              'owner_cannot_leave' =>
                'Make someone else the owner first, or delete the plan.',
              _ => sharingMessage(e),
            },
      );

  /// "Sat 9 Jan" or "Sat 9 – Sun 10 Jan": the name when none is given.
  static String datesName(Day start, Day end) {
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

/// Someone on a shared plan, for the people strip and sheet.
class PlanPerson {
  const PlanPerson({
    required this.profileId,
    required this.name,
    required this.isMe,
  });

  final String profileId;

  /// Empty while the server hasn't shown their profile yet.
  final String name;
  final bool isMe;
}
