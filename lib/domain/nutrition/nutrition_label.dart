/// Reading a Nutrition Facts label from a photo's text (1u, D-200): the
/// serving, the servings in the package, and the four numbers the app
/// keeps (calories, protein, fat, carbs). What's read is only filled into
/// a food's page; the owner checks it there before saving (as D-004).
library;

import 'dart:math' as math;

import '../receipts/receipt_ocr.dart';
import '../receipts/receipt_rows.dart';
import 'own_food.dart';

/// What a label says, per serving. Any part may be missing (not read).
class NutritionLabel {
  const NutritionLabel({
    this.serving,
    this.servings,
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
  });

  /// The serving as printed, tidied ("1/2 cup (130 g)").
  final FoodAmount? serving;

  /// Servings per container ("about 3.5" is 3.5).
  final double? servings;

  final double? kcal, protein, fat, carbs;

  /// Nothing a food's page could use was read.
  bool get isEmpty =>
      serving == null &&
      kcal == null &&
      protein == null &&
      fat == null &&
      carbs == null;

  /// The package holds more than one serving: the page offers both.
  bool get hasPackage => servings != null && servings! > 1 && serving != null;

  /// What wasn't read, in the page's words ("fat", "serving size").
  List<String> get missing => [
    if (serving == null) 'serving size',
    if (kcal == null) 'calories',
    if (protein == null) 'protein',
    if (fat == null) 'fat',
    if (carbs == null) 'carbs',
  ];

  /// The whole package as an amount: "1 can (455 g)" when the serving has
  /// a weight; [word] is what the package is called ("can", "jar").
  FoodAmount? package(String word) {
    final s = serving, n = servings;
    if (s == null || n == null) return null;
    final g = s.grams ?? _gramsWhenWeighed(s);
    return FoodAmount(
      1,
      unit: word,
      grams: g == null ? null : (g * n).roundToDouble(),
    );
  }

  /// [v] for the whole package (null stays null); [kcal] rounds to whole
  /// calories.
  double? whole(double? v, {bool kcal = false}) => v == null || servings == null
      ? v
      : roundNutrient(v * servings!, kcal: kcal);
}

/// A serving given as a weight ("28 g"): its grams.
double? _gramsWhenWeighed(FoodAmount s) => switch (s.unit) {
  'g' => s.quantity,
  'kg' => s.quantity * 1000,
  'oz' => s.quantity * 28.3495,
  _ => null,
};

/// Calories to whole numbers, grams to one decimal.
double roundNutrient(double v, {bool kcal = false}) =>
    kcal ? v.roundToDouble() : (v * 10).roundToDouble() / 10;

/// The word for the package, from the food's name ("Canned potatoes" is a
/// can); "package" when it doesn't say. Always a units.dart count key.
String packageWord(String name) {
  final n = name.toLowerCase();
  for (final (pattern, word) in _packageWords) {
    if (pattern.hasMatch(n)) return word;
  }
  return 'package';
}

final _packageWords = [
  (RegExp(r'\b(can|cans|canned|tin|tinned)\b'), 'can'),
  (RegExp(r'\b(jar|jarred)\b'), 'jar'),
  (RegExp(r'\b(bottle|bottled)\b'), 'bottle'),
  (RegExp(r'\b(box|boxed)\b'), 'box'),
  (RegExp(r'\b(bag|bagged)\b'), 'bag'),
];

/// Reads one photo of a label.
NutritionLabel readNutritionLabelPage(OcrPage page) =>
    readNutritionLabel([for (final r in rowsOf(page)) r.text]);

/// Reads a label's rows, top to bottom. The first of each thing in reading
/// order is taken: on a label with a "per serving" and a "per container"
/// column that's the serving's, and the old labels' footnote table ("Total
/// Fat Less than 65g") comes after the real numbers.
NutritionLabel readNutritionLabel(List<String> rows) {
  // Rows joined, so a number on the row below its name still counts
  // ("Calories" in big type with "60" read as a line of its own).
  final text = rows.map(_tidy).join(' \n ');

  final kcal = _calories(text);
  var protein = _grams(text, _protein);
  var fat = _grams(text, _totalFat) ?? _grams(text, _fat);
  var carbs = _grams(text, _carbs);
  (protein, fat, carbs) = _fixNines(kcal, protein, fat, carbs);

  return NutritionLabel(
    serving: _serving(text),
    servings: _servings(text),
    kcal: kcal,
    protein: protein?.value,
    fat: fat?.value,
    carbs: carbs?.value,
  );
}

/// Lower case, with what recognition gets wrong on labels put right:
/// "Og" for "0g", "2,5 g" for "2.5 g", "less than 1g" for half a gram.
String _tidy(String row) {
  var t = row.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  t = t.replaceAllMapped(RegExp(r'(?<![a-z\d.])[o](?=\s?m?g\b)'), (_) => '0');
  t = t.replaceAllMapped(RegExp(r'(\d),(\d{3})\b'), (m) => '${m[1]}${m[2]}');
  t = t.replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}');
  t = t.replaceAll(RegExp(r'(less than|<)\s?1\s?g\b'), '0.5g');
  return t;
}

const _num = r'(\d+(?:\.\d+)?)';

/// A pattern with a number between [before] and [after].
RegExp _withNumber(String before, [String after = '']) =>
    RegExp(before + _num + after);

/// "Calories 60", "Calories\n60", "Amount per serving Calories 60"; not
/// "Calories from Fat 0" or the footnote's "2,000 calories a day".
double? _calories(String text) {
  final m = _withNumber(
    r'\bcalories\b(?!\s*from)(?:\s*per\s*serving)?[\s:|]*',
    r'\b(?![ \t]*%)',
  ).firstMatch(text);
  if (m != null) return double.parse(m[1]!);
  final kcal = _withNumber('', r'\s*kcal\b').firstMatch(text);
  return kcal == null ? null : double.parse(kcal[1]!);
}

/// A number of grams read, and whether "g" was seen after it.
typedef _Read = ({double value, bool unit});

final _protein = _withNumber(r'\bprotein\b[^\d]{0,12}?', r'\s*(m?g)?');
final _totalFat = _withNumber(r'\btotal\s*fat\b[^\d]{0,12}?', r'\s*(m?g)?');
final _fat = _withNumber(
  r'(?<!(from|saturated|sat\.|trans|unsaturated|poly|mono)\s?)\bfat\b'
      r'[^\d]{0,12}?',
  r'\s*(m?g)?',
);
final _carbs = _withNumber(
  r'\b(?:total\s*)?carb(?:ohydrates?|s)?\b\.?[^\d]{0,12}?',
  r'\s*(m?g)?',
);

/// The first match of [pattern] in grams (not milligrams, not a percent).
_Read? _grams(String text, RegExp pattern) {
  for (final m in pattern.allMatches(text)) {
    final unit = m[m.groupCount];
    if (unit == 'mg') continue;
    final after = text.substring(m.end);
    if (unit == null && RegExp(r'^[ \t]*%').hasMatch(after)) continue;
    return (value: double.parse(m[m.groupCount - 1]!), unit: unit == 'g');
  }
  return null;
}

/// "2g" is sometimes read as "29". When the grams don't come near the
/// calories and dropping a "9" read without its "g" makes them, it was one.
(_Read?, _Read?, _Read?) _fixNines(
  double? kcal,
  _Read? protein,
  _Read? fat,
  _Read? carbs,
) {
  if (kcal == null || protein == null || fat == null || carbs == null) {
    return (protein, fat, carbs);
  }
  double energy(double p, double f, double c) => 4 * p + 9 * f + 4 * c;
  double off(double e) => (e - kcal).abs();
  final now = energy(protein.value, fat.value, carbs.value);
  if (off(now) <= math.max(40, kcal * 0.4)) return (protein, fat, carbs);

  _Read? fixed(_Read r) {
    final v = r.value;
    if (r.unit || v < 19 || v != v.roundToDouble() || v % 10 != 9) return null;
    return (value: (v - 9) / 10, unit: false);
  }

  var best = (protein, fat, carbs);
  var bestOff = off(now);
  for (final i in [0, 1, 2]) {
    final reads = [protein, fat, carbs];
    final f = fixed(reads[i]);
    if (f == null) continue;
    reads[i] = f;
    final o = off(energy(reads[0].value, reads[1].value, reads[2].value));
    if (o < bestOff) {
      best = (reads[0], reads[1], reads[2]);
      bestOff = o;
    }
  }
  return bestOff <= math.max(40, kcal * 0.25) ? best : (protein, fat, carbs);
}

/// "Serving size 1/2 cup (130g)", "Serv. size: 1 can", "Serving Size\n2/3
/// cup (55g)": up to the end of its row (or the next row's when its own is
/// empty), tidied to what `parseFoodAmount` reads.
FoodAmount? _serving(String text) {
  final m = RegExp(
    r'\bserv(?:ing)?s?\.?\s*size\b\s*:?\s*([^\n]*)(?:\n([^\n]*))?',
  ).firstMatch(text);
  if (m == null) return null;
  var s = m[1]!.trim();
  if (!RegExp(r'\d|[½⅓⅔¼¾]').hasMatch(s)) s = (m[2] ?? '').trim();
  // Linear labels go on: "1/2 cup (130g), servings: about 3.5, …".
  s = s.split(RegExp(r',\s|;|\bservings?\b|\bamount\b|\bcalories\b')).first;
  s = s.replaceAll(RegExp(r'^(about|approx\.?|abt\.?)\s+'), '');
  // In brackets, only the grams: "(130g/4.6oz)" → "(130 g)", "(240ml)" goes.
  s = s.replaceAllMapped(RegExp(r'\(([^)]*)\)?'), (p) {
    final g = _withNumber('', r'\s*g\b').firstMatch(p[1]!);
    if (g != null) return '(${g[1]} g)';
    final oz = _withNumber('', r'\s*oz\b').firstMatch(p[1]!);
    return oz == null ? '' : '(${oz[1]} oz)';
  });
  s = s.replaceAll(RegExp(r'[^\w\s/().½⅓⅔¼¾⅛]'), ' ').trim();
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;
  final amount = parseFoodAmount(s);
  if (amount == null || amount.quantity <= 0) return null;
  return amount;
}

/// "about 3.5 servings per container", "Servings Per Container: 3.5",
/// "Servings: about 3.5", "1 serving per container".
double? _servings(String text) {
  final patterns = [
    _withNumber('', r'\s*servings?\s*per\s*(?:container|package|can|pack)\b'),
    _withNumber(
      r'\bservings?\s*per\s*(?:container|package|can|pack)\b\s*:?\s*'
      r'(?:about|approx\.?|abt\.?)?\s*',
    ),
    _withNumber(r'\bservings\s*:\s*(?:about|approx\.?|abt\.?)?\s*'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(text);
    if (m == null) continue;
    final v = double.parse(m[1]!);
    if (v > 0 && v < 200) return v;
  }
  return null;
}
