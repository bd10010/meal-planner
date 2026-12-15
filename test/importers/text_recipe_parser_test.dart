import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/importers/iso_duration.dart';
import 'package:meal_planner/importers/links.dart';
import 'package:meal_planner/importers/recipe_parser.dart';
import 'package:meal_planner/importers/shared_text.dart';
import 'package:meal_planner/importers/text_recipe_parser.dart';

var _n = 0;
String _id() => 'id${_n++}';

ImportedRecipe parse(String text, {Uri? link, String? subject}) =>
    TextRecipeParser(newId: _id).parse(text, link: link, subject: subject);

List<String> ingredients(ImportedRecipe r) => [
  for (final i in r.draft.ingredients) i.rawText,
];

List<String> steps(ImportedRecipe r) => [for (final s in r.draft.steps) s.text];

/// A recipe card as Chrome copies it from a WP Recipe Maker page (shaped
/// like Budget Bytes'), buttons and all.
const wprmCard = '''
One Pot Cajun Chicken Pasta
Cost \$7.64 recipe / \$1.91 serving
4.64 from 515 votes
Author: Beth Moncel
Servings 4 servings
Prep 10 minutes mins
Cook 20 minutes mins
Total 40 minutes mins
Save Recipe
Print Recipe
Rate the Recipe
Ingredients
1x 2x 3x
Chicken Pasta
▢ 1 Tbsp olive oil (\$0.18*)
▢ 1 lb. chicken breast (boneless & skinless, \$2.57**)
▢ ½ lb. penne pasta (uncooked, \$0.68***)
Cajun Seasoning
▢ 2 tsp smoked paprika (\$0.17)
▢ 2 star anise
▢ ¼ tsp salt (\$0.01)
Video
Instructions
Season the chicken with the cajun seasoning mix until every piece is coated.
Brown the chicken in the oil over medium heat, about 5 minutes.
Cook 10 minutes.
Email Me This Recipe
Please enable JavaScript in your browser to complete this form.
Course Main Course
Cuisine American
Notes
*Olive oil helps the chicken cook without burning.
Storage & Reheating
Fridge: Keep in airtight containers for up to 4 days.
''';

void main() {
  group('TextRecipeParser, a copied recipe card', () {
    final r = parse(wprmCard);
    final d = r.draft;

    test('the name and facts, without the buttons', () {
      expect(r.complete, isTrue);
      expect(d.title, 'One Pot Cajun Chicken Pasta');
      expect(d.servings, 4);
      expect(d.prepMinutes, 10);
      expect(d.cookMinutes, 20);
      expect(d.totalMinutes, 40);
      expect(d.sourceType, RecipeSource.manual);
      expect(r.cuisines, ['American']);
      expect(r.categories, ['Main Course']);
    });

    test('ingredients in their groups, without price notes', () {
      expect(ingredients(r), [
        '1 Tbsp olive oil',
        '1 lb. chicken breast (boneless & skinless)',
        '½ lb. penne pasta (uncooked)',
        '2 tsp smoked paprika',
        '2 star anise',
        '¼ tsp salt',
      ]);
      expect(d.ingredients.map((i) => i.groupName).toSet(), {
        'Chicken Pasta',
        'Cajun Seasoning',
      });
    });

    test('steps, without the sign-up form; "Cook 10 minutes." stays a '
        'step', () {
      expect(steps(r), [
        'Season the chicken with the cajun seasoning mix until every '
            'piece is coated.',
        'Brown the chicken in the oil over medium heat, about 5 minutes.',
        'Cook 10 minutes.',
      ]);
    });

    test('notes keep their sub-headings', () {
      expect(
        d.notes,
        '*Olive oil helps the chicken cook without burning.\n'
        'Storage & Reheating\n'
        'Fridge: Keep in airtight containers for up to 4 days.',
      );
    });
  });

  test('a Tasty Recipes card: description, numbered steps, equipment', () {
    final r = parse('''
The Best Soft Chocolate Chip Cookies
5 Stars 4 Stars 3 Stars 2 Stars 1 Star
4.5 from 2097 reviews
Total Time: 20 minutes
Yield: 2 dozen
Description
Soft, thick cookies with no chilling.
Ingredients
Units
USM
For the dough:
8 tablespoons salted butter
1 1/2 cups flour
For the topping
1 pinch sea salt
Cook Mode Prevent your screen from going dark
Instructions
1. Preheat the oven to 350 degrees.
2. Mix everything together until crumbles form.
3. Bake for 9 minutes.
Equipment
Mixing Bowl
Buy Now →
The equipment section may contain affiliate links to products we love.
Prep Time: 10 mins
Category: Dessert
Method: Bake
Nutrition Facts
Serves 12
Calories: 250
''');
    expect(r.draft.title, 'The Best Soft Chocolate Chip Cookies');
    expect(r.draft.description, 'Soft, thick cookies with no chilling.');
    expect(r.draft.servings, 24);
    expect(r.draft.prepMinutes, 10);
    expect(r.draft.totalMinutes, 20);
    expect(ingredients(r), [
      '8 tablespoons salted butter',
      '1 1/2 cups flour',
      '1 pinch sea salt',
    ]);
    expect(r.draft.ingredients.map((i) => i.groupName).toList(), [
      'Dough',
      'Dough',
      'Topping',
    ]);
    expect(steps(r), [
      'Preheat the oven to 350 degrees.',
      'Mix everything together until crumbles form.',
      'Bake for 9 minutes.',
    ]);
    expect(r.draft.tools, ['Mixing Bowl']);
    expect(r.categories, ['Dessert']);
  });

  test('step group titles name the steps below them', () {
    final r = parse('''
Ingredients
2 eggs
1 cup milk
Instructions
Make the Batter
Whisk the eggs and milk together in a large bowl until smooth.
Cook:
Fry in a hot pan until golden on both sides.
Serve
''');
    expect(r.draft.steps.map((s) => (s.groupName, s.text)).toList(), [
      (
        'Make the Batter',
        'Whisk the eggs and milk together in a large bowl '
            'until smooth.',
      ),
      ('Cook', 'Fry in a hot pan until golden on both sides.'),
      ('Cook', 'Serve'),
    ]);
  });

  test('steps straight after the ingredients, without a heading', () {
    final r = parse('''
Ingredients
2 cups rice
Salt and freshly ground black pepper, to taste, plus more for serving.
3 cups water
Rinse the rice in a sieve until the water runs clear, about a minute.
Simmer the rice in the water with the lid on for 18 minutes.
''');
    expect(ingredients(r), [
      '2 cups rice',
      'Salt and freshly ground black pepper, to taste, plus more for '
          'serving.',
      '3 cups water',
    ]);
    expect(steps(r), hasLength(2));
  });

  group('text without headings', () {
    test('quantities are ingredients, sentences and numbers are steps', () {
      final r = parse('''
Quick Tomato Pasta
Serves 2
A weeknight pasta that is ready before the water boils twice.
200 g spaghetti
- olive oil
1 tin chopped tomatoes
salt, to taste
1. Boil the spaghetti until done.
2. Warm the tomatoes in the oil and season them.
Toss together and serve straight away while it is hot.
''');
      expect(r.complete, isTrue);
      expect(r.draft.title, 'Quick Tomato Pasta');
      expect(r.draft.servings, 2);
      expect(
        r.draft.description,
        'A weeknight pasta that is ready before the water boils twice.',
      );
      expect(ingredients(r), [
        '200 g spaghetti',
        'olive oil',
        '1 tin chopped tomatoes',
        'salt, to taste',
      ]);
      expect(steps(r), [
        'Boil the spaghetti until done.',
        'Warm the tomatoes in the oil and season them.',
        'Toss together and serve straight away while it is hot.',
      ]);
    });

    test('"5-Minute Mug Cake" is a name, not an ingredient', () {
      final r = parse('5-Minute Mug Cake\n4 tbsp flour\n2 tbsp sugar');
      expect(r.draft.title, '5-Minute Mug Cake');
      expect(ingredients(r), ['4 tbsp flour', '2 tbsp sugar']);
    });

    test('"Diet Coke Chicken" is a name, not a diet', () {
      final r = parse('Diet Coke Chicken\n4 chicken thighs\n1 can diet coke');
      expect(r.draft.title, 'Diet Coke Chicken');
      expect(r.keywords, isEmpty);
    });
  });

  group('where it came from', () {
    test("Chrome's quotes and highlight link: the link is the source", () {
      final r = parse(
        '"Ingredients\n2 eggs\n1 cup milk"\n'
        'https://www.example.com/fluffy-pancakes-recipe-123/'
        '#:~:text=Ingredients,-2%20eggs',
      );
      expect(ingredients(r), ['2 eggs', '1 cup milk']);
      expect(r.draft.sourceType, RecipeSource.url);
      expect(
        r.draft.sourceUrl,
        'https://www.example.com/fluffy-pancakes-recipe-123/',
      );
      // No name in the text: one from the address.
      expect(r.draft.title, 'Fluffy pancakes');
    });

    test("the share's subject names it, without the site's name", () {
      final r = parse(
        'Ingredients\n2 eggs\n1 cup milk\nhttps://www.budgetbytes.com/x/',
        subject: 'Fluffy Pancakes - Budget Bytes',
      );
      expect(r.draft.title, 'Fluffy Pancakes');
      // Without a link, only a "|" clearly comes before a site's name.
      expect(
        parse(
          '2 eggs\n1 cup milk',
          subject: 'Pancakes | Budget Bytes',
        ).draft.title,
        'Pancakes',
      );
      expect(
        parse(
          '2 eggs\n1 cup milk',
          subject: 'Pancakes - Quick and Easy',
        ).draft.title,
        'Pancakes - Quick and Easy',
      );
    });
  });

  test('nothing recognisable: all the text goes into the notes', () {
    const text = "Mum's soup\nAsk Mum how she makes it\nSunday lunch";
    final r = parse(text, subject: 'Soup');
    expect(r.complete, isFalse);
    expect(r.draft.ingredients, isEmpty);
    expect(r.draft.steps, isEmpty);
    expect(r.draft.notes, text);
    expect(r.draft.title, "Mum's soup");
  });

  group('readShared', () {
    Shared read(String text) => readShared(text, newId: _id);

    test('a link, alone or with a message, is imported', () {
      expect(read('https://site.example/chili'), isA<SharedLink>());
      final shared = read(
        'Check out this amazing recipe I found for dinner tonight!\n'
        'Easy Chili\nhttps://site.example/chili',
      );
      expect(shared, isA<SharedLink>());
      expect(
        (shared as SharedLink).url.toString(),
        'https://site.example/chili',
      );
    });

    test("a recipe's text wins over the link with it", () {
      final shared = read(
        '"2 eggs\n1 cup milk"\nhttps://site.example/pancakes#:~:text=2%20eggs',
      );
      expect(shared, isA<SharedRecipe>());
      final r = (shared as SharedRecipe).recipe;
      expect(r.draft.sourceUrl, 'https://site.example/pancakes');
    });

    test('one short line is nothing', () {
      expect(read('2 cups flour'), isA<SharedNothing>());
      expect(read('   '), isA<SharedNothing>());
    });

    test('longer text that is no recipe still opens, in the notes', () {
      final shared = read('Grandma\'s stew\nAsk her about it\nSunday');
      expect(shared, isA<SharedRecipe>());
      expect((shared as SharedRecipe).recipe.complete, isFalse);
    });
  });

  group('link helpers', () {
    test("firstWebLink drops Chrome's highlight fragment, keeps others", () {
      expect(
        firstWebLink('https://a.example/x#:~:text=hi').toString(),
        'https://a.example/x',
      );
      expect(
        firstWebLink('https://a.example/x#step-2').toString(),
        'https://a.example/x#step-2',
      );
    });

    test('titleFromLink reads a name from the address', () {
      String? t(String url) => titleFromLink(Uri.parse(url));
      expect(
        t('https://a.example/recipe/23600/worlds-best-lasagna/'),
        'Worlds best lasagna',
      );
      expect(
        t('https://a.example/perfect-roast-chicken-recipe-1940592'),
        'Perfect roast chicken',
      );
      expect(t('https://a.example/chili.html'), isNull);
      expect(t('https://a.example/'), isNull);
      expect(t('https://a.example/?p=123'), isNull);
    });

    test('withoutSiteName only drops the site', () {
      final url = Uri.parse('https://www.budgetbytes.com/x');
      expect(withoutSiteName('Chili | Budget Bytes', url), 'Chili');
      expect(
        withoutSiteName('Chili - Quick and Easy', url),
        'Chili - Quick and Easy',
      );
    });
  });

  test('durationMinutes reads ISO and written durations', () {
    expect(durationMinutes('PT1H5M'), 65);
    expect(durationMinutes('1 hr 5 mins'), 65);
    expect(durationMinutes('1 hour, 15 minutes'), 75);
    expect(durationMinutes('10 minutes mins'), 10);
    expect(durationMinutes('soon'), isNull);
  });
}
