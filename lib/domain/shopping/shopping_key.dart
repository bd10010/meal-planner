/// Shopping keys: a looser match of ingredient names than the recipe's own,
/// so "2 eggs" and "1 large egg" land on one line of the shopping list, and
/// "grated parmesan" on the same line as "parmesan" (D-036).
library;

/// Words that say how an ingredient is prepared or how big it is, not
/// what to buy. Dropped wherever they appear in a name.
const _prepWords = {
  'beaten',
  'chopped',
  'coarsely',
  'cooked',
  'crumbled',
  'cubed',
  'diced',
  'drained',
  'finely',
  'fresh',
  'freshly',
  'grated',
  'halved',
  'large',
  'medium',
  'melted',
  'minced',
  'packed',
  'peeled',
  'quartered',
  'rinsed',
  'ripe',
  'roughly',
  'shredded',
  'sliced',
  'small',
  'softened',
  'thinly',
  'trimmed',
  'uncooked',
};

/// Names (already cleaned and made singular) that mean the same thing to
/// buy. Matched against the whole name.
const _synonyms = {
  'feta cheese': 'feta',
  'parmesan cheese': 'parmesan',
  'parmigiano reggiano': 'parmesan',
  'cheddar cheese': 'cheddar',
  'mozzarella cheese': 'mozzarella',
  'monterey jack cheese': 'monterey jack',
  'kosher salt': 'salt',
  'sea salt': 'salt',
  'table salt': 'salt',
  'fine salt': 'salt',
  'pepper': 'black pepper',
  'ground black pepper': 'black pepper',
  'ground pepper': 'black pepper',
  'black peppercorn': 'black pepper',
  'extra virgin olive oil': 'olive oil',
  'extra-virgin olive oil': 'olive oil',
  'all-purpose flour': 'flour',
  'all purpose flour': 'flour',
  'plain flour': 'flour',
  'granulated sugar': 'sugar',
  'white sugar': 'sugar',
  'caster sugar': 'sugar',
  'scallion': 'green onion',
  'spring onion': 'green onion',
  'yellow onion': 'onion',
  'white onion': 'onion',
  'brown onion': 'onion',
  'garlic clove': 'garlic',
  'clove garlic': 'garlic',
  'unsalted butter': 'butter',
  'salted butter': 'butter',
  'coriander leaf': 'cilantro',
  'ice water': 'water',
  'cold water': 'water',
  'warm water': 'water',
  'hot water': 'water',
  'boiling water': 'water',
  'neutral oil': 'vegetable oil',
  'chicken stock': 'chicken broth',
  'beef stock': 'beef broth',
  'vegetable stock': 'vegetable broth',
};

/// Last words that stay as they are when made singular.
const _alreadySingular = {
  'asparagus',
  'couscous',
  'grits',
  'hummus',
  'molasses',
  'swiss',
};

/// Words that start an instruction left in a name when the recipe wrote
/// it without a comma ("carrots cut into chunks", "oil for frying",
/// "salt to taste"). Everything from one on is dropped, unless it's the
/// first word ("cut green beans" is a can of its own).
const _clauseWords = {'cut', 'for', 'to'};

/// Joining words left dangling at the end once an instruction is gone
/// ("green beans trimmed and cut" → "green beans").
const _danglingWords = {'and', 'or', 'then', 'with'};

/// The name lower-cased, without anything in brackets, punctuation,
/// preparation words or a trailing instruction: "Large Eggs, beaten" →
/// "eggs", "carrots cut into 2-inch chunks" → "carrots".
String cleanIngredientName(String name) {
  var words = name
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)'), ' ')
      .replaceAll(RegExp(r"[^a-z0-9à-ÿ&'\- ]"), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final clause = words.indexWhere(_clauseWords.contains, 1);
  if (clause > 0) words = words.sublist(0, clause);
  final kept = <String>[];
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    // "Diced tomatoes" is a can of its own; "diced onion" is an onion.
    final dicedTomatoes =
        w == 'diced' &&
        i + 1 < words.length &&
        words[i + 1].startsWith('tomato');
    if (_prepWords.contains(w) && !dicedTomatoes) continue;
    kept.add(w);
  }
  while (kept.length > 1 && _danglingWords.contains(kept.last)) {
    kept.removeLast();
  }
  return kept.join(' ');
}

/// [word] made singular, roughly ("tomatoes" → "tomato", "berries" →
/// "berry"). Only used to match names, never shown.
String singularWord(String word) {
  if (word.length <= 3 || _alreadySingular.contains(word)) return word;
  if (word == 'leaves') return 'leaf';
  if (word.endsWith('ies')) return '${word.substring(0, word.length - 3)}y';
  if (word.endsWith('oes')) return word.substring(0, word.length - 2);
  for (final end in ['ches', 'shes', 'sses', 'xes', 'zes']) {
    if (word.endsWith(end)) return word.substring(0, word.length - 2);
  }
  if (word.endsWith('s') &&
      !word.endsWith('ss') &&
      !word.endsWith('us') &&
      !word.endsWith('is')) {
    return word.substring(0, word.length - 1);
  }
  return word;
}

/// A cleaned name with its last word made singular, before synonyms.
String _singularName(String clean) {
  final words = clean.split(' ');
  words[words.length - 1] = singularWord(words.last);
  return words.join(' ');
}

/// The shopping keys of an ingredient name: usually one, two for "salt
/// and pepper". Empty for a name with nothing left after cleaning.
List<String> shoppingKeys(String name) {
  final clean = cleanIngredientName(name);
  if (clean.isEmpty) return const [];
  final both = RegExp(r'^(\w+ )?salt (?:and|&) (.*pepper)$').firstMatch(clean);
  if (both != null) {
    return [_keyOf('${both[1] ?? ''}salt'), _keyOf(both[2]!)];
  }
  return [_keyOf(clean)];
}

String _keyOf(String clean) {
  final singular = _singularName(clean);
  return _synonyms[singular] ?? singular;
}

/// What to call the line for [key] on the list, from the [names] the
/// recipes used: the most common of them once cleaned ("eggs"), unless
/// none of them matches the key without a synonym (then the key itself,
/// e.g. "olive oil" for "extra virgin olive oil").
String shoppingName(String key, Iterable<String> names) {
  final counts = <String, int>{};
  for (final n in names) {
    final clean = cleanIngredientName(n);
    if (clean.isEmpty || _singularName(clean) != key) continue;
    counts[clean] = (counts[clean] ?? 0) + 1;
  }
  var best = key;
  var most = 0;
  for (final e in counts.entries) {
    if (e.value > most) (best, most) = (e.key, e.value);
  }
  return best.isEmpty ? key : best[0].toUpperCase() + best.substring(1);
}
