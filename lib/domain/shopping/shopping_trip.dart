import '../planner/day.dart';
import '../planner/periods.dart';

/// One list on the Shopping tab: a shopping period's, or a shared plan's,
/// for the dishes you said you'd make on days no period covers (D-283).
/// Such a dish is on your list without a period; once one covers its day,
/// it's on that period's list like any other.
class ShoppingTrip {
  /// The list of [period].
  ShoppingTrip.period(ShoppingPeriod period)
    : sharedPlanId = null,
      name = null,
      range = period.range,
      shoppingDay = period.shoppingDay,
      end = period.end;

  /// The list of a shared plan: [range] is the first to the last day of
  /// the dishes on it, [end] the plan's last day, and [today] when you'd
  /// shop, as no period says.
  const ShoppingTrip.shared({
    required String this.sharedPlanId,
    required String this.name,
    required this.range,
    required this.end,
    required Day today,
  }) : shoppingDay = today;

  /// The shared plan it's for; null for a period's list.
  final String? sharedPlanId;

  /// The shared plan's name; null for a period's list.
  final String? name;

  /// The days of its meals.
  final PlanPeriod range;

  final Day shoppingDay;

  /// The day its hand-added items are stored under (`tripEnd`).
  final Day end;

  bool get isShared => sharedPlanId != null;

  @override
  bool operator ==(Object other) =>
      other is ShoppingTrip &&
      other.sharedPlanId == sharedPlanId &&
      other.name == name &&
      other.range == range &&
      other.shoppingDay == shoppingDay &&
      other.end == end;

  @override
  int get hashCode => Object.hash(sharedPlanId, name, range, shoppingDay, end);

  @override
  String toString() => 'ShoppingTrip(${name ?? 'period'}, $range)';
}
