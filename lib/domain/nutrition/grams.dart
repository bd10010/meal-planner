/// From an ingredient line's amount to the grams of its food that are
/// eaten (D-082): weights as bought less the [Food.trim], volumes through
/// the food's grams per cup, counts through its units, sizes and the
/// weight of one.
library;

import 'dart:math' as math;

import '../ingredients/units.dart';
import 'food.dart';
import 'food_match.dart';

/// One ingredient line as the estimator reads it: its food, the grams of
/// it used, and the part of those that's eaten.
class Measured {
  const Measured(this.food, this.grams, {this.eaten = 1});
  final Food food;

  /// Used, and paid for.
  final double grams;

  /// The part of [grams] that's eaten: 1, except for oil to fry in or flour
  /// to dredge in, most of which stays in the pan ([fryingShare]).
  final double eaten;

  double get kcal => food.kcal * grams * eaten / 100;
  double get protein => food.protein * grams * eaten / 100;
  double get fat => food.fat * grams * eaten / 100;
  double get carbs => food.carbs * grams * eaten / 100;

  /// Only what's used: 2 tbsp of a jar costs 2 tbsp's worth (D-080). Oil
  /// to fry in is used up, so all of it.
  double get cents => food.centsFor(grams);
}

/// The part of oil to fry in, or flour to dredge in, that's counted as
/// eaten ...
const fryingShare = 0.25;

/// ... and at most this many grams of it per line: deep frying takes
/// quarts of oil, but the food soaks up no more than a few spoonfuls.
const fryingMaxGrams = 60.0;

/// A plain count that comes to more than this is a weight the ingredient
/// parser didn't read ("350 g/12 oz chicken thigh" as 350 thighs, 38 kg):
/// the line isn't counted rather than counted wildly wrong.
const implausibleCountGrams = 5000.0;

/// A line whose name or note says it's for frying or dredging ("½ cup
/// olive oil for frying", "flour, for dredging").
final _forFrying = RegExp(
  r'\b(for (the )?((deep|shallow|pan)[- ]?)?fry(ing)?|frying oil|'
  r'for (dredging|dusting|greasing|brushing|the pan)|'
  r'to (fry|dredge|dust|grease))\b',
  caseSensitive: false,
);

/// What an ingredient line comes to: [quantity] of [unit] (a units.dart
/// key, or null for a plain count) of [name], with its [note]. Null when no
/// food matches the name, or nothing says how many grams that is: the line
/// isn't counted.
Measured? measure({
  required String name,
  required double quantity,
  String? unit,
  String? note,
}) {
  var (n, u, extra) = (name, unit, note);
  if (u == null) {
    final split = splitUnitFromName(name);
    if (split != null) {
      n = split.name;
      u = split.unit;
      extra = [?split.size, ?note].join(', ');
    }
  }
  final food = matchFood(n, unitKey: u);
  if (food == null) return null;
  final grams = gramsEaten(food, quantity, unit: u, name: n, note: extra);
  if (grams == null) return null;
  if (u == null && grams > implausibleCountGrams) return null;
  if (_forFrying.hasMatch('$name ${note ?? ''}') && grams > 0) {
    final eaten = math.min(grams * fryingShare, fryingMaxGrams);
    return Measured(food, grams, eaten: eaten / grams);
  }
  return Measured(food, grams);
}

/// A package size or a unit the ingredient parser left at the start of a
/// name, taken out: "15-ounce can black beans" (from "1 15-ounce can black
/// beans") → can, "15-ounce", "black beans"; "large bunch fresh thyme" →
/// bunch, "fresh thyme" (the size was the bunch's). Like the shopping
/// list's `unitFromName`. Null when there's neither.
({String name, String? unit, String? size})? splitUnitFromName(String name) {
  var rest = name.trim();
  String? size;
  final weight = _sizeAtStart.firstMatch(rest);
  if (weight != null) {
    size = weight[0]!.trim();
    rest = rest.substring(weight.end).trim();
  }
  final words = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  var i = 0;
  while (i < words.length && _sizeWords.contains(words[i].toLowerCase())) {
    i++;
  }
  String? unit;
  // One letter is too risky: "t" alone means teaspoon.
  if (i < words.length && words[i].length >= 2) {
    final found = unitFromWord(words[i].replaceAll(RegExp(r',$'), ''));
    var after = i + 1;
    if (after < words.length && words[after].toLowerCase() == 'of') after++;
    if (found != null && after < words.length) {
      unit = found.key;
      rest = words.sublist(after).join(' ');
    }
  }
  if (unit == null && size == null) return null;
  return (name: rest, unit: unit, size: size);
}

/// "15-ounce", "14.5 oz", "28-oz." at the start of a name.
final _sizeAtStart = RegExp(
  r'^\d+(?:[.,]\d+)?\s*-?\s*'
  r'(?:fl\.?\s*oz|ounces?|oz|pounds?|lbs?|grams?|g|kg|ml|lit(?:er|re)s?|l)'
  r'\.?(?=\s|$)',
  caseSensitive: false,
);

/// Sizes written between a number and its unit ("1 large bunch").
const _sizeWords = {
  'big',
  'extra',
  'extra-large',
  'jumbo',
  'large',
  'medium',
  'small',
};

const _cupMl = 236.588;
const _tspMl = 4.92892;

/// Units that mean one whole item when the food has no weight for them:
/// "1 piece salmon", "2 heads lettuce".
const _itemUnits = {'piece', 'fillet', 'stalk', 'head', 'bulb'};

/// Units a food is sold in, whose size is the food's package.
const _packageUnits = {'can', 'jar', 'bag', 'box', 'bottle', 'package'};

/// The grams eaten of [food] for [quantity] of [unit] (null: a plain
/// count), by D-082's order. [name] is the ingredient's name ("ears corn"),
/// [note] its note ("14 oz", "about 1 lb total"). Null when nothing fits.
double? gramsEaten(
  Food food,
  double quantity, {
  String? unit,
  String name = '',
  String? note,
}) {
  final u = unitByKey(unit);
  return switch (u?.dimension) {
    Dimension.mass => quantity * u!.toBase! * food.trim,
    Dimension.volume => _volume(food, quantity * u!.toBase!),
    Dimension.count => _counted(food, quantity, u!, note),
    null => _plain(food, quantity, name, note),
  };
}

double? _volume(Food food, double ml) {
  final cup = food.gramsPerCup;
  return cup == null ? null : ml / _cupMl * cup;
}

/// "2 cloves", "1 can", "1 (14 oz) can", "a pinch".
double? _counted(Food food, double quantity, Unit unit, String? note) {
  switch (unit.key) {
    case 'pinch':
      return _volume(food, quantity * _tspMl / 16);
    case 'dash':
      return _volume(food, quantity * _tspMl / 8);
    case 'handful':
      return _volume(food, quantity * _cupMl / 2);
  }
  final one =
      _unitGrams(food, unit) ??
      (_packageUnits.contains(unit.key) && food.packageGrams != null
          ? food.packageGrams! * food.trim
          : null) ??
      (_itemUnits.contains(unit.key) ? food.gramsEach : null);
  final written = _weightInNote(food, note, quantity, one);
  if (written != null) return written;
  final inches = _inches(note);
  final inch = food.units['inch'];
  if (inches != null && inch != null) return quantity * inches * inch;
  if (one != null) return quantity * one;
  if (unit.key == 'sprig') return quantity * 1;
  return null;
}

/// The food's grams for [unit]: by its key, else by another word for it
/// ("packet" for a package).
double? _unitGrams(Food food, Unit unit) {
  final byKey = food.units[unit.key];
  if (byKey != null) return byKey;
  for (final alias in unit.aliases) {
    final g = food.units[alias];
    if (g != null) return g;
  }
  return null;
}

/// "2 eggs", "2 ears corn", "1 large onion", "4 chicken thighs (about 1½
/// lb)".
double? _plain(Food food, double quantity, String name, String? note) {
  final written = _weightInNote(food, note, quantity, food.gramsEach);
  if (written != null) return written;
  for (final word in matchWords(name)) {
    final g = food.units[word];
    if (g != null) return quantity * g;
  }
  final sized = _sizeGrams(food, name) ?? _sizeGrams(food, note);
  if (sized != null) return quantity * sized;
  final each = food.gramsEach;
  return each == null ? null : quantity * each;
}

/// The grams of one of [food] for a size word in [text] ("large", "extra
/// large", "small"), or null.
double? _sizeGrams(Food food, String? text) {
  if (text == null || food.sizes.isEmpty) return null;
  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r'extra[\s-]+large'), 'extralarge')
      .split(RegExp(r'[^a-z]+'));
  for (final w in words) {
    final key = switch (w) {
      'extralarge' => 'extra-large',
      'big' => 'large',
      _ => w,
    };
    final g = food.sizes[key];
    if (g != null) return g;
  }
  return null;
}

/// The grams eaten for a weight or volume written in the [note] ("14 oz",
/// "15-ounce", "about 1 1/2 lb total", "400 g"), or null when there's none.
/// The weight is as bought (less [Food.trim]). It's of one item unless the
/// note says "total", or unless [one] (the usual grams of one) is a lot
/// closer to the weight divided among the [quantity]: "4 chicken thighs
/// (about 1½ lb)" is 1½ lb in all, "2 (6 oz) salmon fillets" 12 oz.
double? _weightInNote(Food food, String? note, double quantity, double? one) {
  if (note == null) return null;
  for (final m in _amountInNote.allMatches(note)) {
    final unit = unitFromWord(m[3]!);
    if (unit == null || unit.toBase == null) continue;
    var amount = _number(m[1]!);
    if (m[2] != null) amount = (amount + _number(m[2]!)) / 2;
    final grams = unit.dimension == Dimension.mass
        ? amount * unit.toBase! * food.trim
        : _volume(food, amount * unit.toBase!);
    if (grams == null || grams <= 0) continue;
    if (_saysEach.hasMatch(note)) return grams * quantity;
    if (_saysTotal.hasMatch(note)) return grams;
    if (one == null || one <= 0 || quantity == 1) return grams * quantity;
    final asEach = math.log(grams / one).abs();
    final asTotal = math.log(grams / quantity / one).abs();
    return asEach <= asTotal ? grams * quantity : grams;
  }
  return null;
}

const _numberPattern = r'(?:\d+(?:[.,]\d+)?(?:\s+\d+/\d+)?|\d+/\d+)';

/// A number (or a range) and a unit word: "14 oz", "15-ounce", "3-4 lb",
/// "1 1/2 pounds", "13.5 fl oz". Not "plus 2 tbsp" (that's more of it).
final _amountInNote = RegExp(
  '(?<!plus\\s)(?<![\\d.,/])($_numberPattern)'
  '(?:\\s*(?:-|–|to)\\s*($_numberPattern))?'
  r'\s*-?\s*(fl\.?\s*oz|fluid\s+ounces?|[a-z]+)\.?\b',
  caseSensitive: false,
);

final _saysTotal = RegExp(
  r'\b(total|in all|combined|altogether)\b',
  caseSensitive: false,
);
final _saysEach = RegExp(r'\b(each|apiece)\b', caseSensitive: false);

/// "2-inch" or "2 inch" in a note ("1 (2-inch) piece ginger").
double? _inches(String? note) {
  if (note == null) return null;
  final m = RegExp(
    r'(\d+(?:\.\d+)?)\s*-?\s*inch',
    caseSensitive: false,
  ).firstMatch(note);
  return m == null ? null : double.parse(m[1]!);
}

double _number(String text) {
  final t = text.trim().replaceAll(',', '.');
  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)$').firstMatch(t);
  if (mixed != null) {
    return int.parse(mixed[1]!) + _fraction(mixed[2]!, mixed[3]!);
  }
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(t);
  if (frac != null) return _fraction(frac[1]!, frac[2]!);
  return double.parse(t);
}

double _fraction(String n, String d) {
  final den = int.parse(d);
  return den == 0 ? 0 : int.parse(n) / den;
}
