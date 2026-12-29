/// What cooking takes from the pantry, and what the pantry still has for
/// a shopping list (2a, D-065). Pure Dart.
library;

import '../ingredients/units.dart';
import '../nutrition/food_match.dart';
import '../nutrition/grams.dart';
import '../shopping/shopping_key.dart';
import '../shopping/shopping_list.dart';
import 'pantry.dart';

/// An amount of something: [quantity] of [unit] (a units.dart key; null:
/// a plain count) of what's called [name].
class Portion {
  const Portion(this.quantity, this.unit, this.name);
  final double quantity;
  final String? unit;
  final String name;

  @override
  String toString() => 'Portion($quantity ${unit ?? ''} $name)';
}

/// [a] and [b] in one measure they share, as (a, b): the same unit; the
/// same dimension (weight or volume, converted); else the grams of the
/// same food in 1h's table (`measure`, D-082), so "1 gallon milk" and "1
/// cup milk", or "2 lb chicken thighs" and "4 chicken thighs", compare.
/// Null when they can't be compared.
(double, double)? inCommon(Portion a, Portion b) {
  if (a.unit == b.unit) return (a.quantity, b.quantity);
  final ua = unitByKey(a.unit), ub = unitByKey(b.unit);
  if (ua != null && ub != null) {
    final c = convert(a.quantity, ua, ub);
    if (c != null) return (c, b.quantity);
  }
  final ma = measure(name: a.name, quantity: a.quantity, unit: a.unit);
  final mb = measure(name: b.name, quantity: b.quantity, unit: b.unit);
  if (ma == null || mb == null || ma.food.id != mb.food.id) return null;
  if (ma.grams <= 0 || mb.grams <= 0) return null;
  return (ma.grams, mb.grams);
}

/// Whether [item] is what an ingredient called [name] means: the same
/// shopping key, or the same food in 1h's table.
bool sameFood(PantryItem item, String name, {String? unit}) {
  if (shoppingKeys(name).contains(item.key)) return true;
  final food = matchFood(name, unitKey: unit);
  if (food == null) return false;
  return matchFood(item.name, unitKey: item.unit)?.id == food.id;
}

/// [items] in the order they're used up: the soonest date first (no date
/// last), then the oldest, then by id (stable).
List<PantryItem> useOrder(Iterable<PantryItem> items) =>
    items.toList()..sort((a, b) {
      final ea = a.expiresOn, eb = b.expiresOn;
      if (ea != eb) {
        if (ea == null) return 1;
        if (eb == null) return -1;
        final c = ea.compareTo(eb);
        if (c != 0) return c;
      }
      final c = a.addedOn.compareTo(b.addedOn);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

/// What one use takes from one item: [taken] is a share of the item as
/// added (what `left` goes down by). [finished]: it used the item up, so
/// [taken] is all that was left.
class PantryTake {
  const PantryTake(this.itemId, this.taken, {this.finished = false});
  final String itemId;
  final double taken;
  final bool finished;

  @override
  String toString() =>
      'PantryTake($itemId, ${taken.toStringAsFixed(3)}'
      '${finished ? ', finished' : ''})';
}

/// The amount cooking [s] uses: the middle of a range, scaled (as the
/// estimator counts it, D-082). Null without an amount.
double? _cooked(ShoppingSource s) {
  final q = s.quantity;
  if (q == null) return null;
  return (q + (s.quantityMax ?? q)) / 2 * s.factor;
}

/// What cooking [lines] (one meal's ingredient lines, scaled) takes from
/// [items] (D-065): for each line that isn't optional, the items that are
/// the same food, in [useOrder], as much as each has, until the line has
/// what it needs. An item without an amount, or whose amount can't be
/// compared with the line's, gives nothing (it stays until the owner
/// swipes it away). One take per item touched.
List<PantryTake> takesFor(
  Iterable<ShoppingSource> lines,
  Iterable<PantryItem> items,
) {
  final pool = _Pool(items);
  for (final line in lines.map(unitFromName)) {
    if (line.optional) continue;
    final q = _cooked(line);
    if (q == null || q <= 0) continue;
    pool.use(
      Portion(q, line.unit, line.name),
      (i) => sameFood(i, line.name, unit: line.unit),
    );
  }
  return pool.takes;
}

/// How much of a shopping list's line the pantry has.
enum CoverKind {
  /// Nothing, or nothing that keeps until it's needed.
  none,

  /// Some, not enough: it stays on the list ("You have 1 cup").
  part,

  /// All of it: "You probably have".
  full,
}

/// What the pantry has for one line of the shopping list: how much, and
/// the [items] it comes from (as they are now).
class PantryCover {
  const PantryCover(this.kind, this.items);
  final CoverKind kind;
  final List<PantryItem> items;

  static const nothing = PantryCover(CoverKind.none, []);
}

/// For each of [lines] (a shopping list), what [items] (the pantry now)
/// have of it, by the line's key (D-065).
///
/// [before] are the meals that will be cooked before the list's shopping
/// day: they use the pantry first, so what they need isn't counted. Meals
/// already made ([ShoppingSource.made]) took their food when they were
/// marked, so they count for nothing either way. An
/// item counts for a meal only if it's still good on that meal's day. An
/// item with no amount covers whatever's needed, and a line with no amount
/// ("salt") is covered by any item; so is a line whose amount can't be
/// compared with the item's ("You probably have" says so). Items are
/// shared between lines in list order.
///
/// [uses]: whether a source's meal may use an item. A plan checks only its
/// own pantry (D-279), and [items] may hold the food of several.
Map<String, PantryCover> pantryCover(
  Iterable<ShoppingLine> lines,
  Iterable<PantryItem> items, {
  Iterable<ShoppingSource> before = const [],
  bool Function(ShoppingSource source, PantryItem item)? uses,
}) {
  bool may(ShoppingSource s, PantryItem i) => uses == null || uses(s, i);
  final pool = _Pool(items);
  for (final s in before.map(unitFromName)) {
    if (s.optional || s.made) continue;
    final q = s.scaled;
    if (q == null || q <= 0) continue;
    pool.use(
      Portion(q, s.unit, s.name),
      (i) => may(s, i) && i.goodOn(s.day) && sameFood(i, s.name, unit: s.unit),
    );
  }
  pool.reset();
  final out = <String, PantryCover>{};
  for (final line in lines) {
    var met = 0, partly = 0;
    final used = <String>{};
    final sources = [
      for (final s in line.sources)
        if (!s.made) unitFromName(s),
    ];
    for (final s in sources) {
      bool fits(PantryItem i) =>
          may(s, i) &&
          i.goodOn(s.day) &&
          (i.key == line.key || sameFood(i, s.name, unit: s.unit));
      final q = s.scaled;
      if (q == null || q <= 0) {
        final any = pool.firstFitting(fits);
        if (any != null) {
          met++;
          used.add(any.id);
        }
        continue;
      }
      final r = pool.use(Portion(q, s.unit, s.name), fits, covering: true);
      used.addAll(r.from);
      if (r.share >= 1 - 1e-9) {
        met++;
      } else if (r.share > 0) {
        partly++;
      }
    }
    final kind = sources.isNotEmpty && met == sources.length
        ? CoverKind.full
        : (met + partly > 0 ? CoverKind.part : CoverKind.none);
    out[line.key] = PantryCover(kind, [
      for (final i in pool.items)
        if (used.contains(i.id)) i,
    ]);
  }
  return out;
}

/// The pantry while working out uses: what's left of each item.
class _Pool {
  _Pool(Iterable<PantryItem> items)
    : items = useOrder(items.where((i) => i.left >= usedUpBelow)) {
    for (final i in this.items) {
      _left[i.id] = i.left;
      _before[i.id] = i.left;
    }
  }

  final List<PantryItem> items;
  final _left = <String, double>{};
  final _before = <String, double>{};

  /// Starts counting takes from here ([before] in [pantryCover]).
  void reset() {
    for (final i in items) {
      _before[i.id] = _left[i.id]!;
    }
  }

  PantryItem? firstFitting(bool Function(PantryItem) fits) {
    for (final i in items) {
      if (_left[i.id]! >= usedUpBelow && fits(i)) return i;
    }
    return null;
  }

  /// Takes [need] from the items that [fits], in order. Returns the share
  /// of [need] met and the items it came from. With [covering], an item
  /// with no amount, or one that can't be compared, meets all of it
  /// without being used up ("you probably have"); otherwise such items
  /// give nothing.
  ({double share, List<String> from}) use(
    Portion need,
    bool Function(PantryItem) fits, {
    bool covering = false,
  }) {
    var share = 0.0;
    final from = <String>[];
    for (final i in items) {
      if (share >= 1 - 1e-9) break;
      final left = _left[i.id]!;
      if (left < usedUpBelow || !fits(i)) continue;
      final q = i.quantity;
      final common = q == null
          ? null
          : inCommon(Portion(q, i.unit, i.name), need);
      if (common == null) {
        if (covering) {
          from.add(i.id);
          share = 1;
        }
        continue;
      }
      final (whole, needed) = common;
      if (whole <= 0 || needed <= 0) continue;
      final take = (whole * left).clamp(0, needed * (1 - share)).toDouble();
      if (take <= 0) continue;
      _left[i.id] = left - take / whole;
      share += take / needed;
      from.add(i.id);
    }
    return (share: share, from: from);
  }

  /// What was taken from each item since [reset] (or the start).
  List<PantryTake> get takes => [
    for (final i in items)
      if (_left[i.id]! < _before[i.id]! - 1e-9)
        _left[i.id]! < usedUpBelow
            ? PantryTake(i.id, _before[i.id]!, finished: true)
            : PantryTake(i.id, _before[i.id]! - _left[i.id]!),
  ];
}

/// Count units a recipe measures with but a shop doesn't sell by.
const _recipeCounts = {
  'pinch',
  'dash',
  'clove',
  'slice',
  'sprig',
  'handful',
  'piece',
  'stalk',
  'sheet',
};

/// What to put in the pantry for a shopping line's [amounts] when it's
/// bought from the list (D-065): the amount when there's one and it's how
/// food is sold (a weight, a number, cans, bunches), else null ("some").
/// A recipe's spoons, cups or slices aren't what came home: "⅔ tbsp" of
/// ginger was a root, "1 slice" of bread a loaf.
Amount? boughtAmount(List<Amount> amounts) {
  if (amounts.length != 1) return null;
  final a = amounts.single;
  if (a.unitKey == null) return a;
  final unit = unitByKey(a.unitKey);
  return switch (unit?.dimension) {
    Dimension.mass => a,
    Dimension.count when !_recipeCounts.contains(unit!.key) => a,
    _ => null,
  };
}
