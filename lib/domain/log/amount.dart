/// How much of a dish the owner eats (D-260): in servings, written in the
/// single item's own words ("½ bag (227 g)", "3 medium (354 g)") or as
/// servings for a recipe ("¾ serving"), and read back from a count in the
/// item's own unit or from a weight.
library;

import '../ingredients/scaler.dart';
import '../ingredients/units.dart';
import '../nutrition/food.dart';
import '../nutrition/own_food.dart';
import 'day_log.dart';

/// One serving of a single item: [quantity] of [unit] or [word] (its own
/// food's amount, "2 slices", "1 medium"), weighing [grams] when that's
/// known.
class ServingMeasure {
  const ServingMeasure({
    required this.quantity,
    this.unit,
    this.word,
    this.grams,
    this.name = '',
  });

  /// The measure of [food]'s serving, its weight from its label ("1 bag
  /// (454 g)"), its unit ("100 g"), or else [table], the food table's food
  /// of the same name ("1 medium" banana: 118 g each). No weight when
  /// none of them tells it: a count's 100 g guess (D-104) isn't a weight.
  factory ServingMeasure.of(OwnFood food, {Food? table}) {
    final per = food.per;
    final u = unitByKey(per.unit);
    double? grams = per.grams != null && per.grams! > 0 ? per.grams : null;
    grams ??= switch (u?.dimension) {
      Dimension.mass => per.quantity * u!.toBase!,
      Dimension.volume => switch (table?.gramsPerCup) {
        final cup? => per.quantity * u!.toBase! / _cupMl * cup,
        null => null,
      },
      Dimension.count => switch (table?.units[u!.key] ?? table?.gramsEach) {
        final each? => per.quantity * each,
        null => null,
      },
      null => switch (table?.gramsEach) {
        final each? => per.quantity * each,
        null => null,
      },
    };
    return ServingMeasure(
      quantity: per.quantity,
      unit: per.unit,
      word: per.word,
      grams: grams,
      name: food.name.trim(),
    );
  }

  final double quantity;

  /// A units.dart key ("slice", "oz"), or null for a plain count.
  final String? unit;

  /// What's counted when there's no unit ("medium", "bar"), as typed.
  final String? word;

  /// The weight of one serving, or null when it isn't known.
  final double? grams;

  /// The food's name: what's counted when there's neither unit nor word.
  final String name;

  bool get weighable => grams != null && grams! > 0;

  /// What the count box counts: "slices", "oz", "medium", "Granola bar".
  String get countLabel {
    final u = unitByKey(unit);
    if (u != null) return u.plural;
    final w = word?.trim() ?? '';
    return w.isNotEmpty ? w : name;
  }

  /// [servings] counted in its own words, without the weight: "½ bag",
  /// "3 slices", "2 medium", "2 Bananas", "1 bar".
  String countText(double servings) {
    final count = countOf(servings);
    final amount = formatAmount(quantity: count, unitKey: unit);
    if (unitByKey(unit) != null) return amount;
    final w = word?.trim() ?? '';
    // Above 1 a word or name says more than one ("2 bars", "2 Bananas"),
    // but a size stays as it is ("2 medium").
    final label = w.isNotEmpty
        ? (w.contains(' ') ? w : pluralWord(w, count))
        : pluralWord(name, count);
    return [amount, label].where((p) => p.isNotEmpty).join(' ');
  }

  /// How many of [countLabel] [servings] are: 1½ servings of "2 slices" →
  /// 3.
  double countOf(double servings) => servings * quantity;

  /// The servings in [count] of [countLabel].
  double servingsOfCount(double count) => quantity <= 0 ? 0 : count / quantity;

  /// The grams [servings] weigh, or null when not known.
  double? gramsOf(double servings) => weighable ? servings * grams! : null;

  /// The servings [grams] weigh; null when the serving's weight isn't
  /// known.
  double? servingsOfGrams(double grams) =>
      weighable ? grams / this.grams! : null;
}

const _cupMl = 236.588;

/// The amounts offered as chips: ¼, ½, 1, 1½, 2 and 3 servings.
const amountChoices = [0.25, 0.5, 1.0, 1.5, 2.0, 3.0];

/// The smallest and largest amount the boxes take, in servings.
const minServings = 0.05, maxServings = 20.0;

/// [servings] in the words of [measure]: "½ bag (227 g)", "3 medium
/// (354 g)", "1 Granola bar"; with no measure (a recipe) "¾ serving".
String amountText(double servings, ServingMeasure? measure) {
  if (measure == null) return servingsText(servings);
  final parts = [measure.countText(servings)];
  final g = measure.gramsOf(servings);
  // No weight beside grams ("150 g (150 g)").
  if (g != null && measure.unit != 'g') parts.add('(${_g(g)} g)');
  return parts.where((p) => p.isNotEmpty).join(' ');
}

/// Sizes written before a food, never made plural ("2 medium").
const _sizes = {'small', 'medium', 'large', 'whole', 'jumbo', 'mini'};

/// [text] for [count] of it: its last word made plural above 1 ("Banana" →
/// "Bananas", "Kroger protein bar" → "Kroger protein bars", "peach" →
/// "peaches", "berry" → "berries"); a size, a word already ending in s,
/// or one not ending in a letter as it is.
String pluralWord(String text, double count) {
  final t = text.trim();
  if (count <= 1 + 1e-9 || t.isEmpty) return t;
  final last = t.split(' ').last.toLowerCase();
  if (_sizes.contains(last) || !RegExp(r'[a-z]$').hasMatch(last)) return t;
  if (last.endsWith('s')) return t;
  if (RegExp(r'(x|z|ch|sh)$').hasMatch(last)) return '${t}es';
  if (RegExp(r'[^aeiou]y$').hasMatch(last)) {
    return '${t.substring(0, t.length - 1)}ies';
  }
  return '${t}s';
}

String _g(double g) =>
    g >= 10 ? '${g.round()}' : formatQuantity(g, metric: true);

/// A number typed into a box ("1.5", ".75", "1,5", "½", "1 1/2",
/// "3/4"), or null when it isn't one or isn't above 0.
double? readAmount(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  const glyphs = {'¼': 0.25, '½': 0.5, '¾': 0.75, '⅓': 1 / 3, '⅔': 2 / 3};
  final m = RegExp(
    r'^(\d+(?:\.\d+)?|\.\d+)?\s*(?:([¼½¾⅓⅔])|(\d+)\s*/\s*(\d+))?$',
  ).firstMatch(t);
  if (m == null) return null;
  var v = m[1] == null ? 0.0 : double.parse(m[1]!);
  if (m[2] != null) v += glyphs[m[2]]!;
  if (m[3] != null) {
    final den = int.parse(m[4]!);
    if (den == 0) return null;
    final frac = int.parse(m[3]!) / den;
    // "3/4" alone, or "1 3/4".
    v = m[1] == null ? frac : v + frac;
  }
  if (m[1] == null && m[2] == null && m[3] == null) return null;
  return v > 0 ? v : null;
}

/// A number for a box: "1.5", "227", "0.25".
String boxText(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? '${r.round()}' : '$r';
}
