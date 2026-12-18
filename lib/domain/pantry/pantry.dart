/// The pantry (2a, D-065): what's at home, where it's kept, how much is
/// left and how long it keeps. Pure Dart; the screens word the dates.
library;

import '../ingredients/scaler.dart';
import '../ingredients/units.dart';
import '../planner/day.dart';
import '../shopping/aisles.dart';
import '../storage/shelf_life.dart';

/// Where an item is kept. Stored by name (D-020): never rename one.
enum PantryPlace {
  fridge('Fridge'),
  freezer('Freezer'),
  cupboard('Cupboard');

  const PantryPlace(this.label);
  final String label;

  /// "in the fridge".
  String get inThe => 'in the ${label.toLowerCase()}';
}

/// Why an item left the pantry. Stored by name (D-020).
enum PantryGone { used, thrownOut }

/// An item with less than this share left counts as used up.
const usedUpBelow = 0.02;

/// An item with this many days or fewer left shows under "Use soon".
const useSoonDays = 2;

/// One thing at home: "2 lb chicken thighs" in the fridge since Sat 19.
class PantryItem {
  const PantryItem({
    required this.id,
    required this.name,
    required this.key,
    this.quantity,
    this.unit,
    this.left = 1,
    required this.place,
    required this.addedOn,
    this.expiresOn,
  });

  final String id;

  /// What it is, as typed without its amount ("chicken thighs").
  final String name;

  /// Its shopping key, so the shopping list can find it.
  final String key;

  /// How much was added, in [unit] (a units.dart key; null: a plain
  /// count). Null when no amount was given: "some".
  final double? quantity;
  final String? unit;

  /// The share still there: 1 when it's whole, down to 0.
  final double left;
  final PantryPlace place;

  /// The day it was bought or put in the pantry.
  final Day addedOn;

  /// The last day it's good on (an estimate the owner can change); null:
  /// it keeps (frozen, dry goods, or no source gave a number).
  final Day? expiresOn;

  /// The amount still there, in [unit]; null when the amount isn't known.
  double? get quantityLeft => quantity == null ? null : quantity! * left;

  /// Whether it's still good on [day].
  bool goodOn(Day day) => expiresOn == null || !expiresOn!.isBefore(day);

  /// Days until [expiresOn] from [today] (0 on the day, less once it's
  /// past); null when it has no date.
  int? daysLeft(Day today) => expiresOn?.difference(today);

  /// Past its date, or [useSoonDays] or fewer left.
  bool useSoon(Day today) {
    final d = daysLeft(today);
    return d != null && d <= useSoonDays;
  }

  PantryItem copyWith({double? left}) => PantryItem(
    id: id,
    name: name,
    key: key,
    quantity: quantity,
    unit: unit,
    left: left ?? this.left,
    place: place,
    addedOn: addedOn,
    expiresOn: expiresOn,
  );

  @override
  String toString() =>
      'PantryItem($name, ${quantity ?? '-'} ${unit ?? ''}, left $left, '
      '${place.name}, until ${expiresOn ?? '-'})';
}

/// Where an item with shopping key [key] usually goes (D-065): by its
/// aisle, the freezer when it says it's frozen, and produce in the fridge
/// only when it doesn't keep (onions and potatoes stay out).
PantryPlace placeFor(String key, {String? unit, String name = ''}) {
  final words = '${name.toLowerCase()} $key';
  if (RegExp(r'\bfrozen\b').hasMatch(words)) return PantryPlace.freezer;
  return switch (aisleFor(key, unitKeys: [unit])) {
    Aisle.meat || Aisle.dairy => PantryPlace.fridge,
    Aisle.frozen => PantryPlace.freezer,
    Aisle.produce =>
      shelfLifeFor(key, unitKeys: [unit], name: name) == null
          ? PantryPlace.cupboard
          : PantryPlace.fridge,
    _ => PantryPlace.cupboard,
  };
}

/// The last day an item with shopping key [key], kept in [place] from
/// [from], is good on: [from] plus the storage table's days (D-048, the
/// lower end). Null in the freezer, and for food that keeps.
Day? keepsUntil(
  String key,
  PantryPlace place,
  Day from, {
  String? unit,
  String name = '',
}) {
  if (place == PantryPlace.freezer) return null;
  final life = shelfLifeFor(key, unitKeys: [unit], name: name);
  return life == null ? null : from.add(life.days);
}

/// A share left in words, to the nearest quarter: "¾", "½", "¼", or "a
/// little"; null when it's (nearly) all there.
String? roughShare(double left) {
  if (left >= 0.875) return null;
  if (left >= 0.625) return '¾';
  if (left >= 0.375) return '½';
  if (left >= 0.125) return '¼';
  return 'a little';
}

/// What's left of [item], for its row: "2 lb", "6", "1½", "about ½ of 1
/// gal", "about ½ left", or "" when all of an unknown amount is there.
String leftText(PantryItem item) {
  final q = item.quantity;
  final share = roughShare(item.left);
  if (q == null) {
    return switch (share) {
      null => '',
      'a little' => 'a little left',
      final s => 'about $s left',
    };
  }
  final whole = formatAmount(quantity: q, unitKey: item.unit);
  if (share == null) return whole;
  final unit = unitByKey(item.unit);
  if (unit == null || unit.dimension == Dimension.count) {
    // Counts: what's left, to the nearest quarter ("6", "½").
    final n = (q * item.left * 4).round() / 4;
    if (n > 0) return formatAmount(quantity: n, unitKey: item.unit);
  }
  return share == 'a little' ? 'a little of $whole' : 'about $share of $whole';
}
