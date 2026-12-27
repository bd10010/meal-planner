import 'recipe_names.dart';

/// Versions of a recipe (D-230): Chili A, B and C are each a whole recipe
/// (their own ingredients, steps, times and stars) for the same dish.

/// Which version a plan uses when it picks a dish that has several
/// (Adjust → Settings, "Recipes with versions").
enum VersionChoice {
  bestTasting('Best tasting'),
  quickest('Quickest'),
  mix('Mix');

  const VersionChoice(this.label);
  final String label;
}

/// The letter of the version at [index] in the order added: A to Z, then
/// AA, AB…
String versionLetter(int index) {
  var n = index;
  var letters = '';
  do {
    letters = String.fromCharCode(0x41 + n % 26) + letters;
    n = n ~/ 26 - 1;
  } while (n >= 0);
  return letters;
}

/// What choosing between versions looks at: its stars (1–5, null when not
/// rated), its total time in minutes (null when not known) and its place in
/// the order added.
typedef VersionFacts = ({int? rating, int? minutes, int order});

/// Best tasting first: most stars (not rated is below 1 star); a tie goes
/// to the quicker, then the earlier letter.
int compareTaste(VersionFacts a, VersionFacts b) {
  final stars = (b.rating ?? 0).compareTo(a.rating ?? 0);
  if (stars != 0) return stars;
  final time = _compareMinutes(a.minutes, b.minutes);
  if (time != 0) return time;
  return a.order.compareTo(b.order);
}

/// Quickest first: shortest total time (not known is last); a tie goes to
/// more stars, then the earlier letter.
int compareQuick(VersionFacts a, VersionFacts b) {
  final time = _compareMinutes(a.minutes, b.minutes);
  if (time != 0) return time;
  final stars = (b.rating ?? 0).compareTo(a.rating ?? 0);
  if (stars != 0) return stars;
  return a.order.compareTo(b.order);
}

int _compareMinutes(int? a, int? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
  (final x?, final y?) => x.compareTo(y),
};

/// The version [choice] picks from [versions] (not empty), by [facts].
/// [VersionChoice.mix] has no single answer: it gives the best tasting,
/// as the Library tile shows (the planner mixes on its own).
T pickVersion<T>(
  List<T> versions,
  VersionChoice choice,
  VersionFacts Function(T) facts,
) {
  final compare = choice == VersionChoice.quickest
      ? compareQuick
      : compareTaste;
  var best = versions.first;
  for (final v in versions.skip(1)) {
    if (compare(facts(v), facts(best)) < 0) best = v;
  }
  return best;
}

/// Words a recipe's name may carry that don't change the dish: "The Best
/// Easy Chili Recipe" is Chili.
const _filler = {
  'a',
  'an',
  'the',
  'my',
  'our',
  'best',
  'easy',
  'easiest',
  'simple',
  'quick',
  'quickest',
  'homemade',
  'classic',
  'perfect',
  'ultimate',
  'favorite',
  'favourite',
  'recipe',
  'ever',
  'worlds',
  "world's",
  'really',
  'super',
  'amazing',
  'delicious',
  'authentic',
  'tasty',
  'yummy',
};

/// Words after a number that only say how quick or small it is: "30
/// Minute Chili", "5 ingredient pasta".
const _counted = {'minute', 'min', 'ingredient', 'step'};

/// A recipe's name as compared for being the same dish (D-230): like
/// [recipeNameKey], and without punctuation, filler words ("best",
/// "easy", "recipe"), counts ("30-minute") or plural endings, so "The Best
/// Easy Chili Recipe" and "chili" match. A name that's all filler keeps
/// [recipeNameKey].
String dishNameKey(String name) {
  final words = recipeNameKey(name)
      .replaceAll(RegExp(r"[^a-z0-9' ]+"), ' ')
      .split(' ')
      .map((w) => w.replaceAll(RegExp(r"^'+|'+$"), ''))
      .where((w) => w.isNotEmpty)
      .toList();
  final kept = <String>[];
  for (var i = 0; i < words.length; i++) {
    final w = _singular(words[i]);
    if (_filler.contains(words[i]) || _filler.contains(w)) continue;
    if (RegExp(r'^\d+$').hasMatch(w)) {
      if (i + 1 < words.length && _counted.contains(_singular(words[i + 1]))) {
        i++;
      }
      continue;
    }
    kept.add(w);
  }
  return kept.isEmpty ? recipeNameKey(name) : kept.join(' ');
}

String _singular(String w) =>
    w.length > 3 && w.endsWith('s') && !w.endsWith('ss')
    ? w.substring(0, w.length - 1)
    : w;

/// Whether [a] and [b] name the same dish ([dishNameKey]).
bool sameDish(String a, String b) => dishNameKey(a) == dishNameKey(b);
