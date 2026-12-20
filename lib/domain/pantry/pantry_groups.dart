/// Finding things in the pantry (D-089): by where they're kept, by food
/// group, by name; and one row for the same food bought more than once.
library;

import '../shopping/aisles.dart';
import 'pantry.dart';

/// An item's food group: its aisle on the shopping list (D-036), so the
/// pantry and the list sort food the same way.
Aisle foodGroupOf(PantryItem item) => aisleFor(item.key);

/// What the Pantry tab calls a food group. "Pantry" would be confusing on
/// the Pantry tab, and the owner says seasonings.
String foodGroupLabel(Aisle group) => switch (group) {
  Aisle.pantry => 'Cans, jars & dry',
  Aisle.baking => 'Spices & baking',
  _ => group.label,
};

/// What the Pantry tab shows: the places and food groups picked (none
/// picked: all of them) and the words typed.
class PantryFilter {
  const PantryFilter({
    this.places = const {},
    this.groups = const {},
    this.text = '',
  });

  final Set<PantryPlace> places;
  final Set<Aisle> groups;
  final String text;

  bool get isEmpty => places.isEmpty && groups.isEmpty && text.trim().isEmpty;

  /// Whether [item] is shown: in a place picked, in a group picked, and
  /// with every typed word starting a word of its name ("chi" finds
  /// "chicken thighs" and "chives", "milk" finds "2% milk").
  bool matches(PantryItem item) {
    if (places.isNotEmpty && !places.contains(item.place)) return false;
    if (groups.isNotEmpty && !groups.contains(foodGroupOf(item))) return false;
    final typed = _words(text);
    if (typed.isEmpty) return true;
    final name = _words(item.name);
    return typed.every((t) => name.any((w) => w.startsWith(t)));
  }

  PantryFilter copyWith({
    Set<PantryPlace>? places,
    Set<Aisle>? groups,
    String? text,
  }) => PantryFilter(
    places: places ?? this.places,
    groups: groups ?? this.groups,
    text: text ?? this.text,
  );
}

List<String> _words(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9%/]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// The food groups [items] are in, in the shopping list's order: the
/// chips worth showing.
List<Aisle> foodGroupsIn(Iterable<PantryItem> items) {
  final present = {for (final i in items) foodGroupOf(i)};
  return [
    for (final a in Aisle.values)
      if (present.contains(a)) a,
  ];
}

/// [items] (already in the order to show them) with the same food in the
/// same place together, in the place of the first of them: two gallons of
/// "2% milk" from two stores are one row. Each list is in [items]' order,
/// so its first is the one to use first.
List<List<PantryItem>> sameFoodTogether(List<PantryItem> items) {
  final groups = <String, List<PantryItem>>{};
  for (final i in items) {
    groups.putIfAbsent(_sameKey(i), () => []).add(i);
  }
  return groups.values.toList();
}

String _sameKey(PantryItem i) =>
    '${i.place.name}|${i.name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';

/// How much there is of [items] together: "2 gallons" when they share a
/// unit and each amount is known, else each one's ("1 lb + some").
String leftTogetherText(List<PantryItem> items) {
  if (items.length == 1) return leftText(items.single);
  final unit = items.first.unit;
  if (items.every((i) => i.quantity != null && i.unit == unit)) {
    final total = items.fold<double>(0, (s, i) => s + i.quantityLeft!);
    return leftText(
      PantryItem(
        id: '',
        name: '',
        key: '',
        quantity: total,
        unit: unit,
        place: items.first.place,
        addedOn: items.first.addedOn,
      ),
    );
  }
  final each = [for (final i in items) leftText(i)];
  return [for (final t in each) t.isEmpty ? 'some' : t].join(' + ');
}
