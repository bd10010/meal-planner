import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/ingredients/ingredient_line_parser.dart';

IngredientLine ing(String line) => parseIngredientLine(line)! as IngredientLine;

void main() {
  group('quantities', () {
    test('whole, decimal, comma decimal', () {
      expect(ing('3 eggs').quantity, 3);
      expect(ing('0.5 cup milk').quantity, 0.5);
      expect(ing('1,5 l water').quantity, 1.5);
    });

    test('fractions: typed, mixed, unicode, glued unicode', () {
      expect(ing('1/2 cup sugar').quantity, 0.5);
      expect(ing('1 1/2 cups flour').quantity, 1.5);
      expect(ing('½ cup sugar').quantity, 0.5);
      expect(ing('1½ cups flour').quantity, 1.5);
      expect(ing('1 ½ cups flour').quantity, 1.5);
      expect(ing('2⅓ cups stock').quantity, closeTo(2.333, 0.001));
      expect(ing('1⁄4 tsp salt').quantity, 0.25);
    });

    test('ranges with -, – and "to"', () {
      final a = ing('2-3 cloves garlic, minced');
      expect((a.quantity, a.quantityMax), (2, 3));
      final b = ing('2 – 3 tbsp olive oil');
      expect((b.quantity, b.quantityMax), (2, 3));
      final c = ing('2 to 3 tbsp olive oil');
      expect(
        (c.quantity, c.quantityMax, c.unit, c.name),
        (2, 3, 'tbsp', 'olive oil'),
      );
    });

    test('a bulb is a unit (fennel, garlic)', () {
      final a = ing('1 bulb of fennel, tops removed');
      expect((a.quantity, a.unit, a.name), (1, 'bulb', 'fennel'));
      final b = ing('2 bulbs garlic');
      expect((b.quantity, b.unit, b.name), (2, 'bulb', 'garlic'));
    });

    test('"a" or "an" before a unit means one', () {
      final a = ing('a pinch of salt');
      expect((a.quantity, a.unit, a.name), (1, 'pinch', 'salt'));
      // ...but not before an ordinary word.
      final b = ing('a few sprigs of thyme');
      expect((b.quantity, b.name), (null, 'a few sprigs of thyme'));
    });
  });

  group('units', () {
    test('words, plurals, abbreviations with dots', () {
      expect(ing('2 cups rice').unit, 'cup');
      expect(ing('1 cup rice').unit, 'cup');
      expect(ing('2 Tablespoons butter').unit, 'tbsp');
      expect(ing('1 lb. ground beef').unit, 'lb');
      expect(ing('1 lb. ground beef').name, 'ground beef');
      expect(ing('8 oz cream cheese').unit, 'oz');
    });

    test('capital T is tablespoon, small t is teaspoon', () {
      expect(ing('2 T butter').unit, 'tbsp');
      expect(ing('1 t salt').unit, 'tsp');
    });

    test('a unit glued to the number', () {
      final a = ing('200g spaghetti');
      expect((a.quantity, a.unit, a.name), (200, 'g', 'spaghetti'));
      expect(ing('500ml stock').unit, 'ml');
    });

    test('two-word unit', () {
      final a = ing('4 fl oz cream');
      expect((a.unit, a.name), ('floz', 'cream'));
    });

    test('"of" after the unit is dropped', () {
      expect(ing('2 cups of flour').name, 'flour');
    });

    test('no unit: the rest is the name', () {
      final a = ing('1 large onion, diced');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, null, 'large onion', 'diced'),
      );
    });
  });

  // Lines from real pages (RecipeTin Eats, BBC Good Food) found in 1h's
  // calibration: "350 g/12 oz chicken thigh" was 350 thighs.
  group('a second measure, package sizes, heaped spoons', () {
    test('the same amount in other units after a slash goes to the note', () {
      final a = ing('1 lb / 500g beef mince (ground beef)');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, 'lb', 'beef mince', '500g, ground beef'),
      );
      final b = ing('12 oz / 360g beef fillet, flank or rump');
      expect((b.quantity, b.unit, b.name), (12, 'oz', 'beef fillet'));
      expect(b.note, '360g, flank or rump');
      final c = ing('400 g / 13 oz spaghetti (dried)');
      expect((c.quantity, c.unit, c.name), (400, 'g', 'spaghetti'));
      final d = ing('1 1/2 cups / 375 ml milk');
      expect(
        (d.quantity, d.unit, d.name, d.note),
        (1.5, 'cup', 'milk', '375 ml'),
      );
    });

    test('a unit written against the slash', () {
      final a = ing('400 g/14oz coconut milk (full fat)');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (400, 'g', 'coconut milk', '14oz, full fat'),
      );
      final b = ing('350 g/12 oz chicken thigh');
      expect((b.quantity, b.unit, b.name), (350, 'g', 'chicken thigh'));
      final c = ing('500g/1lb pork mince');
      expect(
        (c.quantity, c.unit, c.name, c.note),
        (500, 'g', 'pork mince', '1lb'),
      );
    });

    test('a weight before a can is the size of one can', () {
      final a = ing('400g can chopped tomatoes');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, 'can', 'chopped tomatoes', '400g'),
      );
      final b = ing('410 g tin red kidney beans, drained');
      expect(
        (b.quantity, b.unit, b.name, b.note),
        (1, 'can', 'red kidney beans', '410 g, drained'),
      );
      final c = ing('800g / 28 oz can crushed tomato (or tomato passata)');
      expect((c.quantity, c.unit, c.name), (1, 'can', 'crushed tomato'));
      expect(c.note, '800g, 28 oz, or tomato passata');
      // A weight of food is still a weight.
      final d = ing('500g lean minced beef');
      expect((d.quantity, d.unit, d.name), (500, 'g', 'lean minced beef'));
    });

    test('"2 x 400g tins" is two cans of 400 g', () {
      final a = ing('2 x 400g tins chopped tomatoes');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (2, 'can', 'chopped tomatoes', '400g'),
      );
      final b = ing('2 x 400 g cans chickpeas, drained');
      expect((b.quantity, b.unit, b.name), (2, 'can', 'chickpeas'));
      expect(b.note, '400 g, drained');
    });

    test('heaped and level spoons keep their unit', () {
      final a = ing('1 heaped tsp hot chilli powder');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, 'tsp', 'hot chilli powder', 'heaped'),
      );
      final b = ing('2 level tbsp plain flour');
      expect(
        (b.quantity, b.unit, b.name, b.note),
        (2, 'tbsp', 'plain flour', 'level'),
      );
      // Not before an ordinary word.
      expect(ing('1 generous handful spinach').unit, 'handful');
      expect(ing('2 scant cups sugar').unit, 'cup');
    });

    test('a slash that is not a second measure stays', () {
      final a = ing('2 tbsp cornstarch / cornflour');
      expect((a.unit, a.name), ('tbsp', 'cornstarch / cornflour'));
      final b = ing('1 cup heavy / thickened cream');
      expect((b.unit, b.name), ('cup', 'heavy / thickened cream'));
    });
  });

  group('names and notes', () {
    test('comma starts a note', () {
      final a = ing('1½ cups flour, sifted');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1.5, 'cup', 'flour', 'sifted'),
      );
    });

    test('a comma after describing words only stays in the name (L-056)', () {
      final a = ing('1 lb boneless, skinless chicken thighs');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, 'lb', 'boneless, skinless chicken thighs', null),
      );
      final b = ing(
        '2 boneless, skinless chicken breasts, cut into 1-inch pieces',
      );
      expect(
        (b.quantity, b.name, b.note),
        (2, 'boneless, skinless chicken breasts', 'cut into 1-inch pieces'),
      );
      expect(
        ing('4 bone-in or boneless, skin-on chicken thighs').name,
        'bone-in or boneless, skin-on chicken thighs',
      );
      final c = ing('1 large, ripe avocado, pitted and diced');
      expect((c.name, c.note), ('large, ripe avocado', 'pitted and diced'));
      final d = ing('fresh, cracked black pepper to taste');
      expect((d.name, d.note), ('fresh, cracked black pepper', 'to taste'));
      // Near misses (L-029): a food before the comma still ends the name.
      final e = ing('2 large eggs, beaten');
      expect((e.name, e.note), ('large eggs', 'beaten'));
      final f = ing('1 lb chicken, cut into pieces');
      expect((f.name, f.note), ('chicken', 'cut into pieces'));
      final g = ing('Salt, to taste');
      expect((g.name, g.note), ('Salt', 'to taste'));
      // Describing words alone: nothing is lost.
      expect(ing('fresh, chopped').name, 'fresh, chopped');
    });

    test('package size in parentheses after the quantity', () {
      final a = ing('1 (14.5 oz) can diced tomatoes');
      expect(
        (a.quantity, a.unit, a.name, a.note),
        (1, 'can', 'diced tomatoes', '14.5 oz'),
      );
    });

    test('parentheses later become notes', () {
      final a = ing('1 cup (240 ml) milk');
      expect((a.unit, a.name, a.note), ('cup', 'milk', '240 ml'));
    });

    test('"to taste" and no quantity', () {
      final a = ing('salt and pepper to taste');
      expect(
        (a.quantity, a.name, a.note),
        (null, 'salt and pepper', 'to taste'),
      );
      expect(ing('Salt').name, 'Salt');
    });

    test('optional, in every spelling', () {
      for (final line in [
        '1 tsp chili flakes (optional)',
        '1 tsp chili flakes, optional',
        'optional: 1 tsp chili flakes',
      ]) {
        final a = ing(line);
        expect(a.optional, isTrue, reason: line);
        expect(
          (a.quantity, a.unit, a.name),
          (1, 'tsp', 'chili flakes'),
          reason: line,
        );
      }
      expect(ing('1 tsp chili flakes').optional, isFalse);
    });

    test('bullets are stripped, the raw line is kept', () {
      final a = ing('  • 2 cups rice  ');
      expect((a.quantity, a.name, a.raw), (2, 'rice', '• 2 cups rice'));
      expect(ing('▢ 1 tbsp soy sauce').name, 'soy sauce');
    });

    test('nothing is lost when a line makes no sense', () {
      expect(ing('Juice of 1 lemon').name, 'Juice of 1 lemon');
      expect(ing('2 cups').name, '2 cups');
    });
  });

  group('headings and blocks', () {
    test('a line ending in a colon is a heading', () {
      expect(
        (parseIngredientLine('For the sauce:') as HeadingLine).name,
        'Sauce',
      );
      expect(
        (parseIngredientLine('MARINADE:') as HeadingLine).name,
        'Marinade',
      );
      expect((parseIngredientLine('Topping:') as HeadingLine).name, 'Topping');
    });

    test('blank lines are skipped', () {
      final lines = parseIngredientLines(
        '2 eggs\n\n   \nFor the glaze:\n1 cup sugar\n',
      );
      expect(lines, hasLength(3));
      expect(lines[1], isA<HeadingLine>());
      expect(parseIngredientLine('   '), isNull);
    });
  });
}
