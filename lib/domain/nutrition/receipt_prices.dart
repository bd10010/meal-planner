/// What food costs, from what people paid for it (D-410): the owner's own
/// receipts first, then the middle of other people's, then the price the
/// food table is built in with (D-081). Rough on purpose: stores, brands
/// and sizes differ, and a near price beats a national average.
library;

import 'dart:math' as math;

import '../ingredients/units.dart';
import '../planner/day.dart';
import '../receipts/receipt_parser.dart' show receiptStores;
import 'food.dart';
import 'food_match.dart';
import 'grams.dart';

/// One food line of a scanned receipt.
class PaidLine {
  const PaidLine({
    required this.name,
    required this.cents,
    required this.day,
    this.quantity,
    this.unit,
    this.store,
  });

  final String name;

  /// What the whole line cost, savings taken off.
  final int cents;
  final Day day;

  /// How much was bought, in [unit] (a units.dart key; null: a count).
  /// Null: the receipt didn't say.
  final double? quantity;
  final String? unit;
  final String? store;
}

/// Where a price that isn't the built-in one comes from.
enum PriceSource { yours, others }

/// A food's price now, as bought.
class PriceNow {
  const PriceNow(this.centsPerKg, this.source);

  final double centsPerKg;
  final PriceSource source;

  @override
  bool operator ==(Object other) =>
      other is PriceNow &&
      other.centsPerKg == centsPerKg &&
      other.source == source;

  @override
  int get hashCode => Object.hash(centsPerKg, source);

  @override
  String toString() => 'PriceNow($centsPerKg, ${source.name})';
}

/// What other people paid for a food: the middle of their prices, and how
/// many of them there are.
typedef OthersPrice = ({double centsPerKg, int people});

/// One of the owner's prices as it goes to the server: no name, no day, no
/// receipt.
class SharedPrice {
  const SharedPrice({
    required this.food,
    required this.store,
    required this.month,
    required this.centsPerKg,
  });

  /// A food table id ("almonds").
  final String food;

  /// One of [receiptStores]' names; empty for any other: a store's name
  /// somebody typed could say where they live.
  final String store;

  /// The first day of the month it was bought in.
  final Day month;
  final double centsPerKg;

  Map<String, Object?> toJson() => {
    'food': food,
    'store': store,
    'month': month.iso,
    'cents': double.parse(centsPerKg.toStringAsFixed(1)),
  };
}

/// The owner's receipts count for a year, and the newest this many
/// purchases of a food.
const ownPriceDays = 365;
const ownPricePurchases = 5;

/// Prices shared with others are from this month and the five before it.
const sharedPriceMonths = 6;

/// How far from the built-in price one from a receipt may be, as a factor
/// either way. Past that the line was misread, or it's another size.
///
/// With a weight or a volume on it, or a count of things sold one by one
/// ("3 @ 1.29"):
const _amountKnown = 4.0;

/// One of something sold one by one. It may be a bag of them ("ONIONS
/// 3.99"), but a single pepper costs well over the built-in average, which
/// counts bags (D-060).
const _onePiece = 3.0;

/// A package of a size the receipt doesn't say.
const _sizeGuessed = 2.0;

/// Never shared: what somebody drinks is their own business.
const neverSharedFoods = {
  'red wine',
  'white wine',
  'beer',
  'light beer',
  'hard cider',
  'liquor',
};

/// What [line] says its food costs per kilogram as bought; null when it
/// names no food of the table's, or nothing sensible comes out.
({Food food, double centsPerKg})? paidPrice(PaidLine line) {
  if (line.cents <= 0) return null;
  final food = matchTableFood(line.name, unitKey: line.unit);
  if (food == null || food.centsPerKg <= 0) return null;
  final q = line.quantity;
  final unit = unitByKey(line.unit);
  // The grams it may be, each with how far off its price may be.
  final ways = <(double?, double)>[
    if (q != null && unit != null)
      (
        _bought(food, gramsEaten(food, q, unit: line.unit)),
        unit.dimension == Dimension.count ? _sizeGuessed : _amountKnown,
      )
    else ...[
      // "2 pasta" is two packages, "12 eggs" twelve eggs: whichever comes
      // nearer the built-in price.
      if (food.packageGrams case final pack?) (pack * (q ?? 1), _sizeGuessed),
      if (q != null || food.buyEach)
        (
          _bought(food, gramsEaten(food, q ?? 1, name: line.name)),
          !food.buyEach
              ? _sizeGuessed
              : (q ?? 1) > 1
              ? _amountKnown
              : _onePiece,
        ),
    ],
  ];
  double? best;
  var bestOff = double.infinity;
  for (final (grams, limit) in ways) {
    if (grams == null || grams <= 0) continue;
    final perKg = line.cents / grams * 1000;
    final off = math.log(perKg / food.centsPerKg).abs();
    if (off <= math.log(limit) + 1e-9 && off < bestOff) {
      (best, bestOff) = (perKg, off);
    }
  }
  return best == null ? null : (food: food, centsPerKg: best);
}

double? _bought(Food food, double? eaten) =>
    eaten == null ? null : eaten / food.trim;

/// The middle of [values] (of an even number, halfway between the two in
/// the middle), so one odd price doesn't move it far.
double middleOf(Iterable<double> values) {
  final v = [...values]..sort();
  final half = v.length ~/ 2;
  return v.length.isOdd ? v[half] : (v[half - 1] + v[half]) / 2;
}

/// What the owner pays, by food id: the middle of the newest purchases.
Map<String, double> ownPrices(Iterable<PaidLine> lines, {required Day today}) {
  final since = today.add(-ownPriceDays);
  final newest = [
    for (final l in lines)
      if (!l.day.isBefore(since)) l,
  ]..sort((a, b) => b.day.compareTo(a.day));
  final paid = <String, List<double>>{};
  for (final l in newest) {
    final p = paidPrice(l);
    if (p == null) continue;
    final of = paid.putIfAbsent(p.food.id, () => []);
    if (of.length < ownPricePurchases) of.add(p.centsPerKg);
  }
  return {for (final e in paid.entries) e.key: middleOf(e.value)};
}

/// The built-in price of [food] moved towards what [others] paid: all the
/// more, the more of them there are. The built-in one counts as two
/// people, or as one when it's a guess (D-081). Null when theirs is too
/// far off to believe.
double? towardsOthers(Food food, OthersPrice others) {
  if (others.people < 1 || others.centsPerKg <= 0) return null;
  final off = math.log(others.centsPerKg / food.centsPerKg).abs();
  if (off > math.log(_amountKnown)) return null;
  final own = food.priceIsEstimate ? 1 : 2;
  return (food.centsPerKg * own + others.centsPerKg * others.people) /
      (own + others.people);
}

/// Every food whose price isn't the built-in one now, by id.
Map<String, PriceNow> pricesNow(
  Iterable<PaidLine> lines, {
  Map<String, OthersPrice> others = const {},
  required Day today,
}) {
  final out = <String, PriceNow>{};
  for (final e in others.entries) {
    final food = builtInFood(e.key);
    final cents = food == null ? null : towardsOthers(food, e.value);
    if (cents != null) out[e.key] = PriceNow(cents, PriceSource.others);
  }
  for (final e in ownPrices(lines, today: today).entries) {
    out[e.key] = PriceNow(e.value, PriceSource.yours);
  }
  return out;
}

/// What the owner's receipts say, as it's shared: one price for each food,
/// store and month, in a fixed order.
List<SharedPrice> pricesToShare(
  Iterable<PaidLine> lines, {
  required Day today,
}) {
  final paid = <(String, String, Day), List<double>>{};
  for (final l in lines) {
    final months = (today.year - l.day.year) * 12 + today.month - l.day.month;
    if (months < 0 || months >= sharedPriceMonths) continue;
    final p = paidPrice(l);
    if (p == null || neverSharedFoods.contains(p.food.id)) continue;
    final store = receiptStores.containsKey(l.store) ? l.store! : '';
    final month = Day(l.day.year, l.day.month, 1);
    paid.putIfAbsent((p.food.id, store, month), () => []).add(p.centsPerKg);
  }
  final keys = paid.keys.toList()
    ..sort((a, b) {
      final food = a.$1.compareTo(b.$1);
      if (food != 0) return food;
      final store = a.$2.compareTo(b.$2);
      return store != 0 ? store : a.$3.compareTo(b.$3);
    });
  return [
    for (final k in keys)
      SharedPrice(
        food: k.$1,
        store: k.$2,
        month: k.$3,
        centsPerKg: middleOf(paid[k]!),
      ),
  ];
}
