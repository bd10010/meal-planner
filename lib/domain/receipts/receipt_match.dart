/// What each line of a receipt is (2b, D-066, D-064's layers 2 and 3):
/// food for the pantry, not food ("Ignored"), or unknown ("What's this?").
library;

import '../nutrition/food.dart';
import '../nutrition/food_match.dart';
import '../shopping/aisles.dart';
import '../shopping/shopping_key.dart';
import 'receipt_parser.dart';
import 'receipt_words.dart';

enum ReceiptKind { food, notFood, unknown }

/// What the app makes of one line, before the owner's review.
class ReceiptGuess {
  const ReceiptGuess(
    this.kind, {
    this.name = '',
    this.quantity,
    this.unit,
    this.remembered = false,
  });

  final ReceiptKind kind;

  /// What the pantry will call it, lower case ("whole milk"). For a line
  /// that isn't known, the app's best reading of it, for the owner to fix.
  final String name;

  /// How much was bought, in [unit] (a units.dart key; null: a count).
  /// Null: no amount ("some").
  final double? quantity;
  final String? unit;

  /// From the owner's answer on an earlier receipt.
  final bool remembered;

  @override
  String toString() =>
      'ReceiptGuess(${kind.name}, $name'
      '${quantity != null ? ', $quantity ${unit ?? ''}' : ''}'
      '${remembered ? ', remembered' : ''})';
}

/// The owner's answer for a receipt text on an earlier receipt
/// (`receipt_aliases`, D-004). [name] null: not food.
class ReceiptAnswer {
  const ReceiptAnswer(this.name);

  final String? name;
}

/// A receipt text the way answers are remembered by: lower case, only
/// letters and digits, one space between words.
String receiptTextKey(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// An amount printed in a name: "GAL", "12CT", "16 OZ", "1/2 GAL".
typedef ReceiptSize = ({double quantity, String? unit});

/// [text] read as words (abbreviations spelled out; brands, codes, sizes
/// and selling words dropped), and the size it printed, if any.
({String name, ReceiptSize? size}) readReceiptText(String text) {
  var t =
      ' ${text.toLowerCase().replaceAll('&', ' and ').replaceAll(RegExp(r"['’]"), '')} ';
  ReceiptSize? size;
  t = t.replaceAllMapped(_size, (m) {
    size ??= _sizeOf(m);
    return ' ';
  });
  t = ' ${t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';
  for (final brand in receiptBrands) {
    t = t.replaceAll(' $brand ', ' ');
  }
  final words = <String>[];
  for (final w in t.trim().split(' ')) {
    if (w.isEmpty) continue;
    final spelled = receiptAbbreviations[w] ?? w;
    for (final s in spelled.split(' ')) {
      if (s.length < 2 ||
          RegExp(r'\d').hasMatch(s) ||
          receiptSellingWords.contains(s)) {
        continue;
      }
      words.add(s);
    }
  }
  return (name: words.join(' '), size: size);
}

/// A size in a name. A number is needed for most units ("16 OZ"), not for
/// the ones receipts print alone ("MILK GAL", "EGGS DZ").
final _size = RegExp(
  r'(?<![a-z])(?:(\d+(?:\.\d+)?|1/2|half)\s?(fl\s?oz|oz|lbs?|ct|pk|pack|dz|doz|dozen|gal|qt|pt|ltr|l|ml|kg|g)'
  r'|(gal|hg|qt|pt|dz|doz|dozen))(?![a-z])',
);

ReceiptSize _sizeOf(Match m) {
  final number = switch (m[1]) {
    null => 1.0,
    '1/2' || 'half' => 0.5,
    final n => double.parse(n),
  };
  return switch (m[2] ?? m[3]!) {
    'fl oz' || 'floz' => (quantity: number, unit: 'floz'),
    'oz' => (quantity: number, unit: 'oz'),
    'lb' || 'lbs' => (quantity: number, unit: 'lb'),
    'kg' => (quantity: number, unit: 'kg'),
    'g' => (quantity: number, unit: 'g'),
    'gal' => (quantity: number, unit: 'gallon'),
    'hg' => (quantity: 0.5, unit: 'gallon'),
    'qt' => (quantity: number, unit: 'quart'),
    'pt' => (quantity: number, unit: 'pint'),
    'l' || 'ltr' => (quantity: number, unit: 'l'),
    'ml' => (quantity: number, unit: 'ml'),
    'dz' || 'doz' || 'dozen' => (quantity: number * 12, unit: null),
    _ => (quantity: number, unit: null), // ct, pk, pack
  };
}

/// What [item] is. [answer] is the owner's answer for the same text on an
/// earlier receipt, if any. [wanted] are the names on the shopping list
/// (what was meant to be bought), so a line matching one gets its name.
ReceiptGuess guessItem(
  ReceiptItem item, {
  ReceiptAnswer? answer,
  Iterable<String> wanted = const [],
}) {
  final (:name, :size) = readReceiptText(item.text);

  ReceiptGuess food(String name, Food? known) {
    final amount = _amount(item, size, known);
    return ReceiptGuess(
      ReceiptKind.food,
      name: name,
      quantity: amount?.quantity,
      unit: amount?.unit,
      remembered: answer != null,
    );
  }

  if (answer != null) {
    final n = answer.name;
    return n == null
        ? ReceiptGuess(ReceiptKind.notFood, name: name, remembered: true)
        : food(n, matchFood(n));
  }
  if (name.isEmpty) return const ReceiptGuess(ReceiptKind.unknown);

  final padded = ' $name ';
  if (receiptNotFood.any((w) => padded.contains(' $w '))) {
    return ReceiptGuess(ReceiptKind.notFood, name: name);
  }

  // A name on the shopping list: the longest one all of whose words are
  // in the line ("ground beef" in "ground beef chuck").
  final words = matchWords(name).toSet();
  String? listed;
  for (final w in wanted) {
    final need = matchWords(w);
    if (need.isEmpty || !need.every(words.contains)) continue;
    if (listed == null || need.length > matchWords(listed).length) listed = w;
  }
  if (listed != null) return food(listed.toLowerCase(), matchFood(listed));

  final known = matchFood(name);
  if (known != null) return food(name, known);
  final keys = shoppingKeys(name);
  if (keys.isNotEmpty && aisleFor(keys.first) != Aisle.other) {
    return food(name, null);
  }
  return ReceiptGuess(ReceiptKind.unknown, name: name);
}

/// How much was bought: the weight on the receipt, else the size in the
/// name (times the count), else the count, else one of a food bought by
/// the piece; else no amount.
ReceiptSize? _amount(ReceiptItem item, ReceiptSize? size, Food? food) {
  if (item.weight case final w? when w > 0) {
    return (quantity: w, unit: item.weightUnit);
  }
  final count = item.count ?? 1;
  if (size != null) return (quantity: size.quantity * count, unit: size.unit);
  if (count > 1) return (quantity: count, unit: null);
  if (food?.buyEach ?? false) return (quantity: 1, unit: null);
  return null;
}
