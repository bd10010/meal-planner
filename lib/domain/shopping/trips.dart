/// Shopping trips: which days one shop buys for (D-036). A saved plan is a
/// trip of its own; weeks without one get weekly trips from the shopping
/// weekday (shop Sunday → Monday to Sunday, D-030).
library;

import '../planner/day.dart';

class ShoppingTrip {
  const ShoppingTrip(this.shoppingDay, this.period);

  final Day shoppingDay;
  final PlanPeriod period;

  @override
  bool operator ==(Object other) =>
      other is ShoppingTrip &&
      other.shoppingDay == shoppingDay &&
      other.period == period;

  @override
  int get hashCode => Object.hash(shoppingDay, period);

  @override
  String toString() => 'ShoppingTrip(shop $shoppingDay for $period)';
}

/// The trip under way today ([current]: its days include today) and the
/// next one ([next]: the first shopping day on or after today). They're
/// the same trip on a day a plan's shopping day falls on its own first
/// day ("the rest of this week", planned today).
///
/// [plans] are the saved plans' trips; [shoppingWeekday] is the default
/// preset's ([DateTime.monday] to [DateTime.sunday]).
({ShoppingTrip current, ShoppingTrip next}) tripsAround(
  Day today,
  int shoppingWeekday,
  Iterable<ShoppingTrip> plans,
) {
  final sorted = plans.toList()
    ..sort((a, b) => a.shoppingDay.compareTo(b.shoppingDay));

  // A weekly trip from shopping day [s], cut short where a plan starts.
  ShoppingTrip weekly(Day s) {
    var end = s.add(7);
    for (final p in sorted) {
      final start = p.period.start;
      if (start.isAfter(s) && !start.isAfter(end)) {
        end = start.add(-1);
        break;
      }
    }
    if (end.isBefore(s.add(1))) end = s.add(1);
    return ShoppingTrip(s, PlanPeriod(s.add(1), end));
  }

  final covering = sorted.where((p) => p.period.contains(today));
  final current = covering.isNotEmpty
      ? covering.last
      : weekly(today.add(-((today.weekday - shoppingWeekday - 1) % 7 + 1)));

  final weeklyNext = weekly(nextShoppingDay(today, shoppingWeekday));
  final upcoming = sorted.where((p) => !p.shoppingDay.isBefore(today));
  final planNext = upcoming.isEmpty ? null : upcoming.first;
  final next =
      planNext != null && !planNext.shoppingDay.isAfter(weeklyNext.shoppingDay)
      ? planNext
      : weeklyNext;
  return (current: current, next: next);
}

/// The trip after [trip]: what the shop on (or before) its last day buys
/// for. Offered on the day a trip is shopped for, when the current and
/// next trips are the same one, so the week after stays in reach. Null
/// when that trip wouldn't start after [trip] ends.
ShoppingTrip? tripAfter(
  ShoppingTrip trip,
  int shoppingWeekday,
  Iterable<ShoppingTrip> plans,
) {
  final after = tripsAround(trip.period.end, shoppingWeekday, plans).next;
  return after.period.start.isAfter(trip.period.end) ? after : null;
}
