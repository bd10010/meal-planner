import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/log/day_log.dart';
import '../../domain/planner/day.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../plan/plan_providers.dart';

/// A month of the calendar.
class Month {
  const Month(this.year, this.month);
  Month.of(Day d) : this(d.year, d.month);

  final int year;
  final int month;

  Month add(int months) {
    final i = year * 12 + month - 1 + months;
    return Month(i ~/ 12, i % 12 + 1);
  }

  bool contains(Day d) => d.year == year && d.month == month;

  /// The grid's days: whole weeks from Sunday.
  List<Day> get grid => monthGrid(year, month);

  @override
  bool operator ==(Object other) =>
      other is Month && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-$month';
}

/// Today, by the app's clock.
final logTodayProvider = Provider.autoDispose<Day>(
  (ref) => Day.of(ref.watch(clockProvider)()),
);

/// The day picked on the calendar; null: today.
final pickedDayProvider = NotifierProvider.autoDispose<PickedDay, Day?>(
  PickedDay.new,
);

class PickedDay extends Notifier<Day?> {
  @override
  Day? build() => null;

  void set(Day? day) => state = day;
}

/// The month shown; null: the picked day's.
final shownMonthProvider = NotifierProvider.autoDispose<ShownMonth, Month?>(
  ShownMonth.new,
);

class ShownMonth extends Notifier<Month?> {
  @override
  Month? build() => null;

  void set(Month? month) => state = month;
}

final _planFoodsProvider = StreamProvider.autoDispose
    .family<List<PlanFood>, (Day, Day)>(
      (ref, range) => ref
          .watch(foodLogRepositoryProvider)
          .watchPlanFoods(range.$1, range.$2),
    );

final _loggedProvider = StreamProvider.autoDispose
    .family<List<LoggedFood>, (Day, Day)>(
      (ref, range) =>
          ref.watch(foodLogRepositoryProvider).watchLogged(range.$1, range.$2),
    );

/// The log of every day from the first day to the last; null while it
/// loads.
final rangeLogProvider = Provider.autoDispose
    .family<Map<Day, DayLog>?, (Day, Day)>((ref, range) {
      final meals = ref.watch(_planFoodsProvider(range)).value;
      final logged = ref.watch(_loggedProvider(range)).value;
      if (meals == null || logged == null) return null;
      return buildDayLogs(
        days: [for (var d = range.$1; !d.isAfter(range.$2); d = d.add(1)) d],
        today: ref.watch(logTodayProvider),
        meals: meals,
        logged: logged,
      );
    });

/// The log of every day on [month]'s grid; null while it loads.
final monthLogProvider = Provider.autoDispose.family<Map<Day, DayLog>?, Month>((
  ref,
  month,
) {
  final grid = month.grid;
  return ref.watch(rangeLogProvider((grid.first, grid.last)));
});

/// The first days of the shopping periods (D-040): 🛒 on the calendar.
final shoppingDaysProvider = Provider.autoDispose<Set<Day>>(
  (ref) => {
    for (final p in ref.watch(periodsProvider).value ?? const []) p.start,
  },
);

/// Meal parts whose name or ingredients match a search; all with nothing
/// typed (the calendar's "+", D-106).
final partSearchProvider = StreamProvider.autoDispose
    .family<List<RecipeCard>, String>(
      (ref, query) => ref
          .watch(recipeRepositoryProvider)
          .watchLibrary(LibraryFilter(search: query, kind: RecipeKind.part)),
    );

/// Food off the plan added before, newest first (for "+ Add food").
final recentFoodsProvider = FutureProvider.autoDispose<List<LoggedFood>>(
  (ref) => ref.watch(foodLogRepositoryProvider).recents(),
);
