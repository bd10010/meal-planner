import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/importers/photo_recipe_parser.dart';
import 'package:meal_planner/importers/recipe_page_text.dart';
import 'package:meal_planner/importers/recipe_parser.dart';

var _n = 0;
ImportedRecipe? parse(List<OcrPage> pages) =>
    PhotoRecipeParser(newId: () => 'id${_n++}').parse(pages);

/// What text recognition read on a drawn page, its slips included: Windows'
/// (D-355), and Android's own as `mlkit_…` (D-356).
List<OcrPage> photo(String name) => [
  for (final p
      in jsonDecode(
            File('test/fixtures/recipe_photos/$name.json').readAsStringSync(),
          )
          as List)
    OcrPage.fromJson((p as Map).cast<String, Object?>()),
];

/// A line of [text] at ([x], [y]), 10 px per letter and 20 px high.
OcrLine at(double x, double y, String text, {double height = 20}) => OcrLine(
  text,
  left: x,
  top: y,
  right: x + text.length * height / 2,
  bottom: y + height,
);

/// One column of lines, 30 px apart.
OcrPage column(List<String> lines) =>
    OcrPage([for (final (i, l) in lines.indexed) at(50, 50 + 30.0 * i, l)]);

List<String> text(List<OcrPage> pages) => recipeTextOfPages(pages).split('\n');

List<String> ingredients(ImportedRecipe r) => [
  for (final i in r.draft.ingredients) i.rawText,
];

List<String> steps(ImportedRecipe r) => [for (final s in r.draft.steps) s.text];

void main() {
  group('whole pages, as really read', () {
    test('a crooked cookbook page: ingredients beside numbered steps', () {
      final r = parse(photo('cookbook'))!;
      final d = r.draft;
      expect(r.complete, isTrue);
      expect(d.title, 'Smoky Chickpea Stew');
      expect(d.sourceType, RecipeSource.photo);
      expect((d.servings, d.prepMinutes, d.cookMinutes), (4, 15, 40));
      expect(d.description, startsWith('This is the stew I make'));
      expect(ingredients(r), [
        '2 tablespoons olive oil',
        '1 large yellow onion, finely chopped',
        '4 garlic cloves, minced',
        '1 1/2 teaspoons smoked paprika',
        '1/2 teaspoon ground cumin',
        '2 (15-ounce) cans chickpeas, drained and rinsed',
        '1 (14-ounce) can crushed tomatoes',
        '3 cups vegetable broth',
        'Kosher salt and freshly ground black pepper',
        '5 ounces baby spinach',
        'Crusty bread, for serving',
      ]);
      expect(steps(r), hasLength(4));
      expect(
        steps(r)[1],
        'Stir in the garlic, paprika and cumin and cook until fragrant, '
        'about 1 minute.',
      );
      expect(steps(r).last, endsWith('Serve with the bread.'));
      expect(d.notes, isNull);
    });

    test('ingredients in two columns, then paragraphs across the page', () {
      final r = parse(photo('magazine'))!;
      expect(r.draft.title, 'Lemon Ricotta Pancakes');
      expect((r.draft.servings, r.draft.totalMinutes), (12, 25));
      expect(ingredients(r), [
        '1 1/2 cups all-purpose flour',
        '2 tsp baking powder',
        '1/4 tsp salt',
        '2 tbsp sugar',
        '1 cup ricotta',
        '3/4 cup milk',
        '3 eggs, separated',
        '1 lemon, zested and juiced',
        'Butter, for frying',
        'Maple syrup, to serve',
      ]);
      expect(steps(r), hasLength(4));
      expect(steps(r)[2], contains('Drop in 3 tablespoons of batter'));
      expect(r.draft.notes, contains('Leftover pancakes freeze well.'));
    });

    test('a recipe card without headings', () {
      final r = parse(photo('card'))!;
      expect(ingredients(r), [
        '3 ripe bananas',
        '1/3 C melted butter',
        '3/4 C sugar',
        '1 egg, beaten',
        '1 tsp vanilla',
        '1 tsp baking soda',
        'pinch of salt',
        '1 1/2 C flour',
      ]);
      expect(steps(r), hasLength(2));
      expect(steps(r).last, contains('Bake at 350°F for 1 hour.'));
    });

    test("a screenshot of a site: the clock, buttons and labels", () {
      final r = parse(photo('screenshot'))!;
      final d = r.draft;
      expect(d.title, 'One-Pan Garlic Butter Chicken Thighs');
      expect((d.servings, d.prepMinutes, d.cookMinutes), (4, 10, 30));
      expect(ingredients(r), hasLength(7));
      expect(
        ingredients(r).first,
        '8 bone-in, skin-on chicken thighs (about 3 pounds)',
      );
      expect(steps(r), hasLength(4));
      expect(steps(r).first, startsWith('Preheat the oven to 425°F. Pat'));
    });

    test('two pages, no headings, amounts and step numbers in columns of '
        'their own', () {
      final r = parse([...photo('ragu1'), ...photo('ragu2')])!;
      final d = r.draft;
      expect(d.title, startsWith('Weeknight Beef Rag'));
      expect(d.servings, 6);
      expect(d.description, startsWith('My mother simmers hers'));
      expect(ingredients(r), hasLength(11));
      expect(ingredients(r)[3], '1 lb ground beef');
      expect(ingredients(r)[8], '1 lb rigatoni');
      expect(d.ingredients.last.groupName, 'Topping');
      expect(steps(r), hasLength(5));
      // Over the page, in the middle of a word.
      expect(
        steps(r)[2],
        endsWith(
          'from time to time, until the sauce is thick and glossy. Fish out '
          'the thyme.',
        ),
      );
      expect(steps(r)[3], startsWith('Meanwhile, cook the rigatoni'));
    });
  });

  group("the same pages, as Android's own recognition read them (D-356)", () {
    List<String> doubted(ImportedRecipe r) => doubtfulAmounts(ingredients(r));

    test('cookbook: small fractions', () {
      final r = parse(photo('mlkit_cookbook'))!;
      expect(ingredients(r), [
        '2 tablespoons olive oil',
        '1 large yellow onion, finely chopped',
        '4 garlic cloves, minced',
        '1 1/2 teaspoons smoked paprika',
        '1/2 teaspoon ground cumin',
        '2 (15-ounce) cans chickpeas, drained and rinsed',
        '1 (14-ounce) can crushed tomatoes',
        '3 cups vegetable broth',
        'Kosher salt and freshly ground black pepper',
        '5 ounces baby spinach',
        'Crusty bread, for serving',
      ]);
      expect(steps(r), hasLength(4));
      expect(doubted(r), isEmpty);
    });

    test('screenshot: bullets and a number that were not read', () {
      final r = parse(photo('mlkit_screenshot'))!;
      expect(ingredients(r), [
        '8 bone-in, skin-on chicken thighs (about 3 pounds)',
        '2 tablespoons unsalted butter, softened',
        '6 cloves garlic, minced',
        'teaspoon Italian seasoning',
        '1/2 cup low-sodium chicken broth',
        'Juice of 1 lemon',
        'fresh parsley, chopped, for garnish',
      ]);
      expect(doubted(r), ['teaspoon Italian seasoning']);
      expect(steps(r), hasLength(4));
    });

    test('magazine: amounts that could be anything are named', () {
      final r = parse(photo('mlkit_magazine'))!;
      expect((r.draft.servings, r.draft.totalMinutes), (12, 25));
      expect(ingredients(r), hasLength(10));
      expect(ingredients(r)[7], '1 lemon, zested and juiced');
      expect(doubted(r), ['4 tsp salt', 'A cup milk']);
    });

    test('card', () {
      final r = parse(photo('mlkit_card'))!;
      expect(ingredients(r), hasLength(8));
      expect(ingredients(r)[3], '1 egg, beaten');
      expect(steps(r), hasLength(2));
    });

    test('two pages, a step number read wrong', () {
      final r = parse(photo('mlkit_ragu'))!;
      expect(ingredients(r), hasLength(11));
      expect(ingredients(r)[4], '1/4 cup tomato paste');
      expect(ingredients(r).last, '1/4 cup breadcrumbs, toasted');
      expect(steps(r), hasLength(5));
      expect(steps(r)[1], startsWith('Add the beef'));
      expect(steps(r)[2], endsWith('Fish out the thyme.'));
      expect(steps(r)[3], startsWith('Meanwhile, cook'));
      expect(steps(r)[4], startsWith('Toss the pasta'));
      expect(doubted(r), isEmpty);
    });
  });

  group('the rules', () {
    test('what only looks like a slip stays as it is (D-356)', () {
      const lines = [
        'V8 juice, to taste',
        '12 tbsp butter',
        '2 tsp cumin',
        '12 large eggs',
        '10 oz spinach',
      ];
      final read = text([
        column(['Ingredients', ...lines]),
      ]).skip(1).toList();
      expect(read, lines);
      expect(doubtfulAmounts(read), ['12 tbsp butter']);
      expect(
        text([
          column(['I make this one on Sundays.', 'Ingredients', '2 eggs']),
        ]).first,
        'I make this one on Sundays.',
      );
    });

    test('a measure on the next line belongs to its amount', () {
      expect(
        text([
          column([
            'Ingredients',
            '1 or 2 heaped',
            'teaspoons ground cumin',
            '1 onion',
          ]),
        ]).skip(1),
        ['1 or 2 heaped teaspoons ground cumin', '1 onion'],
      );
    });

    test('slips with only one meaning are put right; others stay', () {
      expect(
        text([
          column([
            'Ingredients',
            'l cup milk',
            'I/2 cup oats',
            '11/2 tsp salt',
            '21b beef',
            '11 oz dark chocolate',
            '12 eggs',
          ]),
        ]).skip(1),
        [
          '1 cup milk',
          '1/2 cup oats',
          '1 1/2 tsp salt',
          '2 lb beef',
          '11 oz dark chocolate',
          '12 eggs',
        ],
      );
      expect(
        text([
          column(['Method', '1. Bake at 4000F or 1800C with 1500 ml water.']),
        ]).last,
        '1. Bake at 400°F or 180°C with 1500 ml water.',
      );
    });

    test('a wrapped ingredient stays one; a capital starts the next', () {
      expect(
        text([
          column([
            'Ingredients',
            '2 tins of good chopped plum',
            'tomatoes',
            'Freshly ground black pepper',
            'Olive oil',
          ]),
        ]).skip(1),
        [
          '2 tins of good chopped plum tomatoes',
          'Freshly ground black pepper',
          'Olive oil',
        ],
      );
    });

    test('a number at the start of a wrapped line of a step is no new '
        'step', () {
      expect(
        text([
          column([
            'Method',
            '1. Fry the onions gently for about',
            '10 minutes, then put in the garlic',
            '2. Serve.',
          ]),
        ]).skip(1),
        [
          '1. Fry the onions gently for about 10 minutes, then put in the '
              'garlic',
          '2. Serve.',
        ],
      );
    });

    test('"1 Onion" in a list without a heading is an ingredient', () {
      final r = parse([
        column([
          '1 Onion, diced',
          '2 Carrots',
          '3 Potatoes',
          'Boil the lot in a big pot until it is all quite soft.',
        ]),
      ])!;
      expect(ingredients(r), ['1 Onion, diced', '2 Carrots', '3 Potatoes']);
      expect(steps(r), hasLength(1));
    });

    test('words cut at the end of a line: real hyphens stay', () {
      expect(
        text([
          column([
            'Method',
            '1. Stir the all-',
            'purpose flour into the but-',
            'ter until smooth.',
          ]),
        ]).last,
        '1. Stir the all-purpose flour into the butter until smooth.',
      );
    });

    test('a heading under two columns comes after both', () {
      final page = OcrPage([
        at(50, 50, 'Ingredients'),
        at(50, 80, '1 cup rice'),
        at(400, 80, '2 eggs'),
        at(50, 110, '1 tsp salt'),
        at(400, 110, '3 scallions'),
        at(50, 170, 'Method'),
        at(50, 200, 'Boil the rice. Fry the eggs. Put it all together.'),
      ]);
      expect(text([page]), [
        'Ingredients',
        '1 cup rice',
        '1 tsp salt',
        '2 eggs',
        '3 scallions',
        'Method',
        'Boil the rice. Fry the eggs. Put it all together.',
      ]);
    });

    test('overlapping screenshots: what both show is kept once', () {
      expect(
        text([
          column(['Ingredients', '1 cup rice', '2 eggs', '1 tsp salt']),
          column(['2 eggs', '1 tsp salt', '3 scallions']),
        ]),
        ['Ingredients', '1 cup rice', '2 eggs', '1 tsp salt', '3 scallions'],
      );
    });

    test('a printed web address is not the source', () {
      final r = parse([
        column([
          'Ingredients',
          '1 cup rice',
          '2 eggs',
          'Method',
          '1. Cook it.',
          'www.example.com',
        ]),
      ])!;
      expect(r.draft.sourceUrl, isNull);
      expect(r.draft.sourceType, RecipeSource.photo);
    });

    test('nothing to read, or not a recipe', () {
      expect(parse(const [OcrPage([])]), isNull);
      expect(
        parse([
          column(['12', 'ab']),
        ]),
        isNull,
      );
      final r = parse([
        column(['Closed on Mondays', 'Please ring the bell for service']),
      ])!;
      expect(r.complete, isFalse);
      expect(r.draft.notes, contains('Closed on Mondays'));
    });
  });
}
