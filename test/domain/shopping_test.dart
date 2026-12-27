import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/ingredients/ingredient_line_parser.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/shopping/aisles.dart';
import 'package:meal_planner/domain/shopping/shopping_key.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

final _tue = Day(2026, 12, 15);

ShoppingSource src(
  String name, {
  double? q,
  double? max,
  String? unit,
  double factor = 1,
  bool optional = false,
  String recipe = 'Chili',
  Day? day,
  MealSlot slot = MealSlot.dinner,
  Day? addedOn,
}) => ShoppingSource(
  mealId: '$recipe-${day ?? _tue}',
  day: day ?? _tue,
  slot: slot,
  recipeTitle: recipe,
  name: name,
  quantity: q,
  quantityMax: max,
  unit: unit,
  factor: factor,
  optional: optional,
  addedOn: addedOn,
);

ShoppingLine line(List<ShoppingLine> lines, String key) =>
    lines.singleWhere((l) => l.key == key);

void main() {
  group('shoppingKeys', () {
    test('merges plurals, sizes and preparation words', () {
      expect(shoppingKeys('eggs'), ['egg']);
      expect(shoppingKeys('Large Eggs'), ['egg']);
      expect(shoppingKeys('grated parmesan'), ['parmesan']);
      expect(shoppingKeys('parmesan cheese'), ['parmesan']);
      expect(shoppingKeys('crumbled feta'), ['feta']);
      expect(shoppingKeys('feta cheese'), ['feta']);
      expect(shoppingKeys('chopped parsley'), ['parsley']);
      expect(shoppingKeys('tomatoes'), ['tomato']);
      expect(shoppingKeys('berries'), ['berry']);
      expect(shoppingKeys('cooked rice'), ['rice']);
      expect(shoppingKeys('uncooked rice'), ['rice']);
      expect(shoppingKeys('Extra-virgin olive oil'), ['olive oil']);
      expect(shoppingKeys('scallions'), ['green onion']);
      expect(shoppingKeys('green onions'), ['green onion']);
      expect(shoppingKeys('ice water'), ['water']);
      expect(shoppingKeys('bay leaves'), ['bay leaf']);
    });

    test('drops an instruction left in the name without a comma', () {
      expect(shoppingKeys('carrots cut into 2-inch chunks'), ['carrot']);
      expect(shoppingKeys('potatoes cut in half'), ['potato']);
      expect(shoppingKeys('oil for frying'), ['oil']);
      expect(shoppingKeys('green beans trimmed and cut'), ['green bean']);
      expect(shoppingKeys('salt to taste'), ['salt']);
      expect(
        shoppingName('carrot', ['carrots cut into 2-inch chunks']),
        'Carrots',
      );
      // Near misses (L-029): the word starts the name, or is part of one.
      expect(shoppingKeys('cut green beans'), ['cut green bean']);
      expect(shoppingKeys('tomatoes'), ['tomato']);
      expect(shoppingKeys('chicken or vegetable broth'), [
        'chicken or vegetable broth',
      ]);
    });

    test('keeps what makes a different thing to buy', () {
      // Near misses (L-029): words that look like preparation but aren't.
      expect(shoppingKeys('diced tomatoes'), ['diced tomato']);
      expect(shoppingKeys('diced onion'), ['onion']);
      expect(shoppingKeys('crushed tomatoes'), ['crushed tomato']);
      expect(shoppingKeys('ground cumin'), ['ground cumin']);
      expect(shoppingKeys('ground beef'), ['ground beef']);
      expect(shoppingKeys('boneless chicken thighs'), [
        'boneless chicken thigh',
      ]);
      expect(shoppingKeys('bone-in chicken thighs'), ['bone-in chicken thigh']);
      expect(shoppingKeys('red onion'), ['red onion']);
      expect(shoppingKeys('hummus'), ['hummus']);
      expect(shoppingKeys('asparagus'), ['asparagus']);
      expect(shoppingKeys('molasses'), ['molasses']);
      // One product, though it says "and".
      expect(shoppingKeys('frozen peas and carrots'), [
        'frozen peas and carrot',
      ]);
    });

    test('salt and pepper are two items', () {
      expect(shoppingKeys('salt and pepper'), ['salt', 'black pepper']);
      expect(shoppingKeys('Salt & pepper'), ['salt', 'black pepper']);
      expect(shoppingKeys('kosher salt and freshly ground black pepper'), [
        'salt',
        'black pepper',
      ]);
    });

    test('brackets and nothing left', () {
      expect(shoppingKeys('(14 oz) crushed tomatoes'), ['crushed tomato']);
      expect(shoppingKeys('chopped'), isEmpty);
      expect(shoppingKeys(''), isEmpty);
    });

    test('the name shown is the most common way the recipes wrote it', () {
      expect(shoppingName('egg', ['eggs', 'large egg', 'eggs']), 'Eggs');
      expect(shoppingName('parmesan', ['grated parmesan']), 'Parmesan');
      // Only a synonym matched: the key itself.
      expect(
        shoppingName('olive oil', ['extra virgin olive oil']),
        'Olive oil',
      );
      expect(shoppingName('feta', ['feta cheese', 'crumbled feta']), 'Feta');
    });
  });

  group('aisleFor', () {
    test('guesses the aisle, including the near misses', () {
      const cases = {
        'onion': Aisle.produce,
        'garlic': Aisle.produce,
        'ginger': Aisle.produce,
        'green bell pepper': Aisle.produce,
        'green bean': Aisle.produce,
        'bean sprout': Aisle.produce,
        'eggplant': Aisle.produce,
        'chicken breast': Aisle.meat,
        'ground beef': Aisle.meat,
        'salmon fillet': Aisle.meat,
        'egg': Aisle.dairy,
        'butter': Aisle.dairy,
        'sour cream': Aisle.dairy,
        'cheddar': Aisle.dairy,
        'burger bun': Aisle.bakery,
        'corn tortilla': Aisle.bakery,
        'peanut butter': Aisle.pantry,
        'coconut milk': Aisle.pantry,
        'chicken broth': Aisle.pantry,
        'fish sauce': Aisle.pantry,
        'tomato sauce': Aisle.pantry,
        'olive oil': Aisle.pantry,
        'black bean': Aisle.pantry,
        'rice': Aisle.pantry,
        'kalamata olive': Aisle.pantry,
        'garlic powder': Aisle.baking,
        'ground cumin': Aisle.baking,
        'dried oregano': Aisle.baking,
        'black pepper': Aisle.baking,
        'red pepper flake': Aisle.baking,
        'chili flake': Aisle.baking,
        'mixed green': Aisle.produce,
        'salt': Aisle.baking,
        'flour': Aisle.baking,
        'brown sugar': Aisle.baking,
        'frozen peas and carrot': Aisle.frozen,
        'vanilla ice cream': Aisle.frozen,
        'water': Aisle.other,
        'paper towel': Aisle.other,
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(aisleFor(key), value, reason: key);
      }
    });

    test('a can or jar is on a shelf, whatever is in it', () {
      expect(aisleFor('tuna', unitKeys: ['can']), Aisle.pantry);
      expect(aisleFor('tuna'), Aisle.meat);
      expect(
        aisleFor('roasted red pepper', unitKeys: [null, 'jar']),
        Aisle.pantry,
      );
    });
  });

  test('a unit taken out of the name keeps the day planned and made', () {
    final s = unitFromName(
      ShoppingSource(
        mealId: 'm',
        day: Day(2026, 12, 20),
        slot: MealSlot.dinner,
        recipeTitle: 'Stew',
        name: 'large package chicken thighs',
        quantity: 1,
        addedOn: Day(2026, 12, 17),
        made: true,
      ),
    );
    expect((s.unit, s.name), ('package', 'chicken thighs'));
    expect(s.addedOn, Day(2026, 12, 17));
    expect(s.made, isTrue);
  });

  group('buildShoppingLines', () {
    test('meat for a meal days after the shop is frozen, counted from the '
        'day the meal was planned when that came later (D-048, D-050)', () {
      final mon = Day(2026, 12, 14), thu = Day(2026, 12, 17);
      ShoppingLine beef(Day? addedOn) => buildShoppingLines([
        src('ground beef', q: 1, unit: 'lb', day: thu, addedOn: addedOn),
      ]).single;
      expect(beef(null).mustFreeze(beef(null).sources.single, mon), isTrue);
      final before = beef(Day(2026, 12, 13));
      expect(before.freezeDays(mon), [thu]);
      // Planned Wed 16, the day before: bought then, it keeps.
      final after = beef(Day(2026, 12, 16));
      expect(after.freezeDays(mon), isEmpty);
    });

    test('"boneless, skinless chicken thighs" is chicken to freeze in Meat & '
        'fish, not "Boneless" in Other (L-056)', () {
      final parsed =
          parseIngredientLine('1 lb boneless, skinless chicken thighs')!
              as IngredientLine;
      final thighs = buildShoppingLines([
        src(
          parsed.name,
          q: parsed.quantity,
          unit: parsed.unit,
          day: Day(2026, 12, 17),
        ),
      ]).single;
      expect(
        (thighs.name, thighs.aisle, thighs.amountText),
        ('Boneless skinless chicken thighs', Aisle.meat, '1 lb'),
      );
      expect(thighs.freezeDays(Day(2026, 12, 14)), [Day(2026, 12, 17)]);
    });

    test('adds up counts, scaled, and rounds them up to whole ones', () {
      final lines = buildShoppingLines([
        src('eggs', q: 2),
        src('large egg', q: 1, factor: 2, recipe: 'Omelette'),
        src('garlic', q: 3, unit: 'clove'),
        src('garlic', q: 2, max: 3, unit: 'clove', recipe: 'Omelette'),
        src('lemon', q: 0.5),
        src('lemon', q: 0.5, recipe: 'Omelette'),
        src('red onion', q: 0.5),
      ]);
      expect(line(lines, 'egg').name, 'Eggs');
      expect(line(lines, 'egg').amountText, '4');
      // A range counts its upper end.
      expect(line(lines, 'garlic').amountText, '6 cloves');
      expect(line(lines, 'lemon').amountText, '1');
      expect(line(lines, 'red onion').amountText, '1');
    });

    test('a unit behind a size word is the unit, not part of the name', () {
      // The parser only takes a unit straight after the number.
      final lines = buildShoppingLines([
        src('large bunch fresh thyme', q: 1),
        src('thyme', q: 1, unit: 'bunch', recipe: 'Soup'),
        src('small heads garlic', q: 2),
        src('garlic', q: 3, unit: 'clove'),
        src('Large Bunch of Cilantro', q: 1),
        src('large eggs', q: 2),
        src('medium can (15 oz) black beans', q: 1),
        src('large bunch', q: 1), // nothing after it: left alone
        // Saved before "bulb" was a unit.
        src('bulb of fennel', q: 1),
        src('t bone steak', q: 1), // one letter: not a teaspoon
      ]);
      expect(line(lines, 'thyme').amountText, '2 bunches');
      expect(line(lines, 'thyme').sources.first.amountText, '1 bunch');
      expect(line(lines, 'garlic').amountText, '2 heads + 3 cloves');
      expect(line(lines, 'cilantro').amountText, '1 bunch');
      expect(line(lines, 'egg').amountText, '2');
      expect(line(lines, 'black bean').amountText, '1 can');
      expect(line(lines, 'black bean').aisle, Aisle.pantry);
      expect(line(lines, 'bunch').amountText, '1');
      expect(line(lines, 'fennel').amountText, '1 bulb');
      expect(line(lines, 'fennel').aisle, Aisle.produce);
      expect(line(lines, 't bone steak').amountText, '1');
    });

    test('weights and volumes convert; counts stay apart', () {
      final lines = buildShoppingLines([
        src('butter', q: 3, unit: 'tbsp'),
        src('butter', q: 1 / 3, unit: 'cup'),
        src('shrimp', q: 8, unit: 'oz'),
        src('large shrimp', q: 1, unit: 'lb'),
        src('spaghetti', q: 200, unit: 'g'),
        src('spaghetti', q: 12, unit: 'oz'),
        src('cheddar', q: 4, unit: 'slice'),
        src('shredded cheddar', q: 1, unit: 'cup'),
        src('sesame oil', q: 1, unit: 'tbsp'),
        src('sesame oil', q: 1, unit: 'tsp'),
        src('olive oil', q: 2, unit: 'tbsp', factor: 0.5),
      ]);
      // 3 tbsp + ⅓ cup = 0.52 cup.
      expect(line(lines, 'butter').amountText, '½ cup');
      expect(line(lines, 'shrimp').amountText, '1½ lb');
      // Metric when any recipe used it: 200 g + 340.2 g.
      expect(line(lines, 'spaghetti').amountText, '541 g');
      expect(line(lines, 'cheddar').amountText, '4 slices + 1 cup');
      expect(line(lines, 'sesame oil').amountText, '1⅓ tbsp');
      expect(line(lines, 'olive oil').amountText, '1 tbsp');
    });

    test('big spoonfuls move up a size; amounts round to ¼ ⅓ ½ ⅔ ¾', () {
      final lines = buildShoppingLines([
        for (final q in <double>[5, 3, 3, 2, 2, 3, 3])
          src('olive oil', q: q, unit: 'tbsp'),
        for (final q in <double>[0.5, 3, 1, 1, 1, 2])
          src('ground cumin', q: q, unit: 'tsp'),
        src('oregano', q: 4, unit: 'tsp'),
        src('paprika', q: 2, unit: 'tsp'),
        src('feta', q: 20, unit: 'oz'),
        src('cheddar', q: 1, unit: 'cup'),
        src('cheddar', q: 2, unit: 'tbsp'),
      ]);
      // 21 tbsp = 1.31 cups.
      expect(line(lines, 'olive oil').amountText, '1⅓ cups');
      // 8½ tsp = 2.83 tbsp.
      expect(line(lines, 'ground cumin').amountText, '3 tbsp');
      expect(line(lines, 'oregano').amountText, '1⅓ tbsp');
      expect(line(lines, 'paprika').amountText, '2 tsp');
      expect(line(lines, 'feta').amountText, '1¼ lb');
      // 1⅛ cups, up to the next fraction a cup measure has.
      expect(line(lines, 'cheddar').amountText, '1¼ cups');
    });

    test('a line without amounts, optional lines, salt and pepper', () {
      final lines = buildShoppingLines([
        src('salt and pepper'),
        src('salt', q: 1, unit: 'tsp', recipe: 'Soup'),
        src('chives', optional: true),
        src('grated parmesan', q: 0.25, unit: 'cup', optional: true),
        src('parmesan', q: 0.25, unit: 'cup', recipe: 'Soup'),
      ]);
      expect(line(lines, 'salt').amountText, '1 tsp');
      expect(line(lines, 'black pepper').amountText, '');
      expect(line(lines, 'black pepper').recipeTitles, ['Chili']);
      expect(line(lines, 'salt').recipeTitles, ['Chili', 'Soup']);
      expect(line(lines, 'chive').optional, isTrue);
      expect(line(lines, 'chive').name, 'Chives');
      expect(line(lines, 'parmesan').optional, isFalse);
      expect(line(lines, 'parmesan').amountText, '½ cup');
    });

    test('staples by default, and the owner choices win', () {
      final sources = [
        src('salt', q: 1, unit: 'tsp'),
        src('olive oil', q: 1, unit: 'tbsp'),
        src('tahini', q: 0.25, unit: 'cup'),
        src('tofu', q: 1, unit: 'lb'),
      ];
      var lines = buildShoppingLines(sources);
      expect(line(lines, 'salt').staple, isTrue);
      expect(line(lines, 'olive oil').staple, isTrue);
      expect(line(lines, 'tahini').staple, isFalse);
      expect(line(lines, 'tofu').aisle, Aisle.produce);

      lines = buildShoppingLines(
        sources,
        prefs: const {
          'olive oil': ShoppingPref(staple: false),
          'tahini': ShoppingPref(staple: true),
          'tofu': ShoppingPref(aisle: Aisle.dairy),
        },
      );
      expect(line(lines, 'olive oil').staple, isFalse);
      expect(line(lines, 'tahini').staple, isTrue);
      expect(line(lines, 'tofu').aisle, Aisle.dairy);
    });

    test('sorted by aisle, then name; sources by day', () {
      final lines = buildShoppingLines([
        src('spaghetti', q: 1, unit: 'lb'),
        src('onion', q: 1, recipe: 'Soup', day: _tue.add(2)),
        src('ground beef', q: 1, unit: 'lb'),
        src('carrots', q: 2),
        src('onion', q: 1, recipe: 'Chili', day: _tue),
        src('eggs', q: 2, slot: MealSlot.breakfast, recipe: 'Omelette'),
      ]);
      expect(lines.map((l) => l.key), [
        'carrot',
        'onion',
        'ground beef',
        'egg',
        'spaghetti',
      ]);
      expect(line(lines, 'onion').recipeTitles, ['Chili', 'Soup']);
      expect(line(lines, 'onion').amountText, '2');
    });
  });
}
