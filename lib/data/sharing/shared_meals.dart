import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/planner/plan_enums.dart';
import '../../domain/sharing/shared_servings.dart';
import '../db/database.dart';

/// Works out `people` and `servings` again for every live dish on the
/// shared plans [planIds] (5c-1, D-281): members not tapped off, guests,
/// the people eating its leftovers, and the cook's extra. Those two
/// columns are each phone's own, so this queues nothing.
Future<void> refreshSharedServings(
  AppDatabase db,
  Iterable<String> planIds,
) async {
  for (final planId in {...planIds}) {
    final members = {
      for (final m in await (db.select(
        db.planMembers,
      )..where((m) => m.planId.equals(planId) & m.deletedAt.isNull())).get())
        m.profileId,
    };
    final meals =
        await (db.select(db.plannedMeals)..where(
              (m) => m.sharedPlanId.equals(planId) & m.deletedAt.isNull(),
            ))
            .get();
    if (meals.isEmpty) continue;
    final off = {
      for (final e
          in await (db.select(db.mealEaters)..where(
                (e) =>
                    e.mealId.isIn([for (final m in meals) m.id]) &
                    e.deletedAt.isNull() &
                    e.eating.equals(false),
              ))
              .get())
        (e.mealId, e.profileId),
    };
    int eating(PlannedMeal m) =>
        members.where((p) => !off.contains((m.id, p))).length;
    final peopleOf = {
      for (final m in meals)
        m.id: sharedServings(membersEating: eating(m), guests: m.guests).people,
    };
    for (final m in meals) {
      final leftovers = m.mode == MealMode.cook
          ? [
              for (final l in meals)
                if (l.leftoverOfId == m.id) peopleOf[l.id]!,
            ].fold(0, (a, b) => a + b)
          : 0;
      final s = sharedServings(
        membersEating: eating(m),
        guests: m.guests,
        leftoverPeople: leftovers,
        extra: m.extraServings,
      );
      if (s.people == m.people && s.servings == m.servings) continue;
      await (db.update(db.plannedMeals)..where((r) => r.id.equals(m.id))).write(
        PlannedMealsCompanion(
          people: Value(s.people),
          servings: Value(s.servings),
        ),
      );
    }
  }
}

/// The phone's own profile id, as a subquery.
JoinedSelectStatement<HasResultSet, dynamic> meQuery(AppDatabase db) =>
    db.selectOnly(db.profiles)
      ..addColumns([db.profiles.id])
      ..where(db.profiles.isMe.equals(true));

/// The same, for SQL written by hand: a recipe's `owner_id` is yours.
const ownedByMeSql = 'owner_id IN (SELECT id FROM profiles WHERE is_me = 1)';

/// The live shared plans you're in, as a subquery of their ids.
JoinedSelectStatement<HasResultSet, dynamic> myPlansQuery(AppDatabase db) =>
    db.selectOnly(db.planMembers)
      ..addColumns([db.planMembers.planId])
      ..where(
        db.planMembers.profileId.isInQuery(meQuery(db)) &
            db.planMembers.deletedAt.isNull() &
            db.planMembers.planId.isInQuery(
              db.selectOnly(db.sharedPlans)
                ..addColumns([db.sharedPlans.id])
                ..where(db.sharedPlans.deletedAt.isNull()),
            ),
      );

/// The live shared pantries you're in (5c-3), as a subquery of their ids.
JoinedSelectStatement<HasResultSet, dynamic> myPantriesQuery(AppDatabase db) =>
    db.selectOnly(db.pantryMembers)
      ..addColumns([db.pantryMembers.pantryId])
      ..where(
        db.pantryMembers.profileId.isInQuery(meQuery(db)) &
            db.pantryMembers.deletedAt.isNull() &
            db.pantryMembers.pantryId.isInQuery(
              db.selectOnly(db.sharedPantries)
                ..addColumns([db.sharedPantries.id])
                ..where(db.sharedPantries.deletedAt.isNull()),
            ),
      );

/// A dish that's part of your own week (D-279, D-280): one of your own,
/// or a shared one on a plan you're in that you haven't tapped yourself
/// off. Mine, the day totals, the food log, reminders and the planner
/// read these.
Expression<bool> eatenByMe(AppDatabase db) {
  final m = db.plannedMeals;
  final off = db.selectOnly(db.mealEaters)
    ..addColumns([db.mealEaters.mealId])
    ..where(
      db.mealEaters.profileId.isInQuery(meQuery(db)) &
          db.mealEaters.eating.equals(false) &
          db.mealEaters.deletedAt.isNull(),
    );
  return m.sharedPlanId.isNull() |
      (m.sharedPlanId.isInQuery(myPlansQuery(db)) & m.id.isNotInQuery(off));
}

/// A dish whose food goes on your shopping list: one of your own, or a
/// shared one you said you'd make (D-279, D-280).
Expression<bool> onMyList(AppDatabase db) {
  final m = db.plannedMeals;
  return m.sharedPlanId.isNull() |
      (m.sharedPlanId.isInQuery(myPlansQuery(db)) &
          m.claimedBy.isInQuery(meQuery(db)));
}

/// The id of [profileId]'s who's-eating row for the dish [mealId]: the
/// same on every phone (a UUIDv5), so two phones tapping the same person
/// write one row.
String eaterId(String mealId, String profileId) =>
    const Uuid().v5(_eaterNamespace, '$mealId/$profileId');

const _eaterNamespace = '6f1d3c5e-9a7b-4c2d-8e1f-5a6b7c8d9e0f';

/// Says whether [profileId] eats the shared dish [mealId] (no row means
/// yes), then works its servings out again. The trigger queues the row.
Future<void> setEatingOf(
  AppDatabase db,
  String mealId,
  String profileId,
  bool eating,
) => db.transaction(() async {
  final id = eaterId(mealId, profileId);
  final now = DateTime.now();
  await db
      .into(db.mealEaters)
      .insert(
        MealEatersCompanion.insert(
          id: Value(id),
          mealId: mealId,
          profileId: profileId,
          eating: Value(eating),
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
        onConflict: DoUpdate(
          (_) => MealEatersCompanion(
            eating: Value(eating),
            deletedAt: const Value(null),
            updatedAt: Value(now),
          ),
          target: [db.mealEaters.mealId, db.mealEaters.profileId],
        ),
      );
  final plan = (await (db.select(
    db.plannedMeals,
  )..where((m) => m.id.equals(mealId))).getSingleOrNull())?.sharedPlanId;
  if (plan != null) await refreshSharedServings(db, [plan]);
});
