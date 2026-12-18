import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../plan/plan_format.dart';

/// [text] with a capital first letter ("chicken thighs" → "Chicken
/// thighs"), as the shopping list shows names.
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// How long [item] keeps, for its row (D-065): "Keeps until about Fri
/// 25", "Use by tomorrow", "Past its date: Wed 16", "Frozen since Sat
/// 19", "Added today".
String keepsText(PantryItem item, Day today) {
  if (item.place == PantryPlace.freezer) {
    return 'Frozen since ${dayChip(item.addedOn, today).toLowerCaseFirst}';
  }
  final until = item.expiresOn;
  if (until == null) {
    return 'Added ${dayChip(item.addedOn, today).toLowerCaseFirst}';
  }
  final days = until.difference(today);
  if (days < 0) return 'Past its date: ${dayChip(until, today)}';
  if (days <= useSoonDays) {
    return 'Use by ${dayChip(until, today).toLowerCaseFirst}';
  }
  return 'Keeps until about ${dayChip(until, today)}';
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

extension on String {
  /// "Today" → "today", "Thu 17" stays.
  String get toLowerCaseFirst => switch (this) {
    'Today' => 'today',
    'Tomorrow' => 'tomorrow',
    _ => this,
  };
}
