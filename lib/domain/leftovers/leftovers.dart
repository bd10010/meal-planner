/// Cooked dishes that are left over (3a, D-350): how much a meal leaves,
/// how long it keeps, what's eaten next. Pure Dart; the screens word it.
library;

import 'dart:math';

import '../pantry/pantry.dart';
import '../planner/day.dart';
import '../planner/plan_enums.dart';

/// Why a dish left the list. Stored by name (D-020): never rename one.
enum LeftoverGone { eaten, thrownOut }

/// Less than this many servings left counts as eaten up.
const finishedBelow = 0.2;

/// The servings a made meal leaves. Less than a whole one is the bit extra
/// that rounding up cooks (D-140), not leftovers.
double servingsLeftOver({required int cooked, required double eaten}) {
  final left = cooked - eaten;
  return left < 1 - 1e-9 ? 0 : left;
}

/// The day a dish keeps until: made on [from], good for [days] in the
/// fridge; no date in the freezer, as the pantry has it (D-065).
Day? leftoverKeepsUntil(PantryPlace place, Day from, int days) =>
    place == PantryPlace.freezer ? null : from.add(days);

/// A planned meal that will eat from a dish.
typedef PlannedLeftover = ({
  String mealId,
  Day day,
  MealSlot slot,
  double servings,
});

/// A dish in the fridge or freezer: "Chili", 2 servings, made Sat 19.
class LeftoverDish {
  const LeftoverDish({
    required this.id,
    required this.title,
    this.recipeId,
    this.mealId,
    required this.left,
    required this.madeOn,
    required this.place,
    this.expiresOn,
    this.plannedFor = const [],
  });

  final String id;
  final String title;
  final String? recipeId;

  /// The meal it was cooked for; null for one added by hand.
  final String? mealId;

  /// Servings still there.
  final double left;
  final Day madeOn;

  /// The fridge or the freezer.
  final PantryPlace place;

  /// The last day it's good on; null: no date (frozen).
  final Day? expiresOn;

  /// The meals not eaten yet that are planned from it, in day order.
  final List<PlannedLeftover> plannedFor;

  /// Past its date, or [useSoonDays] or fewer left.
  bool useSoon(Day today) {
    final d = expiresOn?.difference(today);
    return d != null && d <= useSoonDays;
  }

  /// The next meal planned from it, from [today] on.
  PlannedLeftover? nextMeal(Day today) =>
      plannedFor.where((m) => !m.day.isBefore(today)).firstOrNull;

  /// Today's meal planned from it: eating some now is that meal.
  PlannedLeftover? mealToday(Day today) =>
      plannedFor.where((m) => m.day == today).firstOrNull;

  /// The servings one tap on "Ate" takes: today's meal's, else 1, and
  /// never more than there are.
  double bite(Day today) => min(left, mealToday(today)?.servings ?? 1);
}

/// The list's sections: "Use soon" (past its date or nearly), then Fridge
/// and Freezer; each by date, then the day it was made, then name. Empty
/// ones are left out.
List<(String, List<LeftoverDish>)> leftoverSections(
  List<LeftoverDish> dishes,
  Day today,
) {
  int order(LeftoverDish a, LeftoverDish b) {
    final ea = a.expiresOn, eb = b.expiresOn;
    if (ea != eb) {
      if (ea == null) return 1;
      if (eb == null) return -1;
      return ea.compareTo(eb);
    }
    final made = a.madeOn.compareTo(b.madeOn);
    if (made != 0) return made;
    final n = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    return n != 0 ? n : a.id.compareTo(b.id);
  }

  List<LeftoverDish> where(bool Function(LeftoverDish) test) => [
    for (final d in dishes)
      if (test(d)) d,
  ]..sort(order);

  return [
    ('Use soon', where((d) => d.useSoon(today))),
    for (final p in const [PantryPlace.fridge, PantryPlace.freezer])
      (p.label, where((d) => d.place == p && !d.useSoon(today))),
  ].where((s) => s.$2.isNotEmpty).toList();
}
