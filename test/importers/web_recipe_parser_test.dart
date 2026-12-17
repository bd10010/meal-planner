import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/importers/recipe_parser.dart';
import 'package:meal_planner/importers/web_recipe_parser.dart';

/// Pages shaped like the ones real sites serve (checked against live pages
/// in session 4: WordPress + Yoast + WP Recipe Maker, NYT Cooking, BBC Good
/// Food, Bon Appétit, King Arthur), cut down to what matters.
void main() {
  var n = 0;
  final parser = WebRecipeParser(newId: () => 'id${n++}');
  final page = Uri.parse('https://www.example.com/chili/');

  ImportedRecipe? parse(String html) => parser.parse(html, pageUrl: page);

  String ldPage(Object jsonLd, {String head = ''}) =>
      '<html><head>$head<script type="application/ld+json">'
      '${jsonEncode(jsonLd)}</script></head><body><p>Story…</p></body></html>';

  test('WordPress @graph page with references and sections', () {
    final r = parse(
      ldPage({
        '@context': 'https://schema.org',
        '@graph': [
          {'@type': 'WebPage', '@id': 'https://www.example.com/chili/'},
          {
            '@type': 'ImageObject',
            '@id': 'https://www.example.com/chili/#primaryimage',
            'url': 'https://www.example.com/img/chili.jpg',
          },
          {
            '@type': 'Recipe',
            'name': 'Easy Weeknight Chili &amp; Cornbread',
            'description': '<p>Smoky and quick.</p>',
            'image': {'@id': 'https://www.example.com/chili/#primaryimage'},
            'recipeYield': ['6', '6 servings'],
            'prepTime': 'PT15M',
            'cookTime': 'PT45M',
            'totalTime': 'PT60M',
            'recipeCuisine': ['Tex-Mex'],
            'recipeCategory': ['Main Course'],
            'recipeIngredient': [
              '1 lb ground beef',
              '1 (14.5 ounce) can diced tomatoes',
              '&frac12; cup chopped onion',
            ],
            'recipeInstructions': [
              {
                '@type': 'HowToSection',
                'name': 'Chili:',
                'itemListElement': [
                  {'@type': 'HowToStep', 'text': 'Brown the beef.'},
                  {'@type': 'HowToStep', 'text': 'Add the tomatoes.'},
                ],
              },
              {
                '@type': 'HowToSection',
                'name': 'To serve',
                'itemListElement': [
                  {'@type': 'HowToStep', 'text': 'Top with cheese.'},
                ],
              },
            ],
          },
        ],
      }, head: '<meta property="og:image" content="/img/chili-og.jpg">'),
    )!;
    final d = r.draft;
    expect(r.complete, isTrue);
    expect(d.title, 'Easy Weeknight Chili & Cornbread');
    expect(d.description, 'Smoky and quick.');
    expect(d.servings, 6);
    expect((d.prepMinutes, d.cookMinutes, d.totalMinutes), (15, 45, null));
    expect(d.sourceType, RecipeSource.url);
    expect(d.sourceUrl, 'https://www.example.com/chili/');
    expect(
      [for (final i in d.ingredients) i.rawText],
      [
        '1 lb ground beef',
        '1 (14.5 ounce) can diced tomatoes',
        '½ cup chopped onion',
      ],
    );
    expect(d.ingredients[2].quantity, 0.5);
    expect(d.ingredients[2].unit, 'cup');
    expect(
      [for (final s in d.steps) (s.groupName, s.text)],
      [
        ('Chili', 'Brown the beef.'),
        ('Chili', 'Add the tomatoes.'),
        ('To serve', 'Top with cheese.'),
      ],
    );
    // The @id was followed to the ImageObject (picked before og:image).
    expect(r.imageUrl.toString(), 'https://www.example.com/img/chili.jpg');
    expect(r.cuisines, ['Tex-Mex']);
    expect(r.categories, ['Main Course']);
  });

  test('a top-level list with @type as a list (Allrecipes style)', () {
    final r = parse(
      ldPage([
        {
          '@context': 'http://schema.org',
          '@type': ['Recipe', 'NewsArticle'],
          'headline': 'World Best Lasagna',
          'recipeIngredient': ['1 pound sweet Italian sausage'],
          'recipeInstructions': [
            {'@type': 'HowToStep', 'text': 'Cook sausage.'},
          ],
          'image': {
            '@type': 'ImageObject',
            'url': 'https://img.example.com/lasagna.jpg',
            'width': 1500,
          },
        },
      ]),
    )!;
    expect(r.draft.title, 'World Best Lasagna');
    expect(r.draft.steps.single.text, 'Cook sausage.');
    expect(r.imageUrl.toString(), 'https://img.example.com/lasagna.jpg');
  });

  test('the site\'s nutrition comes along (Allrecipes, D-085)', () {
    // As on allrecipes.com/recipe/23600 (session 2's saved page).
    final r = parse(
      ldPage([
        {
          '@context': 'http://schema.org',
          '@type': ['Recipe'],
          'name': 'World\'s Best Lasagna',
          'recipeYield': '12',
          'recipeIngredient': ['1 pound sweet Italian sausage'],
          'nutrition': {
            '@type': 'NutritionInformation',
            'calories': '448 kcal',
            'carbohydrateContent': '37 g',
            'cholesterolContent': '82 mg',
            'fiberContent': '4 g',
            'proteinContent': '30 g',
            'saturatedFatContent': '10 g',
            'sodiumContent': '1400 mg',
            'sugarContent': '9 g',
            'fatContent': '21 g',
            'unsaturatedFatContent': '0 g',
          },
        },
      ]),
    )!;
    final n = r.draft.nutrition;
    expect([n.kcal, n.protein, n.fat, n.carbs], [448, 30, 21, 37]);
    expect(r.draft.nutritionSource, NutritionSource.site);
    // Adding the photo and tags keeps them.
    final kept = r.draft.withPhotoAndTags(coverPhoto: 'photos/x.jpg');
    expect(kept.nutrition, n);
    expect(kept.nutritionSource, NutritionSource.site);
  });

  test('instructions as one HTML string', () {
    final r = parse(
      ldPage({
        '@type': 'Recipe',
        'name': 'Toast',
        'recipeIngredient': '1 slice bread',
        'recipeInstructions':
            '<ol><li>Toast the bread.</li>'
            '<li>Butter it.</li></ol>',
      }),
    )!;
    expect(
      [for (final s in r.draft.steps) s.text],
      ['Toast the bread.', 'Butter it.'],
    );
    expect(r.draft.ingredients.single.rawText, '1 slice bread');
  });

  test('JSON-LD with raw line breaks and a trailing comma is repaired', () {
    const broken = '''
<html><head><script type="application/ld+json">
{"@type": "Recipe", "name": "Soup",
 "recipeIngredient": ["1 cup broth",],
 "recipeInstructions": "Heat it
and eat it."}
</script></head></html>''';
    final r = parse(broken)!;
    expect(r.draft.title, 'Soup');
    expect(r.draft.ingredients.single.rawText, '1 cup broth');
    expect(r.draft.steps.single.text, 'Heat it and eat it.');
  });

  test('a page with several recipes takes the first with ingredients', () {
    final r = parse(
      ldPage({
        '@graph': [
          {'@type': 'Recipe', 'name': 'Teaser'},
          {
            '@type': 'Recipe',
            'name': 'The real one',
            'recipeIngredient': ['1 egg'],
          },
        ],
      }),
    )!;
    expect(r.draft.title, 'The real one');
  });

  test('a recipe without a name or photo borrows the page\'s', () {
    final r = parse(
      ldPage(
        {
          '@type': 'Recipe',
          'recipeIngredient': ['1 egg'],
        },
        head:
            '<meta property="og:title" content="Fried Egg | Example">'
            '<meta property="og:image" content="https://www.example.com/egg.jpg">',
      ),
    )!;
    expect(r.draft.title, 'Fried Egg');
    expect(r.imageUrl.toString(), 'https://www.example.com/egg.jpg');
  });

  test('microdata (older sites)', () {
    const html = '''
<html><body>
<div itemscope itemtype="https://schema.org/Recipe">
  <h1 itemprop="name">Grandma's Pancakes</h1>
  <img itemprop="image" src="/p.jpg">
  <meta itemprop="prepTime" content="PT5M">
  <time itemprop="cookTime" datetime="PT10M">10 minutes</time>
  <span itemprop="recipeYield">Makes 8 pancakes</span>
  <ul>
    <li itemprop="recipeIngredient">1 cup flour</li>
    <li itemprop="recipeIngredient">1 egg</li>
  </ul>
  <div itemprop="recipeInstructions">
    <ol><li>Whisk everything.</li><li>Fry in butter.</li></ol>
  </div>
  <div itemprop="review" itemscope itemtype="https://schema.org/Review">
    <span itemprop="name">Loved it</span>
  </div>
</div>
</body></html>''';
    final r = parse(html)!;
    final d = r.draft;
    expect(d.title, "Grandma's Pancakes");
    expect((d.prepMinutes, d.cookMinutes, d.servings), (5, 10, 8));
    expect(
      [for (final i in d.ingredients) i.rawText],
      ['1 cup flour', '1 egg'],
    );
    expect(
      [for (final s in d.steps) s.text],
      ['Whisk everything.', 'Fry in butter.'],
    );
    expect(r.imageUrl.toString(), 'https://www.example.com/p.jpg');
  });

  test('no recipe data: the shared title, photo and description', () {
    final r = parse(
      '<html><head><title>ignored</title>'
      '<meta property="og:title" content="Mom\'s Lasagna – Example">'
      '<meta property="og:description" content="A family favorite.">'
      '<meta property="og:image" content="https://www.example.com/l.jpg">'
      '</head><body>Text</body></html>',
    )!;
    expect(r.complete, isFalse);
    expect(r.draft.title, "Mom's Lasagna");
    expect(r.draft.description, 'A family favorite.');
    expect(r.draft.ingredients, isEmpty);
    expect(r.imageUrl.toString(), 'https://www.example.com/l.jpg');
  });

  test('block and error pages are not recipes', () {
    expect(
      parse('<html><head><title>Just a moment...</title></head></html>'),
      isNull,
    );
    expect(parse('<html><body>Access Denied</body></html>'), isNull);
    expect(parse(''), isNull);
  });

  test('the site name only comes off when it is the site', () {
    String? title(String t) => parse(
      '<html><head><meta property="og:title" content="$t"></head></html>',
    )?.draft.title;
    expect(title('Chili | Example'), 'Chili');
    expect(title('Chili - Beans and Beef'), 'Chili - Beans and Beef');
  });
}
