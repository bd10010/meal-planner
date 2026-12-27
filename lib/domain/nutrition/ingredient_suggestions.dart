/// What the "+ Add ingredient" pop-up offers under the name as it's typed
/// (D-104): the owner's own ingredients, names from their recipes, then
/// the app's foods.
library;

import 'food.dart';
import 'food_match.dart';
import 'food_table.dart';

class IngredientSuggestion {
  const IngredientSuggestion(this.name, {this.food, this.own = false});

  /// As it goes into the line ("chicken thigh").
  final String name;

  /// The food it counts as, or null when none.
  final Food? food;

  /// One of the owner's own ingredients.
  final bool own;

  @override
  String toString() => 'IngredientSuggestion($name${own ? ', own' : ''})';
}

List<String> _words(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// Up to [limit] suggestions for [query]: every word typed starts a word of
/// the name ("chick th" → chicken thigh). Names that start with what's
/// typed come first; then the owner's own, then [used] (names from their
/// recipes, most used first), then the table's; then the shorter. One per
/// name. With nothing typed: the owner's own and [used].
List<IngredientSuggestion> suggestIngredients(
  String query, {
  Iterable<String> used = const [],
  int limit = 8,
}) {
  final q = _words(query);
  final typed = query.trim().toLowerCase();
  final seen = <String>{};
  final found = <(int, int, int, IngredientSuggestion)>[];
  void offer(int group, String name, Food? food, {bool own = false}) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty || !seen.add(key)) return;
    if (q.isNotEmpty) {
      final words = _words(name);
      if (!q.every((t) => words.any((w) => w.startsWith(t)))) return;
    } else if (group == 2) {
      return;
    }
    final starts = typed.isNotEmpty && key.startsWith(typed) ? 0 : 1;
    found.add((
      starts,
      group,
      found.length,
      IngredientSuggestion(name.trim(), food: food, own: own),
    ));
  }

  for (final f in ownFoods) {
    offer(0, f.match.first, f, own: true);
  }
  for (final name in used) {
    offer(1, name, matchFood(name));
  }
  for (final f in foodTable) {
    offer(2, f.id, f);
  }
  found.sort((a, b) {
    for (final c in [a.$1 - b.$1, a.$2 - b.$2]) {
      if (c != 0) return c;
    }
    if (a.$2 == 2) {
      final l = a.$4.name.length - b.$4.name.length;
      if (l != 0) return l;
    }
    return a.$3 - b.$3;
  });
  return [for (final f in found.take(limit)) f.$4];
}

/// One ingredient line from the pop-up's boxes: "2 cups flour, sifted",
/// "salt (optional)". The editor's box keeps lines as text (D-104).
String ingredientLineText({
  required String amount,
  required String name,
  String note = '',
  bool optional = false,
}) {
  final parts = [amount.trim(), name.trim()].where((p) => p.isNotEmpty);
  var line = parts.join(' ');
  final n = note.trim();
  if (n.isNotEmpty) line = '$line, $n';
  if (optional) line = '$line (optional)';
  return line;
}
