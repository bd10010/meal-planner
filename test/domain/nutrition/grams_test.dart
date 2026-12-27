import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/ingredients/ingredient_line_parser.dart';
import 'package:meal_planner/domain/nutrition/food.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/grams.dart';

const oz = 28.3495;
const lb = 453.592;
const cupMl = 236.588;
const tbspMl = 14.7868;
const tspMl = 4.92892;

Food food(String id) => foodById(id)!;

/// A typed ingredient line, through the real parser, then [measure].
Measured? line(String text) {
  final l = parseIngredientLine(text)! as IngredientLine;
  final q = l.quantity;
  if (q == null) return null;
  return measure(
    name: l.name,
    quantity: l.quantityMax == null ? q : (q + l.quantityMax!) / 2,
    unit: l.unit,
    note: l.note,
  );
}

/// [text]'s food id and grams.
(String, double)? idAndGrams(String text) {
  final m = line(text);
  return m == null ? null : (m.food.id, m.grams);
}

Matcher about(String id, double grams) => isA<(String, double)>()
    .having((r) => r.$1, 'food', id)
    .having((r) => r.$2, 'grams', closeTo(grams, 0.01));

void main() {
  group('weights and volumes', () {
    test('a weight is as bought, less the trim', () {
      final t = food('bone-in chicken thigh');
      expect(
        idAndGrams('1 lb bone-in chicken thighs'),
        about(t.id, lb * t.trim),
      );
      expect(idAndGrams('500 g ground beef'), about('ground beef', 500));
    });

    test('a volume goes through grams per cup', () {
      expect(idAndGrams('1 cup flour'), about('flour', 125));
      final oil = food('olive oil').gramsPerCup!;
      expect(
        idAndGrams('2 tbsp olive oil'),
        about('olive oil', 2 * tbspMl / cupMl * oil),
      );
    });

    test('pinch, dash and handful', () {
      final salt = food('salt').gramsPerCup!;
      expect(
        idAndGrams('a pinch of salt'),
        about('salt', tspMl / 16 / cupMl * salt),
      );
      expect(
        idAndGrams('1 handful spinach'),
        about('spinach', food('spinach').gramsPerCup! / 2),
      );
    });

    test('a range counts as its middle', () {
      expect(idAndGrams('2-3 cloves garlic'), about('garlic', 7.5));
    });

    test('no grams per cup: not counted', () {
      expect(line('2 cups pork shoulder'), isNull);
    });
  });

  group('count units', () {
    test("the food's own units", () {
      expect(idAndGrams('3 cloves garlic'), about('garlic', 9));
      expect(idAndGrams('2 sticks butter'), about('butter', 226));
      expect(idAndGrams('1 can black beans'), about('black beans', 260));
    });

    test('another word for the unit ("packet" for a package)', () {
      expect(idAndGrams('1 package yeast'), about('yeast', 7));
      expect(idAndGrams('2 packets gelatin'), about('gelatin', 14));
    });

    test('a weight in the note wins, as bought', () {
      expect(
        idAndGrams('1 (14 oz) can diced tomatoes'),
        about('canned tomatoes', 14 * oz),
      );
      expect(
        idAndGrams('1 (15 oz) can black beans, drained'),
        about('black beans', 15 * oz * 0.65),
      );
      expect(
        idAndGrams('2 (15-ounce) cans chickpeas'),
        about('chickpeas', 2 * 15 * oz * 0.65),
      );
    });

    test('a package size the parser left in the name', () {
      expect(
        idAndGrams('1 15-ounce can black beans'),
        about('black beans', 15 * oz * 0.65),
      );
      expect(
        idAndGrams('1 28 oz can crushed tomatoes'),
        about('canned tomatoes', 28 * oz),
      );
    });

    test('a size before the unit belongs to the unit', () {
      expect(idAndGrams('1 large bunch fresh thyme'), about('thyme', 21));
    });

    test("can, jar, box, bag: the food's package", () {
      final salsa = food('salsa');
      expect(idAndGrams('1 jar salsa'), about('salsa', salsa.packageGrams!));
      expect(idAndGrams('1 box spaghetti'), about('pasta', lb));
    });

    test('a can switches to the canned food', () {
      expect(idAndGrams('1 can corn'), about('canned corn', 280));
      expect(idAndGrams('1 can tomatoes'), about('canned tomatoes', 411));
    });

    test('a piece or fillet is one item when the food has no unit for it', () {
      expect(food('chicken thigh').units, isEmpty);
      expect(idAndGrams('2 pieces chicken thigh'), about('chicken thigh', 220));
      expect(idAndGrams('1 head fennel'), about('fennel', 234));
    });

    test('inches of ginger', () {
      expect(idAndGrams('1 (2-inch) piece ginger'), about('ginger', 12));
    });

    test('a sprig with nothing else is 1 g', () {
      expect(idAndGrams('2 sprigs oregano'), about('dried oregano', 2));
      expect(idAndGrams('2 sprigs thyme'), about('thyme', 1));
    });

    test('a slice of something without slices: not counted', () {
      expect(line('2 slices onion'), isNull);
    });

    test('"plus" in the note is more, not the size', () {
      expect(
        idAndGrams('1 can coconut milk, plus 12 tbsp water'),
        about('coconut milk', 382),
      );
    });
  });

  group('plain counts', () {
    test('the weight of one', () {
      expect(idAndGrams('2 eggs'), about('egg', 100));
      expect(idAndGrams('1 onion, chopped'), about('onion', 110));
    });

    test('a size word', () {
      expect(idAndGrams('1 large onion'), about('onion', 150));
      expect(idAndGrams('8 small tortillas'), about('flour tortilla', 8 * 32));
      expect(idAndGrams('3 extra-large eggs'), about('egg', 3 * 56));
      expect(idAndGrams('2 medium eggs'), about('egg', 88));
      // Not a size for potatoes' table: the usual one.
      expect(idAndGrams('2 medium potatoes'), about('potato', 2 * 213));
    });

    test("a word of the name that's one of the food's units", () {
      expect(idAndGrams('2 ears corn'), about('corn', 204));
      expect(idAndGrams('3 strips bacon'), about('bacon', 84));
      expect(idAndGrams('1 inch ginger'), about('ginger', 6));
      expect(idAndGrams('1-inch piece ginger'), about('ginger', 6));
      expect(idAndGrams('2 celery ribs'), about('celery', 80));
      expect(idAndGrams('1 lemon wedge'), about('lemon', 7));
      expect(idAndGrams('6 basil leaves'), about('basil', 3));
    });

    test('a weight in the note: of one item, or of them all', () {
      final salmon = food('salmon');
      expect(salmon.gramsEach, closeTo(6 * oz, 1));
      expect(
        idAndGrams('2 (6 oz) salmon fillets'),
        about('salmon', 2 * 6 * oz),
      );
      expect(
        idAndGrams('4 boneless chicken thighs (about 1 1/2 lb)'),
        about('chicken thigh', 1.5 * lb),
      );
      expect(
        idAndGrams('2 salmon fillets (6 oz each)'),
        about('salmon', 12 * oz),
      );
      expect(
        idAndGrams('3 bell peppers (1 lb total)'),
        about('bell pepper', lb * 0.82),
      );
      expect(
        idAndGrams('1/2 onion (about 2 oz)'),
        about('onion', 2 * oz * 0.9),
      );
    });

    test('nothing to go by: not counted', () {
      expect(line('1 pork shoulder'), isNull);
      expect(line('2 fenugreek threads'), isNull);
    });
  });

  group('calibration (1h session 2)', () {
    test('lasagna noodles and sheets by the piece', () {
      expect(idAndGrams('12 lasagna noodles'), about('pasta', 12 * 22));
      expect(idAndGrams('9 lasagna sheets'), about('pasta', 9 * 16));
    });

    test('choy sum by the stem, baby bok choy by its size', () {
      expect(idAndGrams('5 stems choy sum'), about('bok choy', 125));
      expect(idAndGrams('2 baby bok choy'), about('bok choy', 240));
    });

    test('oil to fry in: a quarter is eaten, at most 60 g; all of it paid', () {
      final oil = food('olive oil');
      final half = line('1/2 cup olive oil for frying')!;
      final grams = 0.5 * oil.gramsPerCup!;
      expect(half.grams, closeTo(grams, 0.01));
      expect(half.kcal, closeTo(oil.kcal * grams * fryingShare / 100, 0.01));
      expect(half.cents, closeTo(oil.centsFor(grams), 0.001));

      final deep = line('6 cups vegetable oil, for deep frying')!;
      expect(deep.grams * deep.eaten, closeTo(fryingMaxGrams, 0.001));

      final dredge = line('1 cup flour, for dredging')!;
      expect(dredge.eaten, fryingShare);
      expect(line('2 tbsp olive oil')!.eaten, 1);
    });
  });

  group('calibration (1h session 3)', () {
    test('a second measure after a slash is not a count (RecipeTin Eats)', () {
      expect(
        idAndGrams('350 g/12 oz chicken thigh (skinless boneless, sliced)'),
        about('chicken thigh', 350),
      );
      expect(
        idAndGrams('1 lb / 500g beef mince (ground beef)'),
        about('ground beef', lb),
      );
      expect(
        idAndGrams('400 g/14oz coconut milk (full fat)'),
        about('coconut milk', 400),
      );
    });

    test('a weighed can is canned food of that weight', () {
      final c = food('canned tomatoes');
      expect(
        idAndGrams('400g can chopped tomatoes'),
        about('canned tomatoes', 400 * c.trim),
      );
      expect(
        idAndGrams('2 x 400g tins chopped tomatoes'),
        about('canned tomatoes', 800 * c.trim),
      );
    });

    test('a heaped teaspoon is still a teaspoon', () {
      final m = line('1 heaped tsp hot chilli powder')!;
      expect(m.food.id, 'chili powder');
      expect(m.grams, closeTo(tspMl / cupMl * m.food.gramsPerCup!, 0.01));
    });

    test('stock cubes by the cube, leaves by the leaf', () {
      expect(idAndGrams('2 beef bouillon cubes'), about('bouillon cube', 8));
      expect(idAndGrams('1 beef stock cube'), about('bouillon cube', 4));
      expect(idAndGrams('6 kaffir lime leaves'), about('lime leaf', 2.4));
      expect(
        idAndGrams('2 Japanese eggplants'),
        about('japanese eggplant', 300),
      );
      expect(
        idAndGrams('1 3oz. block ramen noodles'),
        about('instant ramen', 3 * oz),
      );
    });

    test('a count of more than 5 kg is a misread weight: not counted', () {
      // As if "350 g/12 oz" had been read as 350 thighs (38.5 kg).
      expect(
        measure(name: 'chicken thighs', quantity: 350, note: '12 oz'),
        isNull,
      );
      expect(measure(name: 'chicken thighs', quantity: 8), isNotNull);
      // A real weight that large still counts.
      expect(
        measure(name: 'pork shoulder', quantity: 12, unit: 'lb'),
        isNotNull,
      );
    });
  });

  group('splitUnitFromName', () {
    test('a package size and a unit', () {
      expect(splitUnitFromName('15-ounce can black beans'), (
        name: 'black beans',
        unit: 'can',
        size: '15-ounce',
      ));
      expect(splitUnitFromName('8-oz salmon fillet'), (
        name: 'salmon fillet',
        unit: null,
        size: '8-oz',
      ));
      expect(splitUnitFromName('large bunch of cilantro'), (
        name: 'cilantro',
        unit: 'bunch',
        size: null,
      ));
    });

    test('neither: null', () {
      expect(splitUnitFromName('large egg'), isNull);
      expect(splitUnitFromName('can'), isNull);
      expect(splitUnitFromName('t bone steak'), isNull);
    });
  });
}
