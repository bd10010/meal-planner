import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../../services/meal_alerts.dart';

/// Meal reminders' notifications (D-091). `main.dart` puts the phone's in;
/// widget tests keep this one, which does nothing.
final mealAlertsProvider = Provider<MealAlerts>((ref) => const NoMealAlerts());

/// The usual meal times, in minutes from midnight.
final usualMealTimesProvider = StreamProvider<Map<MealSlot, int>>(
  (ref) => ref.watch(mealTimeRepositoryProvider).watchUsual(),
);

/// The meals of a range of days with a time of their own.
final mealTimesProvider = StreamProvider.autoDispose
    .family<Map<(Day, MealSlot), MealTimeRow>, (Day, Day)>(
      (ref, range) =>
          ref.watch(mealTimeRepositoryProvider).watchTimes(range.$1, range.$2),
    );

/// The cooked meals of the days in range, with what reminders need.
final dishesProvider = StreamProvider.autoDispose
    .family<List<ReminderDish>, (Day, Day)>(
      (ref, range) =>
          ref.watch(mealTimeRepositoryProvider).watchDishes(range.$1, range.$2),
    );

/// How many days ahead reminders are scheduled: the window moves on each
/// time the app is opened.
const reminderDays = 14;

/// Bumped when the app comes back, so the reminders are worked out again
/// from the time then (past ones drop, the window moves on).
final reminderTickProvider = NotifierProvider<ReminderTick, int>(
  ReminderTick.new,
);

class ReminderTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// The reminders wanted from now to [reminderDays] ahead; null while
/// loading.
final mealRemindersProvider = Provider.autoDispose<List<MealReminder>?>((ref) {
  ref.watch(reminderTickProvider);
  final now = ref.watch(clockProvider)();
  final today = Day.of(now);
  final range = (today, today.add(reminderDays));
  final dishes = ref.watch(dishesProvider(range)).value;
  final own = ref.watch(mealTimesProvider(range)).value;
  final usual = ref.watch(usualMealTimesProvider).value;
  if (dishes == null || own == null || usual == null) return null;
  return mealReminders(
    dishes: dishes,
    timeOf: (d, s) => mealTimeOf(usual, own, d, s),
    now: now,
  );
});

/// A tap on a meal reminder: open its recipe. A count, so the same recipe
/// twice opens twice.
final openRecipeRequestProvider =
    NotifierProvider<OpenRecipeRequest, (int, String?)>(OpenRecipeRequest.new);

class OpenRecipeRequest extends Notifier<(int, String?)> {
  @override
  (int, String?) build() => (0, null);

  void request(String recipeId) => state = (state.$1 + 1, recipeId);
}
