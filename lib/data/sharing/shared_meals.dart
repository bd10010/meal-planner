import 'package:drift/drift.dart';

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
