import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_settings.dart';

/// What time it is. Widget tests override it, so "today" is a known day.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The meals of a range of days (first, last), in day and meal order.
final calendarProvider = StreamProvider.autoDispose
    .family<List<MealView>, (Day, Day)>(
      (ref, range) =>
          ref.watch(planRepositoryProvider).watchDays(range.$1, range.$2),
    );

/// One meal, live, for its sheet; null once it's deleted.
final mealProvider = StreamProvider.autoDispose.family<MealView?, String>(
  (ref, id) => ref.watch(planRepositoryProvider).watchMeal(id),
);

/// The generated plans that touch a range of days ("Plan a week" offers
/// a week without one first).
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

/// The settings a new plan starts from (the default preset's, else the
/// last used, else D-030's), for the shopping weekday and people.
final startingSettingsProvider = Provider<PlanSettings>(
  (ref) => PlanRepository.startingSettingsOf(
    ref.watch(presetsProvider).value ?? const [],
  ),
);

/// Recipes whose title or ingredients match a search, for pickers.
final recipeSearchProvider = StreamProvider.autoDispose
    .family<List<RecipeCard>, String>(
      (ref, query) => ref
          .watch(recipeRepositoryProvider)
          .watchLibrary(LibraryFilter(search: query)),
    );
