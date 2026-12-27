import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/storage/shelf_life.dart';

/// The meals of a range of days (first, last), in day and meal order.
final calendarProvider = StreamProvider.autoDispose
    .family<List<MealView>, (Day, Day)>(
      (ref, range) =>
          ref.watch(planRepositoryProvider).watchDays(range.$1, range.$2),
    );

/// Every recipe's fresh ingredients that don't keep a whole period, by
/// recipe id (D-048): what to freeze, what may not keep.
final perishablesProvider =
    StreamProvider.autoDispose<Map<String, List<Perishable>>>(
      (ref) => ref.watch(planRepositoryProvider).watchPerishables(),
    );

/// One meal, live, for its sheet; null once it's deleted.
final mealProvider = StreamProvider.autoDispose.family<MealView?, String>(
  (ref, id) => ref.watch(planRepositoryProvider).watchMeal(id),
);

/// The generated plans that touch a range of days ("Plan meals" says
/// when its days were planned before).
final plansProvider = StreamProvider.autoDispose
    .family<List<MealPlan>, (Day, Day)>(
      (ref, range) =>
          ref.watch(planRepositoryProvider).watchPlans(range.$1, range.$2),
    );

/// Every shopping period, by start (D-040).
final periodsProvider = StreamProvider<List<ShoppingPeriod>>(
  (ref) => ref.watch(periodRepositoryProvider).watchPeriods(),
);

/// Saved presets: the default first, then "Last used", then by name.
final presetsProvider = StreamProvider<List<PlanPreset>>(
  (ref) => ref.watch(planRepositoryProvider).watchPresets(),
);

/// Recipes whose title or ingredients match a search, for pickers.
final recipeSearchProvider = StreamProvider.autoDispose
    .family<List<RecipeCard>, String>(
      (ref, query) => ref
          .watch(recipeRepositoryProvider)
          .watchLibrary(LibraryFilter(search: query)),
    );

/// The period the Plan tab shows, picked with its arrows or its list
/// (D-040); null: the usual one ([periodShown]).
final pickedPeriodProvider = NotifierProvider<PickedPeriod, String?>(
  PickedPeriod.new,
);

class PickedPeriod extends Notifier<String?> {
  @override
  String? build() => null;

  void pick(String? id) => state = id;
}

/// The period the Plan tab shows: the one picked, else today's, else the
/// next, else the last. Null while loading and when there are none.
final shownPeriodProvider = Provider.autoDispose<ShoppingPeriod?>((ref) {
  final periods = ref.watch(periodsProvider).value;
  if (periods == null) return null;
  final id = ref.watch(pickedPeriodProvider);
  return periods.where((p) => p.id == id).firstOrNull ??
      periodShown(periods, Day.of(ref.watch(clockProvider)()));
});

/// The dishes picked on the Plan tab to delete at once (D-040): a press
/// released without dragging starts it; empty means not selecting.
/// `HomeShell` reads it too: back ends it, and the "+" hides meanwhile.
final planSelectionProvider = NotifierProvider<PlanSelection, Set<String>>(
  PlanSelection.new,
);

/// True while a dish on the Plan tab is being dragged. `HomeShell` hides
/// the "Plan meals" button meanwhile, so it covers no day (D-044).
final planDraggingProvider = NotifierProvider<PlanDragging, bool>(
  PlanDragging.new,
);

class PlanDragging extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool dragging) {
    if (state != dragging) state = dragging;
  }
}

class PlanSelection extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};

  /// Picks all of [ids], or drops them all if they're all picked already
  /// (a day's heading).
  void toggleAll(Iterable<String> ids) => state = ids.every(state.contains)
      ? state.difference(ids.toSet())
      : {...state, ...ids};

  void selectAll(Iterable<String> ids) => state = {...ids};

  void clear() {
    if (state.isNotEmpty) state = const {};
  }
}

/// What the Plan tab shows (D-101): one shopping period's days, or the
/// month calendar with what was eaten.
enum PlanView { period, month }

/// The Plan tab's view. Kept while the app runs (switching tabs keeps it);
/// the app starts on the period.
final planViewProvider = NotifierProvider<PlanViewChoice, PlanView>(
  PlanViewChoice.new,
);

class PlanViewChoice extends Notifier<PlanView> {
  @override
  PlanView build() => PlanView.period;

  void set(PlanView view) => state = view;
}
