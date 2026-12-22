import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/food_table.dart';

String? idOf(String name, {String? unit}) => matchFood(name, unitKey: unit)?.id;

void main() {
  group('the table', () {
    test('no phrase means two foods once normalised', () {
      final owners = <String, Set<String>>{};
      for (final f in foodTable) {
        for (final p in f.match) {
          owners.putIfAbsent(matchWords(p).join(' '), () => {}).add(f.id);
        }
      }
      final clashes = {
        for (final e in owners.entries)
          if (e.value.length > 1) e.key: e.value,
      };
      expect(clashes, isEmpty);
    });

    test('ids are unique and every cooked and canned food exists', () {
      expect({for (final f in foodTable) f.id}, hasLength(foodTable.length));
      for (final f in foodTable) {
        for (final other in [?f.cooked, ?f.canned]) {
          expect(foodById(other), isNotNull, reason: '${f.id} → $other');
        }
      }
    });

    test('every phrase finds its own food', () {
      for (final f in foodTable) {
        for (final p in f.match) {
          expect(matchFood(p)?.id, f.id, reason: p);
        }
      }
    });
  });

  group('phrases that used to catch another food (D-250)', () {
    const cases = {
      'cream of mushroom soup': 'cream of mushroom soup',
      'condensed cream of chicken soup': 'cream of chicken soup',
      'cream of tartar': 'cream of tartar',
      'taco shells': 'taco shells',
      'bread and butter pickles': 'sweet pickles',
      'spaghetti squash': 'spaghetti squash',
      'corn syrup': 'corn syrup',
      'steak sauce': 'steak sauce',
      'root beer': 'root beer',
      'ginger ale': 'ginger ale',
      'coconut water': 'coconut water',
      'water chestnuts': 'water chestnuts',
      'egg rolls': 'egg rolls',
      'raspberry jam': 'jam',
      'orange marmalade': 'jam',
      'blue cheese crumbles': 'blue cheese',
      'white chocolate chips': 'white chocolate',
      'skim milk': 'skim milk',
      'pickle relish': 'sweet relish',
      'chicken livers': 'chicken liver',
      'chicken nuggets': 'chicken nuggets',
      'potato chips': 'potato chips',
      'tortilla chips': 'tortilla chips',
      'graham cracker crumbs': 'graham crackers',
      'mac and cheese': 'mac and cheese',
      'red wine vinaigrette': 'italian dressing',
      'cream soda': 'cola',
      'celery seed': 'celery seed',
      'collard greens': 'collard greens',
    };
    for (final MapEntry(key: name, value: id) in cases.entries) {
      test(name, () => expect(idOf(name), id));
    }

    test('the longer phrase still wins where it should', () {
      expect(idOf('sliced turkey breast'), 'turkey deli meat');
      expect(idOf('turkey breast'), 'turkey breast');
      expect(idOf('dark chocolate chips'), 'chocolate chips');
      expect(idOf('cherry tomatoes'), 'cherry tomatoes');
      expect(idOf('vanilla extract'), 'vanilla extract');
      expect(idOf('apple cider vinegar'), 'apple cider vinegar');
      expect(idOf('baking soda'), 'baking soda');
    });

    test('a can of a fresh food is its canned one', () {
      expect(idOf('green beans', unit: 'can'), 'canned green beans');
      expect(idOf('potatoes', unit: 'can'), 'canned potatoes');
      expect(idOf('peaches', unit: 'can'), 'canned peaches');
      expect(idOf('canned mushrooms'), 'canned mushrooms');
    });
  });

  group('matchWords', () {
    test('lower case, singular, punctuation and hyphens as spaces', () {
      expect(matchWords('Boneless, Skinless Chicken Thighs'), [
        'boneless',
        'skinless',
        'chicken',
        'thigh',
      ]);
      expect(matchWords('Extra-virgin olive oil'), [
        'extra',
        'virgin',
        'olive',
        'oil',
      ]);
    });

    test('accents folded, apostrophes dropped, & as and', () {
      expect(matchWords('Jalapeños'), ['jalapeno']);
      expect(matchWords("confectioners' sugar"), ['confectioner', 'sugar']);
      expect(matchWords('salt & pepper'), ['salt', 'and', 'pepper']);
    });
  });

  group('matchFood', () {
    test('the longest phrase wins', () {
      expect(idOf('brown sugar'), 'brown sugar');
      expect(idOf('sugar'), 'sugar');
      expect(idOf('chicken broth'), 'chicken broth');
      expect(idOf('low-sodium chicken broth'), 'chicken broth');
      expect(idOf('chicken'), 'chicken breast');
      expect(idOf('boneless, skinless chicken thighs'), 'chicken thigh');
      expect(idOf('red pepper flakes'), 'chili flakes');
      expect(idOf('green onions'), 'green onion');
      expect(idOf('garlic powder'), 'garlic powder');
      expect(idOf('peanut butter'), 'peanut butter');
      expect(idOf('vanilla ice cream'), 'ice cream');
      expect(idOf('Extra-virgin olive oil'), 'olive oil');
    });

    test('a tie goes to the food listed first', () {
      // "salt" and "pepper" are one word each; black pepper comes first.
      expect(idOf('salt and pepper'), 'black pepper');
    });

    test('plurals, accents and spellings', () {
      expect(idOf('Jalapeños'), 'jalapeno');
      expect(idOf('chilies'), 'jalapeno');
      expect(idOf('chiles'), 'jalapeno');
      expect(idOf('cherry tomatoes'), 'cherry tomatoes');
      expect(idOf("confectioners' sugar"), 'powdered sugar');
      expect(idOf('Brussels sprouts'), 'brussels sprouts');
    });

    test('cooked words switch to the cooked food', () {
      expect(idOf('cooked rice'), 'cooked rice');
      expect(idOf('leftover chicken'), 'cooked chicken');
      expect(idOf('roasted chicken breasts'), 'cooked chicken');
      expect(idOf('pre-cooked brown rice'), 'cooked brown rice');
      expect(idOf('uncooked rice'), 'rice');
      // No cooked form: stays itself.
      expect(idOf('roasted peanuts'), 'peanuts');
    });

    test('a can switches to the canned food', () {
      expect(idOf('tomatoes'), 'tomato');
      expect(idOf('tomatoes', unit: 'can'), 'canned tomatoes');
      expect(idOf('canned tomatoes'), 'canned tomatoes');
      expect(idOf('diced tomatoes'), 'canned tomatoes');
      expect(idOf('corn', unit: 'can'), 'canned corn');
      expect(idOf('pumpkin', unit: 'can'), 'canned pumpkin');
      expect(idOf('black beans', unit: 'can'), 'black beans');
    });

    test('"<name> cheese" is that cheese, not the catch-all (L-084)', () {
      for (final name in [
        'provolone',
        'gruyere',
        'emmental',
        'pecorino',
        'romano',
        'parmesan',
        'mozzarella',
        'feta',
        'ricotta',
        'swiss',
        'chevre',
        'cheddar',
        'colby',
      ]) {
        expect(idOf('$name cheese'), idOf(name), reason: name);
      }
      expect(idOf('grated provolone cheese'), 'provolone');
      expect(idOf('fresh mozzarella cheese'), 'fresh mozzarella');
      expect(idOf('pepper jack cheese'), 'monterey jack');
    });

    test('calibration fixes from real recipes (1h session 2)', () {
      // Minced onion is fresh onion, minced; the dried one says so.
      expect(idOf('minced onion'), 'onion');
      expect(idOf('dried minced onion'), 'onion powder');
      expect(idOf('canned tomato sauce'), 'tomato sauce');
      expect(idOf('dried basil leaves'), 'dried basil');
      expect(idOf('turkey sausage'), 'italian sausage');
      expect(idOf('turkey bacon'), 'bacon');
      expect(idOf('stems choy sum'), 'bok choy');
      expect(idOf('baby bok choy'), 'bok choy');
    });

    test('calibration fixes from real recipes (1h session 3)', () {
      // Ties that went to a shorter food listed first.
      expect(idOf('tomato passata'), 'tomato sauce');
      expect(idOf('lean minced beef'), 'lean ground beef');
      expect(idOf('minced beef'), 'ground beef');
      expect(idOf('ground sirloin'), 'lean ground beef');
      expect(idOf('kaffir lime leaves'), 'lime leaf');
      expect(idOf('lime'), 'lime');
      // Spellings.
      expect(idOf('hot chilli powder'), 'chili powder');
      expect(idOf('tumeric powder'), 'turmeric');
      // Foods of their own now.
      expect(idOf('beef bouillon cubes'), 'bouillon cube');
      expect(idOf('chicken stock cube'), 'bouillon cube');
      expect(idOf('chicken bouillon granules'), 'bouillon cube');
      expect(idOf('chicken bouillon'), 'chicken broth');
      expect(idOf('ramen noodles'), 'instant ramen');
      expect(idOf('udon noodles'), 'pasta');
      expect(idOf('sugar snap peas'), 'snow peas');
      expect(idOf('frozen peas'), 'peas');
      expect(idOf('Japanese eggplants'), 'japanese eggplant');
      expect(idOf('lemongrass paste'), 'lemongrass');
      // Cooked quinoa and lentils aren't dry ones (~3x the kcal).
      expect(idOf('cooked quinoa'), 'cooked quinoa');
      expect(idOf('leftover cooked red lentils'), 'cooked lentils');
      expect(idOf('red lentils'), 'lentils');
      expect(idOf('dried mint'), 'dried thyme');
      expect(idOf('fresh mint'), 'mint');
    });

    test('no phrase: null', () {
      expect(idOf('fenugreek threads'), isNull);
      expect(idOf(''), isNull);
    });
  });
}
