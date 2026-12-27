import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/importers/html_text.dart';
import 'package:meal_planner/importers/iso_duration.dart';
import 'package:meal_planner/importers/links.dart';
import 'package:meal_planner/importers/recipe_parser.dart';
import 'package:meal_planner/importers/schema_recipe.dart';
import 'package:meal_planner/importers/tag_matching.dart';

void main() {
  group('isoDurationMinutes', () {
    test('reads the forms recipe sites use', () {
      expect(isoDurationMinutes('PT1H30M'), 90);
      expect(isoDurationMinutes('PT90M'), 90);
      expect(isoDurationMinutes('P0DT0H20M'), 20);
      expect(isoDurationMinutes('PT0.5H'), 30);
      expect(isoDurationMinutes('PT45M30S'), 46);
      expect(isoDurationMinutes('P1D'), 1440);
      expect(isoDurationMinutes('pt15m'), 15);
    });

    test('zero, blank and non-durations are unknown', () {
      expect(isoDurationMinutes('PT0M'), isNull);
      expect(isoDurationMinutes('PT0S'), isNull);
      expect(isoDurationMinutes(''), isNull);
      expect(isoDurationMinutes('20 minutes'), isNull);
      expect(isoDurationMinutes(null), isNull);
    });
  });

  group('firstWebLink', () {
    test('finds a pasted link', () {
      expect(
        firstWebLink(' https://www.budgetbytes.com/chili/ ').toString(),
        'https://www.budgetbytes.com/chili/',
      );
    });

    test("finds the link in what Chrome shares", () {
      expect(
        firstWebLink('Easy Chili Recipe https://site.com/chili?x=1').toString(),
        'https://site.com/chili?x=1',
      );
    });

    test('drops punctuation after the link', () {
      expect(
        firstWebLink('Try this (https://site.com/a).').toString(),
        'https://site.com/a',
      );
    });

    test('adds https to a bare address', () {
      expect(
        firstWebLink('allrecipes.com/recipe/23600').toString(),
        'https://allrecipes.com/recipe/23600',
      );
    });

    test('no link in plain text', () {
      expect(firstWebLink('2 cups flour'), isNull);
      expect(firstWebLink(''), isNull);
      expect(firstWebLink('hello.'), isNull);
    });

    test('siteName drops www', () {
      expect(siteName(Uri.parse('https://www.food.com/x')), 'food.com');
    });

    test('withHttps upgrades http and leaves the rest', () {
      expect(
        withHttps(Uri.parse('http://site.example/a?b=1')),
        Uri.parse('https://site.example/a?b=1'),
      );
      expect(
        withHttps(Uri.parse('https://site.example/a')),
        Uri.parse('https://site.example/a'),
      );
    });
  });

  group('cleanText', () {
    test('decodes entities, including names with digits', () {
      expect(cleanText('&frac14; cup oil'), '¼ cup oil');
      expect(cleanText('Mac &amp; cheese'), 'Mac & cheese');
      expect(cleanText('&#188; cup'), '¼ cup');
    });

    test('decodes entities encoded twice', () {
      expect(cleanText('Grandma&amp;#39;s pie'), "Grandma's pie");
      expect(cleanText('&amp;frac12; tsp'), '½ tsp');
    });

    test('turns paragraphs and list items into lines', () {
      expect(
        cleanText('<p>Stir.</p><p>Bake   for 10 min.</p>'),
        'Stir.\nBake for 10 min.',
      );
      expect(cleanText('<ol><li>One</li><li>Two</li></ol>'), 'One\nTwo');
      expect(cleanText('Line one<br>Line two'), 'Line one\nLine two');
    });

    test('leaves a plain "<" alone', () {
      expect(cleanText('Cook < 5 min'), 'Cook < 5 min');
    });
  });

  test('tidyIngredientLine fixes recipe-plugin brackets', () {
    expect(
      tidyIngredientLine('180g (6oz ) chicken breast (, thinly sliced)'),
      '180g (6oz) chicken breast (thinly sliced)',
    );
    expect(
      tidyIngredientLine('1/2 tsp baking soda ((optional, Note 1))'),
      '1/2 tsp baking soda (optional, Note 1)',
    );
    expect(tidyIngredientLine('salt ()'), 'salt');
  });

  group('recipeFromSchema', () {
    var n = 0;
    String id() => 'id${n++}';
    final page = Uri.parse('https://example.com/recipes/chili/');

    ImportedRecipe read(Map<String, Object?> r) =>
        recipeFromSchema(r, pageUrl: page, newId: id);

    test('nutrition per serving, as the sites write it (D-085)', () {
      ImportedRecipe withNutrition(Object? n) => read({
        'name': 'Chili',
        'recipeIngredient': ['1 lb beef'],
        'nutrition': n,
      });
      // BBC Good Food: words after the numbers.
      final bbc = withNutrition({
        '@type': 'NutritionInformation',
        'calories': '380 calories',
        'fatContent': '16.08 grams fat',
        'carbohydrateContent': '21.09 grams carbohydrates',
        'proteinContent': '33 grams protein',
        'sodiumContent': '1.03 milligram of sodium',
      }).draft;
      expect(
        bbc.nutrition,
        const ServingNutrition(
          kcal: 380,
          protein: 33,
          fat: 16.08,
          carbs: 21.09,
        ),
      );
      expect(bbc.nutritionSource, NutritionSource.site);

      // Only calories: the rest stays unknown (the estimate fills it in).
      final some = withNutrition({'calories': 250}).draft;
      expect(some.nutrition, const ServingNutrition(kcal: 250));
      expect(some.nutritionSource, NutritionSource.site);

      // None, or nothing readable: no numbers, no source.
      for (final none in [null, 'n/a', <String, Object?>{}]) {
        final d = withNutrition(none).draft;
        expect(d.nutrition.isEmpty, isTrue, reason: '$none');
        expect(d.nutritionSource, isNull);
      }
    });

    test('nutritionAmount reads numbers, units and separators', () {
      expect(nutritionAmount('146 kcal', energy: true), 146);
      expect(nutritionAmount('350.63 kcal', energy: true), 350.63);
      expect(nutritionAmount('380 calories', energy: true), 380);
      expect(nutritionAmount('1,250 kcal', energy: true), 1250);
      expect(nutritionAmount('320', energy: true), 320);
      // Kilojoules become kcal; a kcal number next to them wins.
      expect(nutritionAmount('1500 kJ', energy: true), closeTo(358.5, 0.1));
      expect(nutritionAmount('1500 kJ (358 kcal)', energy: true), 358);
      expect(nutritionAmount('19 g'), 19);
      expect(nutritionAmount('12,5 g'), 12.5);
      expect(nutritionAmount('16.08 grams fat'), 16.08);
      expect(nutritionAmount('0 g'), 0);
      expect(nutritionAmount('500 mg'), 0.5);
      // Not a number, or too much for one serving.
      expect(nutritionAmount(null), isNull);
      expect(nutritionAmount('n/a'), isNull);
      expect(nutritionAmount('12000 kcal', energy: true), isNull);
      expect(nutritionAmount('1500 g'), isNull);
    });

    test('servings from the many yield shapes', () {
      int servings(Object? y) => read({'recipeYield': y}).draft.servings;
      expect(servings('6 servings'), 6);
      expect(servings(8), 8);
      expect(servings(['4', '4 servings']), 4);
      expect(servings('Serves 4-6'), 4);
      expect(servings(['2', '2 dozen']), 24);
      expect(servings(null), 4);
    });

    test('keeps a total time only when it adds something', () {
      RecipeDraft times(Map<String, Object?> r) => read(r).draft;
      final same = times({
        'prepTime': 'PT10M',
        'cookTime': 'PT20M',
        'totalTime': 'PT30M',
      });
      expect((same.prepMinutes, same.cookMinutes), (10, 20));
      expect(same.totalMinutes, isNull);
      final resting = times({
        'prepTime': 'PT10M',
        'cookTime': 'PT20M',
        'totalTime': 'PT1H',
      });
      expect(resting.totalMinutes, 60);
      expect(times({'totalTime': 'PT45M'}).totalMinutes, 45);
      expect(times({'cookTime': '1 hr 15 mins'}).cookMinutes, 75);
    });

    test('a plain string of instructions splits into numbered lines', () {
      final steps = read({
        'recipeInstructions': '1. Brown the beef.\n2. Add the beans.',
      }).draft.steps;
      expect(
        [for (final s in steps) s.text],
        ['Brown the beef.', 'Add the beans.'],
      );
    });

    test('one HowToStep is one step, even with line breaks', () {
      final steps = read({
        'recipeInstructions': [
          {'@type': 'HowToStep', 'text': 'Mix the dough.\nLet it rest.'},
          {'@type': 'HowToStep', 'name': 'Bake', 'text': 'Bake 20 min.'},
        ],
      }).draft.steps;
      expect(
        [for (final s in steps) s.text],
        ['Mix the dough. Let it rest.', 'Bake 20 min.'],
      );
    });

    test('diets and categories become names to match', () {
      final r = read({
        'recipeCuisine': 'Italian, Greek',
        'recipeCategory': ['Dinner'],
        'keywords': 'easy, weeknight',
        'suitableForDiet': 'https://schema.org/GlutenFreeDiet',
      });
      expect(r.cuisines, ['Italian', 'Greek']);
      expect(r.categories, ['Dinner']);
      expect(r.keywords, ['easy', 'weeknight', 'Gluten Free']);
    });

    test('chooses a sharp photo but not a huge one', () {
      Uri? image(Object v) => read({'image': v}).imageUrl;
      expect(
        image([
          'https://example.com/a-225x225.jpg',
          'https://example.com/a-1200x800.jpg',
          'https://example.com/a-2400x1600.jpg',
        ]).toString(),
        'https://example.com/a-1200x800.jpg',
      );
      // Sizes in the address, as image services write them.
      expect(
        image([
          'https://cdn.example.com/a.jpg?fit=225%2C126',
          'https://cdn.example.com/a.jpg',
        ]).toString(),
        'https://cdn.example.com/a.jpg',
      );
      expect(
        image({
          '@type': 'ImageObject',
          'url': '/img/a.jpg',
          'width': '1200',
        }).toString(),
        'https://example.com/img/a.jpg',
      );
      expect(
        image('//cdn.example.com/b.png').toString(),
        'https://cdn.example.com/b.png',
      );
    });
  });

  group('matchTagIds', () {
    final tags = <TagRef>[
      (id: 'it', name: 'Italian', kind: TagKind.cuisine),
      (id: 'tm', name: 'Tex-Mex', kind: TagKind.cuisine),
      (id: 'din', name: 'Dinner', kind: TagKind.mealType),
      (id: 'main', name: 'Main', kind: TagKind.course),
      (id: 'des', name: 'Dessert', kind: TagKind.course),
      (id: 'side', name: 'Side', kind: TagKind.course),
      (id: 'gf', name: 'Gluten-free', kind: TagKind.diet),
      (id: 'sc', name: 'Slow cooker', kind: TagKind.method),
    ];

    Set<String> match({
      List<String> cuisines = const [],
      List<String> categories = const [],
      List<String> keywords = const [],
    }) => matchTagIds(
      ImportedRecipe(
        draft: const RecipeDraft(title: 'x'),
        cuisines: cuisines,
        categories: categories,
        keywords: keywords,
      ),
      tags,
    );

    test('cuisines ignore case and hyphens', () {
      expect(match(cuisines: ['italian', 'Tex Mex', 'Klingon']), {'it', 'tm'});
    });

    test('categories: plurals and synonyms', () {
      expect(match(categories: ['Dinner', 'Main Course']), {'din', 'main'});
      expect(match(categories: ['Desserts', 'Side Dishes']), {'des', 'side'});
      expect(match(categories: ['Mains']), {'main'});
    });

    test('keywords only match whole tag names', () {
      expect(match(keywords: ['gluten free', 'crockpot']), {'gf', 'sc'});
      expect(match(keywords: ['easy chicken dinner', 'italian food']), isEmpty);
    });

    test('a cuisine never matches another kind of tag', () {
      expect(match(cuisines: ['Dinner']), isEmpty);
    });
  });
}
