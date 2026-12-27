/// The app's own foods as My foods lists them (D-250): in their groups,
/// searched by name or by any other name they count for.
library;

import 'food.dart';
import 'food_table.dart';

/// One of the app's foods found by a search. [via] is the other name it
/// was found by ("tilapia" finds white fish), or null when it was its own.
class TableFoodHit {
  const TableFoodHit(this.food, {this.via});

  final Food food;
  final String? via;
}

/// A group of [foodTable] with the foods found in it.
typedef TableFoodGroup = ({String name, List<TableFoodHit> foods});

List<String> _words(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9%]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// Whether every word of [query] starts a word of [name] ("chick th" →
/// chicken thigh), as the ingredient pop-up's suggestions do.
bool nameMatches(String name, List<String> query) {
  final words = _words(name);
  return query.every((q) => words.any((w) => w.startsWith(q)));
}

/// The words of a search, as [nameMatches] takes them.
List<String> searchWords(String query) => _words(query);

/// The groups of [foods] (by [groups]' start indexes), each with the
/// foods [query] finds; groups nothing is found in are left out. With
/// nothing typed, every food.
List<TableFoodGroup> searchTableFoods(
  String query, {
  List<Food> foods = foodTable,
  List<(String, int)> groups = foodTableGroups,
}) {
  final q = _words(query);
  final out = <TableFoodGroup>[];
  for (final (i, (name, start)) in groups.indexed) {
    final end = i + 1 < groups.length ? groups[i + 1].$2 : foods.length;
    final hits = <TableFoodHit>[];
    for (final f in foods.sublist(start, end)) {
      if (q.isEmpty || nameMatches(f.id, q)) {
        hits.add(TableFoodHit(f));
        continue;
      }
      final via = f.match.where((p) => nameMatches(p, q)).firstOrNull;
      if (via != null) hits.add(TableFoodHit(f, via: via));
    }
    if (hits.isNotEmpty) out.add((name: name, foods: hits));
  }
  return out;
}

/// [id] as a name: "Chicken breast".
String foodName(String id) =>
    id.isEmpty ? id : id[0].toUpperCase() + id.substring(1);
