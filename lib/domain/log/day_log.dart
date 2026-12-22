/// The food log (3b, D-090): what was eaten on each day. The plan is the
/// log: a planned meal counts as eaten once its day comes, unless it's
/// marked skipped or eaten in another amount; food off the plan is added
/// by hand.
library;

import '../ingredients/scaler.dart';
import '../planner/day.dart';
import '../planner/plan_enums.dart';

/// Calories, grams of protein, fat and carbs, and cost in cents: of one
/// serving, or added up. Any may be unknown.
class FoodNumbers {
  const FoodNumbers({
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    this.cents,
  });

  static const none = FoodNumbers();

  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;
  final double? cents;

  bool get isEmpty =>
      kcal == null &&
      protein == null &&
      fat == null &&
      carbs == null &&
      cents == null;

  static double? _times(double? x, double by) => x == null ? null : x * by;

  FoodNumbers operator *(double by) => FoodNumbers(
    kcal: _times(kcal, by),
    protein: _times(protein, by),
    fat: _times(fat, by),
    carbs: _times(carbs, by),
    cents: _times(cents, by),
  );

  /// A number missing on one side counts as nothing; missing on both, it
  /// stays missing.
  static double? _plus(double? a, double? b) =>
      a == null && b == null ? null : (a ?? 0) + (b ?? 0);

  FoodNumbers operator +(FoodNumbers o) => FoodNumbers(
    kcal: _plus(kcal, o.kcal),
    protein: _plus(protein, o.protein),
    fat: _plus(fat, o.fat),
    carbs: _plus(carbs, o.carbs),
    cents: _plus(cents, o.cents),
  );

  @override
  bool operator ==(Object other) =>
      other is FoodNumbers &&
      other.kcal == kcal &&
      other.protein == protein &&
      other.fat == fat &&
      other.carbs == carbs &&
      other.cents == cents;

  @override
  int get hashCode => Object.hash(kcal, protein, fat, carbs, cents);

  @override
  String toString() =>
      'FoodNumbers(kcal: $kcal, protein: $protein, fat: $fat, '
      'carbs: $carbs, cents: $cents)';
}

/// A meal on the plan, as the log reads it, with one serving's numbers as
/// the recipe has them now.
class PlanFood {
  const PlanFood({
    required this.mealId,
    required this.day,
    required this.slot,
    this.position = 0,
    required this.title,
    this.recipeId,
    required this.mode,
    this.status = MealStatus.planned,
    this.perServing = FoodNumbers.none,
    this.estimated = true,
    this.portion = 1,
  });

  final String mealId;
  final Day day;
  final MealSlot slot;
  final int position;
  final String title;
  final String? recipeId;
  final MealMode mode;
  final MealStatus status;
  final FoodNumbers perServing;

  /// Some of [perServing] is the app's estimate.
  final bool estimated;

  /// The owner's servings the plan gave it (D-140): what the log counts
  /// until the owner says otherwise.
  final double portion;
}

/// A row of the log: food off the plan ([mealId] null), or what was eaten
/// of a planned meal: its amount, and its numbers as they were then.
class LoggedFood {
  const LoggedFood({
    required this.id,
    required this.day,
    required this.slot,
    this.mealId,
    this.recipeId,
    required this.name,
    this.servings = 1,
    this.perServing = FoodNumbers.none,
    this.estimated = false,
  });

  final String id;
  final Day day;
  final MealSlot slot;
  final String? mealId;
  final String? recipeId;
  final String name;

  /// How much was eaten, in servings of [perServing].
  final double servings;
  final FoodNumbers perServing;
  final bool estimated;
}

enum EntryState { eaten, planned, skipped }

/// One thing on a day of the log.
class LogEntry {
  const LogEntry({
    required this.slot,
    required this.title,
    required this.state,
    this.servings = 1,
    this.perServing = FoodNumbers.none,
    this.estimated = false,
    this.mealId,
    this.logId,
    this.recipeId,
    this.mode,
    this.mealStatus,
  });

  final MealSlot slot;
  final String title;
  final EntryState state;
  final double servings;
  final FoodNumbers perServing;
  final bool estimated;

  /// The planned meal it is; null for food off the plan.
  final String? mealId;

  /// Its row in the log; null for a planned meal eaten as planned and not
  /// yet kept.
  final String? logId;
  final String? recipeId;

  /// The planned meal's mode and status; null off the plan.
  final MealMode? mode;
  final MealStatus? mealStatus;

  bool get fromPlan => mealId != null;

  /// What it adds to the day: nothing when skipped.
  FoodNumbers get total =>
      state == EntryState.skipped ? FoodNumbers.none : perServing * servings;

  /// Counted (eaten or planned) but with no calories to add.
  bool get missingCalories =>
      state != EntryState.skipped && perServing.kcal == null;
}

/// A day of the log.
class DayLog {
  DayLog(this.day, {required this.future, this.entries = const []});

  final Day day;

  /// After today: its meals are still to come.
  final bool future;

  /// In meal order; within a meal, the plan's dishes first.
  final List<LogEntry> entries;

  bool get isEmpty => entries.isEmpty;

  /// What the day adds up to: eaten, or for a day still to come, planned.
  FoodNumbers get total => entries.fold(
    FoodNumbers.none,
    (sum, e) => e.state == (future ? EntryState.planned : EntryState.eaten)
        ? sum + e.total
        : sum,
  );

  /// The entries counted in [total] that have no calories.
  int get missingCalories => entries
      .where(
        (e) =>
            e.missingCalories &&
            e.state == (future ? EntryState.planned : EntryState.eaten),
      )
      .length;

  /// How many entries count (eaten, or planned on a day to come).
  int get counted => entries.where((e) => e.state != EntryState.skipped).length;

  List<LogEntry> inSlot(MealSlot slot) => [
    for (final e in entries)
      if (e.slot == slot) e,
  ];
}

/// The log of each of [days]: the planned [meals] (eaten once their day
/// has come, unless skipped), with what [logged] says about them, plus the
/// food off the plan in [logged]. Meals of [MealMode.skip] aren't food. A
/// row for a planned meal that's no longer among [meals] (deleted, or its
/// recipe deleted) counts for nothing.
Map<Day, DayLog> buildDayLogs({
  required Iterable<Day> days,
  required Day today,
  required List<PlanFood> meals,
  required List<LoggedFood> logged,
}) {
  final byMeal = {for (final l in logged) ?l.mealId: l};
  final entries = <Day, List<(int, int, LogEntry)>>{};
  for (final m in meals) {
    if (m.mode == MealMode.skip) continue;
    final row = byMeal[m.mealId];
    final state = m.status == MealStatus.skipped
        ? EntryState.skipped
        : m.day.isAfter(today)
        ? EntryState.planned
        : EntryState.eaten;
    entries.putIfAbsent(m.day, () => []).add((
      0,
      m.position,
      LogEntry(
        slot: m.slot,
        title: m.title,
        state: state,
        servings: row?.servings ?? m.portion,
        perServing: row?.perServing ?? m.perServing,
        estimated: row?.estimated ?? m.estimated,
        mealId: m.mealId,
        logId: row?.id,
        recipeId: m.recipeId,
        mode: m.mode,
        mealStatus: m.status,
      ),
    ));
  }
  var order = 0;
  for (final l in logged) {
    if (l.mealId != null) continue;
    entries.putIfAbsent(l.day, () => []).add((
      1,
      order++,
      LogEntry(
        slot: l.slot,
        title: l.name,
        state: l.day.isAfter(today) ? EntryState.planned : EntryState.eaten,
        servings: l.servings,
        perServing: l.perServing,
        estimated: l.estimated,
        logId: l.id,
        recipeId: l.recipeId,
      ),
    ));
  }
  return {
    for (final d in days)
      d: DayLog(
        d,
        future: d.isAfter(today),
        entries: [
          for (final (_, _, e)
              in (entries[d] ?? <(int, int, LogEntry)>[])..sort((a, b) {
                final bySlot = a.$3.slot.index - b.$3.slot.index;
                if (bySlot != 0) return bySlot;
                final byKind = a.$1 - b.$1;
                return byKind != 0 ? byKind : a.$2 - b.$2;
              }))
            e,
        ],
      ),
  };
}

/// "1 serving", "½ serving", "1½ servings".
String servingsText(double servings) =>
    '${formatQuantity(servings)} serving${servings > 0 && servings <= 1 ? '' : 's'}';

/// The amounts offered for a meal: ½, 1, 1½, 2 and 3 servings.
const servingChoices = [0.5, 1.0, 1.5, 2.0, 3.0];

/// The days a month's grid shows: whole weeks from Sunday, from the week
/// of the month's first day to the week of its last.
List<Day> monthGrid(int year, int month) {
  final first = Day(year, month, 1);
  final last = Day(year, month + 1, 1).add(-1);
  final start = first.add(-(first.weekday % 7));
  final end = last.add(6 - last.weekday % 7);
  return [for (var d = start; !d.isAfter(end); d = d.add(1)) d];
}
