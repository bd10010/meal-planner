/// Matching an ingredient's name to a food of [foodTable] (D-082): the
/// longest phrase of any food found in the name wins.
library;

import '../shopping/shopping_key.dart';
import 'food.dart';
import 'food_table.dart';

/// [text] as matching sees it: lower case, accents folded (jalapeño →
/// jalapeno), apostrophes dropped, "&" as "and", hyphens and any other
/// character that isn't a letter or digit a space, each word made singular
/// ("boneless, skinless chicken thighs" → boneless skinless chicken thigh).
List<String> matchWords(String text) {
  return foldAccents(text.toLowerCase())
      .replaceAll(RegExp(r"['’`]"), '')
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map(singularWord)
      .toList();
}

/// [text] with accented letters as plain ones (jalapeño → jalapeno; a
/// receipt's "ASPARAĞUŠ", as text recognition reads some, → asparagus).
String foldAccents(String text) {
  final folded = StringBuffer();
  for (final rune in text.runes) {
    final c = String.fromCharCode(rune);
    folded.write(_accents[c] ?? _accents[c.toLowerCase()]?.toUpperCase() ?? c);
  }
  return folded.toString();
}

const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ğ': 'g',
  'š': 's',
  'ž': 'z',
  'č': 'c',
  'ć': 'c',
  'ł': 'l',
  'ī': 'i',
  'ā': 'a',
  'ē': 'e',
  'ō': 'o',
  'ū': 'u',
};

/// Words in a name that say the food is already cooked: switch to the
/// food's `cooked` ("leftover chicken", "roasted chicken breast").
const _cookedWords = {
  'cooked',
  'leftover',
  'rotisserie',
  'precooked',
  'roasted',
  'grilled',
  'baked',
  'steamed',
  'boiled',
};

/// Words in a name that say it comes in a can: switch to `canned`.
const _cannedWords = {'canned', 'tinned'};

/// The phrase index, built from [foodTable] at first use: each phrase (as
/// [matchWords] makes it, joined by spaces) to the first food listing it.
final _phrases = () {
  final out = <String, int>{};
  for (final (i, food) in foodTable.indexed) {
    for (final phrase in food.match) {
      out.putIfAbsent(matchWords(phrase).join(' '), () => i);
    }
  }
  return out;
}();

final _longestPhrase = _phrases.keys.fold(
  0,
  (most, p) => p.split(' ').length > most ? p.split(' ').length : most,
);

/// Every word of the table's phrases (singular, as [matchWords] makes
/// them).
final _foodWords = {for (final p in _phrases.keys) ...p.split(' ')};

/// Whether [word] is part of the name of some food in the table
/// ("mozzarella", "breast", "milk"); not a brand ("tyson", "barilla").
bool isFoodWord(String word) {
  final w = matchWords(word);
  return w.length == 1 && _foodWords.contains(w.single);
}

final _byId = {for (final f in foodTable) f.id: f};

/// The owner's own foods (D-104), as [useOwnFoods] last set them, with
/// their phrase index (each one's name) and ids.
var _own = const <Food>[];
var _ownPhrases = const <String, int>{};
var _ownLongest = 0;
var _ownById = const <String, Food>{};

/// The owner's own foods, as [useOwnFoods] last set them.
List<Food> get ownFoods => _own;

/// Makes [foods] (the owner's own, D-104) count everywhere a name is
/// matched: a phrase of theirs beats one of the table's of the same length
/// ("kroger tortilla" over "tortilla" for "2 kroger tortillas"), and the
/// longer phrase still wins ("flour tortilla" over their "tortilla").
/// Called by the repository whenever they change; tests reset it with an
/// empty list.
///
/// One whose name is exactly a phrase of the table's borrows that food's
/// measures it lacks (D-130): their "Banana" saved as "1 medium (118 g)"
/// still knows a recipe's "1 cup mashed banana".
void useOwnFoods(List<Food> foods) {
  foods = [
    for (final f in foods)
      switch (_phrases[matchWords(f.match.firstOrNull ?? '').join(' ')]) {
        final i? => _borrow(f, foodTable[i]),
        null => f,
      },
  ];
  _own = List.unmodifiable(foods);
  final phrases = <String, int>{};
  var longest = 0;
  for (final (i, food) in foods.indexed) {
    for (final phrase in food.match) {
      final words = matchWords(phrase);
      if (words.isEmpty) continue;
      phrases.putIfAbsent(words.join(' '), () => i);
      if (words.length > longest) longest = words.length;
    }
  }
  _ownPhrases = phrases;
  _ownLongest = longest;
  _ownById = {for (final f in foods) f.id: f};
}

/// [own] with what it lacks from [table], the food of the same name: its
/// measures; with no calories typed in, its numbers (D-241); with no price,
/// what it costs now (D-445).
Food _borrow(Food own, Food table) {
  var f = own.withMeasuresFrom(table);
  if (!f.hasNumbers) f = f.withNumbersFrom(table);
  if (!f.priced) f = f.boughtAs(atPriceNow(table));
  return f;
}

/// The table's foods whose price receipts have changed, at that price, by
/// id, as [usePrices] last set them.
var _repriced = const <String, Food>{};

/// Makes the table's foods cost [centsPerKg] (as bought, by food id)
/// everywhere a name is matched, instead of the price they're built in
/// with (D-410). The owner's own foods keep theirs. Called by the price
/// repository whenever receipts or other people's prices change; tests
/// reset it with an empty map.
void usePrices(Map<String, double> centsPerKg) {
  _repriced = {
    for (final MapEntry(key: id, value: cents) in centsPerKg.entries)
      if (_byId[id] case final food?) id: food.withPrice(cents),
  };
}

/// The table's food with this id as it's built in, or null.
Food? builtInFood(String id) => _byId[id];

/// [food] of the table at the price that counts now ([usePrices]).
Food atPriceNow(Food food) => _repriced[food.id] ?? food;

/// The table's food an ingredient [name] means, as it's built in: the
/// owner's own foods and [usePrices] don't count. What a receipt's line is
/// a price of (D-410).
Food? matchTableFood(String name, {String? unitKey}) =>
    _formOf(_longest(matchWords(name), own: false), name, unitKey, builtInFood);

/// The table's food whose phrase is exactly [name] ("Banana"), or null:
/// what an own food of that name borrows (D-130, D-260).
Food? tableFoodNamed(String name) =>
    switch (_phrases[matchWords(name).join(' ')]) {
      final i? => foodTable[i],
      null => null,
    };

/// The food with this id (the owner's own or the table's), or null.
Food? foodById(String id) => _ownById[id] ?? _repriced[id] ?? _byId[id];

/// The food an ingredient [name] means, or null when none of the table's
/// phrases is in it. [unitKey] "can" switches to the food's canned form.
/// Only the name: never the note ("rice, cooked" is rice to cook).
Food? matchFood(String name, {String? unitKey}) =>
    _formOf(_longest(matchWords(name), own: true), name, unitKey, foodById);

/// [food], or its cooked or canned form ([byId]) when [name] or [unitKey]
/// says it's that.
Food? _formOf(
  Food? food,
  String name,
  String? unitKey,
  Food? Function(String id) byId,
) {
  if (food == null) return null;
  final words = matchWords(name);
  if (food.cooked != null && words.any(_cookedWords.contains)) {
    return byId(food.cooked!) ?? food;
  }
  if (food.canned != null &&
      (unitKey == 'can' || words.any(_cannedWords.contains))) {
    return byId(food.canned!) ?? food;
  }
  return food;
}

/// The food of the longest phrase found as a run of whole [words]; of
/// those as long, the owner's own first, then the one listed first. With
/// [own] false, only the table's, as built in.
Food? _longest(List<String> words, {required bool own}) {
  final longest = own && _ownLongest > _longestPhrase
      ? _ownLongest
      : _longestPhrase;
  final most = words.length < longest ? words.length : longest;
  for (var length = most; length >= 1; length--) {
    int? mine;
    int? best;
    for (var start = 0; start + length <= words.length; start++) {
      final phrase = words.sublist(start, start + length).join(' ');
      final o = own ? _ownPhrases[phrase] : null;
      if (o != null && (mine == null || o < mine)) mine = o;
      final i = _phrases[phrase];
      if (i != null && (best == null || i < best)) best = i;
    }
    if (mine != null) return _own[mine];
    if (best != null) {
      return own ? atPriceNow(foodTable[best]) : foodTable[best];
    }
  }
  return null;
}
