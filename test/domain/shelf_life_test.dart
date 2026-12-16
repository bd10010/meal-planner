import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/shopping/shopping_key.dart';
import 'package:meal_planner/domain/storage/shelf_life.dart';

/// The shelf life of an ingredient name, as the shopping list keys it.
ShelfLife? lifeOf(String name, {String? unit}) =>
    shelfLifeFor(shoppingKeys(name).single, unitKeys: [unit], name: name);

void main() {
  group('shelfLifeFor (D-048)', () {
    test('meat and fish keep a day or a few, and freeze', () {
      const day = ShelfLife(1, freezes: true);
      expect(lifeOf('salmon fillets'), day);
      expect(lifeOf('large shrimp'), day);
      expect(lifeOf('ground beef'), day);
      expect(lifeOf('lean ground turkey'), day);
      expect(lifeOf('boneless chicken thighs'), day);
      expect(lifeOf('Italian sausage'), day);
      expect(lifeOf('pork shoulder'), const ShelfLife(3, freezes: true));
      expect(lifeOf('flank steak'), const ShelfLife(3, freezes: true));
      expect(lifeOf('sliced ham'), const ShelfLife(3, freezes: true));
      expect(lifeOf('bacon'), const ShelfLife(7, freezes: true));
      expect(lifeOf('turkey bacon'), const ShelfLife(7, freezes: true));
    });

    test('near misses keep: spices, broths, sauces, cans, cured meat', () {
      expect(lifeOf('ground cumin'), isNull);
      expect(lifeOf('ground black pepper'), isNull);
      expect(lifeOf('chicken broth'), isNull);
      expect(lifeOf('beef stock'), isNull);
      expect(lifeOf('fish sauce'), isNull);
      expect(lifeOf('oyster sauce'), isNull);
      expect(lifeOf('chicken seasoning'), isNull);
      expect(lifeOf('tuna', unit: 'can'), isNull);
      expect(lifeOf('canned salmon'), isNull);
      expect(lifeOf('frozen shrimp'), isNull);
      expect(lifeOf('prosciutto'), isNull);
      expect(lifeOf('tuna steaks'), const ShelfLife(1, freezes: true));
    });

    test('dairy and eggs: by kind, none freeze', () {
      expect(lifeOf('heavy cream'), const ShelfLife(3));
      expect(lifeOf('half-and-half'), const ShelfLife(3));
      expect(lifeOf('sour cream'), const ShelfLife(7));
      expect(lifeOf('cream cheese'), const ShelfLife(14));
      expect(lifeOf('cream of tartar'), isNull);
      expect(lifeOf('ice cream'), isNull);
      expect(lifeOf('milk'), const ShelfLife(7));
      expect(lifeOf('buttermilk'), const ShelfLife(7));
      expect(lifeOf('coconut milk'), isNull);
      expect(lifeOf('Greek yogurt'), const ShelfLife(7));
      expect(lifeOf('crumbled feta'), const ShelfLife(7));
      expect(lifeOf('ricotta'), const ShelfLife(7));
      expect(lifeOf('shredded cheddar'), isNull);
      expect(lifeOf('grated parmesan'), isNull);
      expect(lifeOf('shredded mozzarella'), isNull);
      expect(lifeOf('fresh mozzarella'), const ShelfLife(7));
      expect(lifeOf('mozzarella pearls'), const ShelfLife(7));
      expect(lifeOf('butter'), isNull);
      expect(lifeOf('eggs'), const ShelfLife(21));
      expect(lifeOf('egg noodles'), isNull);
      expect(lifeOf('eggplant'), const ShelfLife(7));
    });

    test('produce: short for berries and greens, none freeze', () {
      expect(lifeOf('strawberries'), const ShelfLife(2));
      expect(lifeOf('berries'), const ShelfLife(2));
      expect(lifeOf('blueberries'), const ShelfLife(7));
      expect(lifeOf('baby spinach'), const ShelfLife(3));
      expect(lifeOf('frozen spinach'), isNull);
      expect(lifeOf('shredded lettuce'), const ShelfLife(3));
      expect(lifeOf('broccoli florets'), const ShelfLife(3));
      expect(lifeOf('mushrooms'), const ShelfLife(3));
      expect(lifeOf('oyster mushrooms'), const ShelfLife(3));
      expect(lifeOf('green beans'), const ShelfLife(3));
      expect(lifeOf('black beans'), isNull);
      expect(lifeOf('green onions'), const ShelfLife(3));
      expect(lifeOf('red bell pepper'), const ShelfLife(4));
      expect(lifeOf('red pepper flakes'), isNull);
      expect(lifeOf('cucumber'), const ShelfLife(4));
      expect(lifeOf('celery stalk'), const ShelfLife(7));
      expect(lifeOf('carrots'), const ShelfLife(14));
      // No source, or kept for weeks: they count as keeping.
      for (final name in ['onion', 'garlic', 'potatoes', 'lemon', 'cilantro']) {
        expect(lifeOf(name), isNull, reason: name);
      }
    });

    test('bread keeps two weeks and freezes; flour, crumbs and tortillas '
        'keep', () {
      const bread = ShelfLife(14, freezes: true);
      expect(lifeOf('crusty bread'), bread);
      expect(lifeOf('burger buns'), bread);
      expect(lifeOf('hot dog buns'), bread);
      expect(lifeOf('naan'), bread);
      expect(lifeOf('bread flour'), isNull);
      expect(lifeOf('bread crumbs'), isNull);
      expect(lifeOf('panko'), isNull);
      expect(lifeOf('large tortillas'), isNull);
    });
  });

  group('perishablesOf and storageFor', () {
    final lines = <StorageLine>[
      (name: 'boneless, skinless chicken thighs', unit: 'lb', optional: false),
      (name: 'heavy cream', unit: 'cup', optional: false),
      (name: 'cilantro', unit: null, optional: false),
      (name: 'chicken thigh', unit: null, optional: false), // same key
      (name: 'sour cream', unit: 'cup', optional: true), // optional
      (name: 'crushed tomatoes', unit: 'can', optional: false),
    ];

    test('the perishable lines, once per key, names without boneless or '
        'skinless; optional lines and what keeps left out', () {
      expect(perishablesOf(lines), const [
        Perishable('chicken thighs', ShelfLife(1, freezes: true)),
        Perishable('heavy cream', ShelfLife(3)),
      ]);
    });

    test('what a meal some days after the shop needs', () {
      final p = perishablesOf(lines);
      expect(storageFor(p, 0).fresh, isTrue);
      expect(storageFor(p, 1).fresh, isTrue);
      final day2 = storageFor(p, 2);
      expect(day2.freeze.map((x) => x.name), ['chicken thighs']);
      expect(day2.spoils, isEmpty);
      expect(day2.keeps, isTrue);
      final day4 = storageFor(p, 4);
      expect(day4.freeze.map((x) => x.name), ['chicken thighs']);
      expect(day4.spoils.map((x) => x.name), ['heavy cream']);
      expect(day4.keeps, isFalse);
    });

    test('food is bought on the shopping day, or the day the meal was '
        'planned when later (D-050)', () {
      final mon = Day(2026, 12, 14);
      expect(foodBoughtOn(mon, Day(2026, 12, 13)), mon);
      expect(foodBoughtOn(mon, mon), mon);
      expect(foodBoughtOn(mon, Day(2026, 12, 16)), Day(2026, 12, 16));
    });

    test('names in a sentence', () {
      const a = Perishable('cucumber', ShelfLife(4));
      const b = Perishable('feta', ShelfLife(7));
      const c = Perishable('milk', ShelfLife(7));
      expect(perishableNames([a]), 'cucumber');
      expect(perishableNames([a, b]), 'cucumber and feta');
      expect(
        perishableNames([a, b, c], the: true),
        'the cucumber, the feta and the milk',
      );
    });
  });
}
