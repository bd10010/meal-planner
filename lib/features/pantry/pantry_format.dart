import '../../domain/leftovers/leftovers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../plan/plan_format.dart';

/// [text] with a capital first letter ("chicken thighs" → "Chicken
/// thighs"), as the shopping list shows names.
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// How long [item] keeps, for its row (D-065): "Keeps until about Fri
/// 25", "Keeps until about Thu 7 Jan", "Use by tomorrow", "Past its date:
/// Wed 16", "Frozen since Sat 19 Sep", "Added today".
String keepsText(PantryItem item, Day today) {
  if (item.place == PantryPlace.freezer) {
    return 'Frozen since ${_when(item.addedOn, today).toLowerCaseFirst}';
  }
  final until = item.expiresOn;
  if (until == null) {
    return 'Added ${_when(item.addedOn, today).toLowerCaseFirst}';
  }
  return keepsUntilText(until, today);
}

/// How long something good until [until] keeps, food or a cooked dish.
String keepsUntilText(Day until, Day today) {
  final days = until.difference(today);
  if (days < 0) return 'Past its date: ${_when(until, today)}';
  if (days <= useSoonDays) {
    return 'Use by ${_when(until, today).toLowerCaseFirst}';
  }
  return 'Keeps until about ${_when(until, today)}';
}

/// "Today", "Tomorrow", "Fri 25" this month, "Thu 7 Jan" in another, and
/// "Sat 19 Dec 2026" when that's more than half a year away.
String _when(Day d, Day today) {
  final days = d.difference(today);
  if (days == 1 || (d.month == today.month && d.year == today.year)) {
    return dayChip(d, today);
  }
  final date = shortDate(d);
  return days.abs() > 182 ? '$date ${d.year}' : date;
}

/// The snack after "How much is left" changed [item]: "Eggs: 6 left",
/// "Milk: about ½ of 1 gallon left", "Rice: about ½ left", "Rice: all of
/// it".
String leftChangedText(PantryItem item) {
  final name = capitalized(item.name);
  return switch (leftText(item)) {
    '' => '$name: all of it',
    final t when t.endsWith(' left') => '$name: $t',
    final t => '$name: $t left',
  };
}

/// Where [items] are and how much there is, for a shopping list row:
/// "In the fridge · 1 gallon", "In the fridge and cupboard · 2 + 1 lb",
/// "In the cupboard".
String atHomeText(List<PantryItem> items) {
  final places = [
    for (final p in PantryPlace.values)
      if (items.any((i) => i.place == p)) p.label.toLowerCase(),
  ];
  final amounts = [
    for (final i in items)
      if (leftText(i) case final t when t.isNotEmpty) t,
  ];
  final where = 'In the ${places.join(' and ')}';
  return amounts.isEmpty ? where : '$where · ${amounts.join(' + ')}';
}

/// How long a cooked dish keeps, for its row (3a): as a pantry item, or
/// "Frozen · made Sat 19", "Made today" with no date.
String leftoverKeepsText(LeftoverDish dish, Day today) {
  final made = 'made ${_when(dish.madeOn, today).toLowerCaseFirst}';
  if (dish.place == PantryPlace.freezer) return 'Frozen · $made';
  final until = dish.expiresOn;
  return until == null ? capitalized(made) : keepsUntilText(until, today);
}

extension on String {
  /// "Today" → "today", "Thu 17" stays.
  String get toLowerCaseFirst => switch (this) {
    'Today' => 'today',
    'Tomorrow' => 'tomorrow',
    _ => this,
  };
}
