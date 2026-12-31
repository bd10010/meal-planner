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
///
/// What says which kind stays ("KROGER 2% RF MILK" → 2% milk, "BF PTTY
/// 80/20" → 80/20 beef patties). A brand the word lists don't know goes
/// when it comes first and the rest is still a food ("TYSON CHKN BRST",
/// "BARILLA SPAGHETTI"), so the same food reads the same at any store.
({String name, ReceiptSize? size}) readReceiptText(String text) {
  var t =
      ' ${foldAccents(text).toLowerCase().replaceAll('&', ' and ').replaceAll(RegExp(r"['’]"), '')} ';
  // Kroger's mark stuck to the name: "MOZZ CHEESEPC".
  t = t.replaceAll(RegExp(r'(?<=[a-z]{4})pc(?=\s*$)'), ' ');
  ReceiptSize? size;
  t = t.replaceAllMapped(_size, (m) {
    size ??= _sizeOf(m);
    return ' ';
  });
  // What says the kind: "2%", "93%", "80/20", kept as one word each.
  t = t.replaceAllMapped(_kindMark, (m) {
    if (m[1] case final pct?) return ' $_pct${pct.replaceAll('.', 'p')} ';
    return ' $_ratio${m[2]}x${m[3]} ';
  });
  t = ' ${t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()} ';
  // A zero read for an O inside a word: "P0TATOES", "0TB".
  t = t.replaceAllMapped(
    RegExp(r'(?<= )[a-z0-9]+(?= )'),
    (m) =>
        m[0]!.startsWith(_pct) ||
            m[0]!.startsWith(_ratio) ||
            !RegExp('[a-z]{2}').hasMatch(m[0]!)
        ? m[0]!
        : m[0]!.replaceAll('0', 'o'),
  );
  for (final brand in receiptBrands) {
    t = t.replaceAll(' $brand ', ' ');
  }
  for (final MapEntry(key: short, value: long) in receiptPhrases.entries) {
    t = t.replaceAll(' $short ', ' $long ');
  }

  final raw = t.trim().split(' ').where((w) => w.isNotEmpty).toList();
  var words = <String>[];
  for (var i = 0; i < raw.length; i++) {
    final w = raw[i];
    if (_kindWord(w) case final kind?) {
      words.add(kind);
      continue;
    }
    final spelled = receiptAbbreviations[w] ?? w;
    // A word split in two: "HORSERAD IS" is horseradish.
    if (spelled.isNotEmpty &&
        spelled != w &&
        i + 1 < raw.length &&
        spelled.replaceAll(' ', '').startsWith(w + raw[i + 1])) {
      i++;
    }
    for (final s in spelled.split(' ')) {
      if (s.length < 2 ||
          RegExp(r'\d').hasMatch(s) ||
          receiptSellingWords.contains(s)) {
        continue;
      }
      words.add(s);
    }
  }

  // "2% reduced fat milk" says it twice: 2% milk.
  if (words.any((w) => w.endsWith('%'))) {
    for (var i = words.length - 2; i >= 0; i--) {
      if ((words[i] == 'reduced' || words[i] == 'low') &&
          words[i + 1] == 'fat') {
        words.removeRange(i, i + 2);
      }
    }
  }
  // A brand nobody listed, before a food: "TYSON", "BARILLA", "STO". Not
  // in what isn't food: "CAT FOOD SALMON" keeps its cat.
  final notFood = _notFood(words.join(' '));
  while (!notFood &&
      words.length > 1 &&
      !_knownWord(words.first) &&
      _isFood(words.skip(1).join(' '))) {
    words = words.sublist(1);
  }
  // The food first, then only its colour or size: "ONION YLW".
  if (words.length > 1 &&
      !receiptDescriptors.contains(words.first) &&
      words.skip(1).every(receiptDescriptors.contains)) {
    words = [...words.skip(1), words.first];
  }
  // "BF PTTY 80/20": the kind goes first, as it's said (80/20 beef patties).
  words = [...words.where(_isKindMark), ...words.where((w) => !_isKindMark(w))];
  return (name: words.join(' '), size: size);
}

/// Whether what someone typed ("Paper towels") isn't food (D-460).
bool typedNotFood(String name) =>
    _notFood(name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim());

/// Whether [name] has a word or phrase of what isn't food (D-064 layer 2).
bool _notFood(String name) {
  final padded = ' $name ';
  return receiptNotFood.any((w) => padded.contains(' $w '));
}

bool _isKindMark(String w) => w.endsWith('%') || w.contains('/');

const _pct = 'zzpct', _ratio = 'zzratio';

/// "2%", "1.5 %", "80/20" (not a date's "12/18/26", not a size's "1/2").
final _kindMark = RegExp(
  r'(?<![\d.])(\d{1,3}(?:\.\d)?)\s?%|(?<![\d/])(\d{2})/(\d{2})(?![\d/])',
);

String? _kindWord(String w) {
  if (w.startsWith(_pct)) {
    return '${w.substring(_pct.length).replaceAll('p', '.')}%';
  }
  if (w.startsWith(_ratio)) {
    return w.substring(_ratio.length).replaceAll('x', '/');
  }
  return null;
}

/// Every word the abbreviations spell out.
final _spelledWords = {
  for (final v in receiptAbbreviations.values) ...v.split(' '),
  for (final v in receiptPhrases.values) ...v.split(' '),
};

/// A word that says what the food is or what kind, not who made it.
bool _knownWord(String w) =>
    _isKindMark(w) ||
    receiptDescriptors.contains(w) ||
    receiptKindWords.contains(w) ||
    _spelledWords.contains(w) ||
    isFoodWord(w);

/// The version of the reading rules. Raise it when the rules read names
/// better, so names saved from earlier receipts are read again once
/// (`ReceiptRepository.rereadNames`, D-088).
const receiptReadingVersion = 3;

/// Whether [name] still has receipt shorthand in it, a word the rules
/// don't know ("rf milk", "srgnto mozzarella cheesepc", "onion ylw"): a
/// name the app read, not one the owner typed ("potatoes").
bool hasReceiptShorthand(String name) =>
    name.split(' ').any((w) => w.isNotEmpty && !_knownWord(w));

/// Whether [name] is a food the app knows: in 1h's table, or in an aisle.
bool _isFood(String name) {
  if (matchFood(name) != null) return true;
  final keys = shoppingKeys(name);
  return keys.isNotEmpty && aisleFor(keys.first) != Aisle.other;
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
/// At a [store] that doesn't sell food (Lowe's), a line not answered
/// before is Not food.
ReceiptGuess guessItem(
  ReceiptItem item, {
  ReceiptAnswer? answer,
  Iterable<String> wanted = const [],
  String? store,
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
  if (receiptNonFoodStores.contains(store)) {
    return ReceiptGuess(ReceiptKind.notFood, name: name);
  }

  if (_notFood(name)) {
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
