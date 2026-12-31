/// One usual serving of each of the app's foods (D-445): what the Plan
/// tab's "+" adds when one is tapped. "1 tbsp (14 g)" of butter, "1 medium
/// (182 g)" apple, "1 cup (244 g)" of milk. The owner changes how much they
/// ate as for any simple food (D-260).
library;

import 'food.dart';
import 'food_list.dart';
import 'food_match.dart';
import 'food_table.dart';
import 'own_food.dart';

/// The group of [foodTable] each food is in, by id.
final _groupOf = {
  for (final (i, (name, start)) in foodTableGroups.indexed)
    for (final f in foodTable.sublist(
      start,
      i + 1 < foodTableGroups.length
          ? foodTableGroups[i + 1].$2
          : foodTable.length,
    ))
      f.id: name,
};

/// Servings the group's rule gets wrong: a count of a measure. Spoons and
/// cups are weighed with the food's grams per cup, "slice", "can" and the
/// like with its units, "oz" as itself; anything else is one of it.
const _special = <String, (double, String)>{
  // Eggs and dairy.
  'butter': (1, 'tbsp'),
  'margarine': (1, 'tbsp'),
  'half and half': (1, 'tbsp'),
  'heavy cream': (1, 'tbsp'),
  'sour cream': (2, 'tbsp'),
  'light sour cream': (2, 'tbsp'),
  'cream cheese': (2, 'tbsp'),
  'light cream cheese': (2, 'tbsp'),
  'mascarpone': (2, 'tbsp'),
  'evaporated milk': (2, 'tbsp'),
  'sweetened condensed milk': (2, 'tbsp'),
  'powdered milk': (0.25, 'cup'),
  'whipped cream': (2, 'tbsp'),
  'whipped topping': (2, 'tbsp'),
  'coffee creamer': (1, 'tbsp'),
  'powdered creamer': (1, 'tsp'),
  'parmesan': (1, 'tbsp'),
  'cheese sauce': (0.25, 'cup'),
  'queso dip': (0.25, 'cup'),
  'ricotta': (0.25, 'cup'),
  'cottage cheese': (0.5, 'cup'),
  'ice cream': (0.5, 'cup'),
  'chocolate ice cream': (0.5, 'cup'),
  'frozen yogurt': (0.5, 'cup'),
  'sherbet': (0.5, 'cup'),
  'egg substitute': (0.25, 'cup'),
  // Grains: what's cooked by the cup, what's dry by what makes about one.
  'cooked rice': (1, 'cup'),
  'cooked brown rice': (1, 'cup'),
  'cooked pasta': (1, 'cup'),
  'cooked quinoa': (1, 'cup'),
  'pasta': (2, 'oz'),
  'whole wheat pasta': (2, 'oz'),
  'egg noodles': (2, 'oz'),
  'rice noodles': (2, 'oz'),
  'ravioli': (1, 'cup'),
  'gnocchi': (1, 'cup'),
  'hominy': (0.5, 'cup'),
  'oats': (0.5, 'cup'),
  'granola': (0.5, 'cup'),
  'pie crust': (1, 'oz'),
  'flavored instant oatmeal': (1, 'packet'),
  'instant ramen': (1, 'package'),
  'cornstarch': (1, 'tbsp'),
  'crackers': (1, 'oz'),
  'cheese crackers': (1, 'oz'),
  'graham crackers': (1, 'oz'),
  'melba toast': (1, 'oz'),
  'corn flakes': (1, 'cup'),
  'oat cereal': (1, 'cup'),
  'crisp rice cereal': (1, 'cup'),
  'bran flakes': (1, 'cup'),
  'frosted flakes': (1, 'cup'),
  // Beans.
  'dried beans': (0.25, 'cup'),
  'lentils': (0.25, 'cup'),
  'split peas': (0.25, 'cup'),
  'falafel': (3, ''),
  'tofu': (3, 'oz'),
  'tempeh': (3, 'oz'),
  // Vegetables.
  'garlic': (1, 'clove'),
  'spinach': (1, 'cup'),
  'kale': (1, 'cup'),
  'lettuce': (1, 'cup'),
  'iceberg lettuce': (1, 'cup'),
  'arugula': (1, 'cup'),
  'cabbage': (1, 'cup'),
  'ginger': (1, 'tbsp'),
  'green onion': (1, ''),
  'tomato paste': (1, 'tbsp'),
  'tomato sauce': (0.5, 'cup'),
  'pickled jalapenos': (2, 'tbsp'),
  'sun-dried tomatoes': (2, 'tbsp'),
  'jalapeno': (1, ''),
  'seaweed': (1, 'sheet'),
  'instant mashed potatoes': (0.25, 'cup'),
  // Fruit.
  'lemon': (1, 'wedge'),
  'lime': (1, 'wedge'),
  'lemon juice': (1, 'tbsp'),
  'lime juice': (1, 'tbsp'),
  'lemon zest': (1, 'tsp'),
  'medjool dates': (1, ''),
  'fig': (1, ''),
  'passion fruit': (1, ''),
  'maraschino cherries': (1, ''),
  'cranberry sauce': (0.25, 'cup'),
  'banana chips': (0.25, 'cup'),
  'raisins': (0.25, 'cup'),
  'dried cranberries': (0.25, 'cup'),
  'dates': (0.25, 'cup'),
  'prunes': (0.25, 'cup'),
  'dried apricots': (0.25, 'cup'),
  'dried figs': (0.25, 'cup'),
  'dried mango': (0.25, 'cup'),
  'dried cherries': (0.25, 'cup'),
  // Sweets.
  'sugar': (1, 'tsp'),
  'chocolate chips': (1, 'tbsp'),
  'dark chocolate': (1, 'oz'),
  'white chocolate': (1, 'oz'),
  'marshmallows': (4, ''),
  'cookie dough': (1, 'oz'),
  'jello': (1, 'oz'),
  'gummy candy': (1, 'oz'),
  'jelly beans': (1, 'oz'),
  'hazelnut spread': (2, 'tbsp'),
  'frosting': (2, 'tbsp'),
  'chocolate frosting': (2, 'tbsp'),
  // Oils and sauces.
  'soy sauce': (1, 'tbsp'),
  'hot sauce': (1, 'tsp'),
  'mustard': (1, 'tsp'),
  'salsa': (2, 'tbsp'),
  'hummus': (2, 'tbsp'),
  'marinara sauce': (0.5, 'cup'),
  'alfredo sauce': (0.25, 'cup'),
  'beef gravy': (0.25, 'cup'),
  'turkey gravy': (0.25, 'cup'),
  'chicken broth': (1, 'cup'),
  'beef broth': (1, 'cup'),
  'vegetable broth': (1, 'cup'),
  'almond milk': (1, 'cup'),
  'soy milk': (1, 'cup'),
  'coconut milk': (0.25, 'cup'),
  'olives': (5, ''),
  'pickles': (1, ''),
  'sweet pickles': (1, ''),
  'bouillon cube': (1, ''),
  'sauerkraut': (0.25, 'cup'),
  'kimchi': (0.25, 'cup'),
  'ranch dressing': (2, 'tbsp'),
  'italian dressing': (2, 'tbsp'),
  'caesar dressing': (2, 'tbsp'),
  'thousand island dressing': (2, 'tbsp'),
  'blue cheese dressing': (2, 'tbsp'),
  'french dressing': (2, 'tbsp'),
  'honey mustard dressing': (2, 'tbsp'),
  'sesame dressing': (2, 'tbsp'),
  'coleslaw dressing': (2, 'tbsp'),
  // Nuts and seeds.
  'peanut butter': (2, 'tbsp'),
  'almond butter': (2, 'tbsp'),
  'sunflower butter': (2, 'tbsp'),
  'sesame seeds': (1, 'tbsp'),
  'chia seeds': (1, 'tbsp'),
  'flaxseed': (1, 'tbsp'),
  'shredded coconut': (2, 'tbsp'),
  // Snacks and ready-made.
  'popcorn': (3, 'cup'),
  'microwave popcorn': (3, 'cup'),
  'pizza rolls': (6, ''),
  'potstickers': (5, ''),
  'coleslaw': (0.5, 'cup'),
  'potato salad': (0.5, 'cup'),
  'chicken nuggets': (5, ''),
  'chicken wing': (3, ''),
  'bacon': (2, 'slice'),
  'shrimp': (3, 'oz'),
  'scallops': (3, ''),
  'oysters': (3, ''),
  'sardines': (1, 'can'),
  'smoked salmon': (2, 'oz'),
  'meatballs': (3, ''),
  'fish sticks': (4, ''),
  'pepperoni': (1, 'oz'),
  'salami': (1, 'oz'),
  'turkey deli meat': (2, 'oz'),
  'beef jerky': (1, 'oz'),
  'summer sausage': (1, 'oz'),
  'kielbasa': (2, 'oz'),
  'anchovies': (3, ''),
  // Drinks.
  'red wine': (5, 'fl oz'),
  'white wine': (5, 'fl oz'),
  'liquor': (1, 'shot'),
  'protein powder': (1, 'scoop'),
  'instant coffee': (1, 'tsp'),
  'hot cocoa mix': (1, 'packet'),
  'beer': (1, 'can'),
  'light beer': (1, 'can'),
  'hard cider': (1, 'can'),
  'cola': (1, 'can'),
  'diet soda': (1, 'can'),
  'lemon-lime soda': (1, 'can'),
  'ginger ale': (1, 'can'),
  'root beer': (1, 'can'),
  'orange soda': (1, 'can'),
  'tonic water': (1, 'can'),
  'sparkling water': (1, 'can'),
  'energy drink': (1, 'can'),
  'sports drink': (1, 'bottle'),
  'tea': (1, 'cup'),
};

/// Grams in one of [unit] of [food]; null when that isn't known. '' is one
/// whole of it.
double? _gramsIn(Food food, String unit) => switch (unit) {
  '' => food.gramsEach,
  'oz' => 28.35,
  'cup' => food.gramsPerCup,
  'fl oz' => _of(food.gramsPerCup, 8),
  'tbsp' => _of(food.gramsPerCup, 16),
  'tsp' => _of(food.gramsPerCup, 48),
  _ => food.units[unit],
};

double? _of(double? cup, double parts) => cup == null ? null : cup / parts;

/// What one of a food is called when it isn't "1 whole".
const _oneIs = {
  'egg': 'large',
  'fruit yogurt': 'container',
  'vanilla yogurt': 'container',
  'flavored greek yogurt': 'container',
  'vanilla pudding': 'container',
  'chocolate pudding': 'container',
};

/// Fruit and vegetables come in sizes; the rest is "1 whole". None of
/// these words is a unit, so the shopping list still says "1 Apple"
/// (`itemLine`).
String _oneWord(Food food, String? group) =>
    _oneIs[food.id] ??
    (group == 'Fruit' || group == 'Vegetables' ? 'medium' : 'whole');

FoodAmount? _amount(Food food, double count, String unit, String? group) {
  final one = _gramsIn(food, unit);
  if (one == null) return null;
  final grams = one * count;
  // Whole grams, but never "0 g": a teaspoon of dried basil is 0.7 g.
  final g = grams >= 10
      ? grams.roundToDouble()
      : double.parse(grams.toStringAsFixed(1));
  final text = unit.isEmpty ? _oneWord(food, group) : unit;
  // Read back as typed, so "slice" is the unit and "medium" a word.
  final n = count == count.roundToDouble() ? '${count.round()}' : '$count';
  final read = parseFoodAmount('$n $text')!;
  return FoodAmount(
    read.quantity,
    unit: read.unit,
    word: read.word,
    grams: g <= 0 ? 0.1 : g,
  );
}

/// One usual serving of [food], one of the app's.
FoodAmount usualServing(Food food) {
  final group = _groupOf[food.id];
  FoodAmount? of(double count, String unit) =>
      _amount(food, count, unit, group);
  if (_special[food.id] case (final count, final unit)?) {
    if (of(count, unit) case final amount?) return amount;
  }
  final slice = of(1, 'slice');
  final each = food.gramsEach;
  // One of it, when one is about what's eaten: an egg, not a pea or a
  // whole cabbage.
  final one = each != null && each >= 8 && each <= 300 ? of(1, '') : null;
  final sized = each != null && each >= 30 && each <= 350 ? of(1, '') : null;
  final ounce = of(1, 'oz')!, meat = of(4, 'oz')!;
  return switch (group) {
        'Poultry' ||
        'Beef and lamb' ||
        'Pork' ||
        'Fish and shellfish' => slice ?? one ?? meat,
        // Milk and yogurt by the cup; what has more in it is cheese.
        'Eggs and dairy' =>
          slice ?? one ?? (food.kcal < 200 ? of(1, 'cup') : null) ?? ounce,
        'Grains, bread and pasta' => slice ?? one ?? of(0.25, 'cup') ?? ounce,
        'Beans, lentils and tofu' => one ?? of(0.5, 'cup') ?? meat,
        'Vegetables' => sized ?? of(0.5, 'cup') ?? of(3, 'oz'),
        'Fruit' => sized ?? of(1, 'cup'),
        'Fresh herbs' => of(1, 'tbsp'),
        'Spices and baking' => of(1, 'tsp'),
        'Sweets' => slice ?? of(1, 'bar') ?? of(1, 'tbsp') ?? one,
        'Oils, sauces and dressings' => of(1, 'tbsp'),
        'Ready-made and frozen' => slice ?? one ?? of(1, 'cup'),
        'Drinks' => of(1, 'cup'),
        _ => one,
      } ??
      one ??
      ounce;
}

/// [food], one of the app's, as a simple food called [name]: its usual
/// serving with the table's numbers. It has no price of its own, so it
/// goes by the table's, which receipts keep up to date (`useOwnFoods`).
/// Ticked for no meal: plans have it only when it's added by hand.
OwnFood simpleFoodOf(Food food, {required String name}) {
  final per = usualServing(food);
  final share = per.grams! / 100;
  double n(double per100) => double.parse((per100 * share).toStringAsFixed(1));
  return OwnFood(
    id: '',
    name: name,
    per: per,
    kcal: n(food.kcal),
    protein: n(food.protein),
    fat: n(food.fat),
    carbs: n(food.carbs),
    course: _groupOf[food.id] == 'Drinks' ? ItemCourse.drink : ItemCourse.food,
  );
}

/// One of the app's foods a search found, under the name it was found by
/// ("Tilapia", which is the table's white fish).
typedef BuiltInHit = ({Food food, String name});

/// What makes two foods' names the same: "Eggs" and "egg".
String sameNameKey(String name) => matchWords(name).join(' ');

/// Whether a search for [query] finds [name], one or many of it: "eggs"
/// finds "Egg".
bool foodNameFound(String name, String query) =>
    nameMatches(name, searchWords(query)) ||
    nameMatches(name, matchWords(query));

/// The app's foods [query] finds, best first: the food called just that,
/// then names that start with it, then the shorter. The cooked form comes
/// right after the raw one ("Rice", "Cooked rice"): it's what was eaten. Not those whose name
/// is in [have] ([sameNameKey]s), which are listed as the owner's own.
/// Nothing typed finds nothing: there are over 600.
List<BuiltInHit> findBuiltIn(String query, {Set<String> have = const {}}) {
  if (searchWords(query).isEmpty) return const [];
  final typed = sameNameKey(query);
  int rank(String key) => key == typed
      ? 0
      : key.startsWith(typed)
      ? 1
      : 2;
  final found = <(int, int, BuiltInHit)>[];
  final seen = {...have};
  for (final group in [
    ...searchTableFoods(query),
    // "eggs" finds the egg, too.
    if (typed != searchWords(query).join(' ')) ...searchTableFoods(typed),
  ]) {
    for (final hit in group.foods) {
      // Typed in full, another name for it is the name ("salted butter").
      final exact = hit.food.match
          .where((m) => sameNameKey(m) == typed)
          .firstOrNull;
      final name = exact ?? hit.via ?? hit.food.id;
      final key = sameNameKey(name);
      if (!seen.add(key)) continue;
      found.add((
        rank(key),
        key.length,
        (food: hit.food, name: foodName(name)),
      ));
    }
  }
  found.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  final hits = [for (final f in found) f.$3];
  final out = <BuiltInHit>[];
  for (final hit in hits) {
    if (out.contains(hit)) continue;
    out.add(hit);
    final cooked = hits
        .where((h) => h.food.id == hit.food.cooked && !out.contains(h))
        .firstOrNull;
    if (cooked != null) out.add(cooked);
  }
  return out;
}
