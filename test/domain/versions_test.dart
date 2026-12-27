import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/recipes/versions.dart';

void main() {
  test('letters go A to Z, then AA', () {
    expect(
      [
        for (final i in [0, 1, 2, 25, 26, 27, 51, 52]) versionLetter(i),
      ],
      ['A', 'B', 'C', 'Z', 'AA', 'AB', 'AZ', 'BA'],
    );
  });

  group('choosing a version (D-230)', () {
    // A: Budget Bytes, 4 stars, 45 min; B: Mom's, 5 stars, 90 min;
    // C: Allrecipes, not rated, 30 min.
    final chili = <VersionFacts>[
      (rating: 4, minutes: 45, order: 0),
      (rating: 5, minutes: 90, order: 1),
      (rating: null, minutes: 30, order: 2),
    ];
    VersionFacts same(VersionFacts f) => f;

    test('best tasting: most stars', () {
      expect(pickVersion(chili, VersionChoice.bestTasting, same).order, 1);
    });

    test('quickest: shortest total time', () {
      expect(pickVersion(chili, VersionChoice.quickest, same).order, 2);
    });

    test('Mix shows the best tasting (the planner mixes on its own)', () {
      expect(pickVersion(chili, VersionChoice.mix, same).order, 1);
    });

    test('not rated is below 1 star', () {
      final two = <VersionFacts>[
        (rating: null, minutes: 10, order: 0),
        (rating: 1, minutes: 60, order: 1),
      ];
      expect(pickVersion(two, VersionChoice.bestTasting, same).order, 1);
    });

    test('a tie in stars goes to the quicker, then the earlier letter', () {
      final tie = <VersionFacts>[
        (rating: 4, minutes: 60, order: 0),
        (rating: 4, minutes: 40, order: 1),
        (rating: 4, minutes: 40, order: 2),
      ];
      expect(pickVersion(tie, VersionChoice.bestTasting, same).order, 1);
    });

    test('unknown time is last; a tie in time goes to more stars', () {
      final times = <VersionFacts>[
        (rating: 5, minutes: null, order: 0),
        (rating: 2, minutes: 40, order: 1),
        (rating: 3, minutes: 40, order: 2),
      ];
      expect(pickVersion(times, VersionChoice.quickest, same).order, 2);
    });
  });

  group('the same dish by name', () {
    test('filler, counts, case and plurals don\'t count', () {
      for (final name in [
        'The Best Easy Chili Recipe',
        '30-Minute Chili',
        'CHILI',
        'Homemade chili!',
        'My favorite chili (ever)',
      ]) {
        expect(sameDish(name, 'Chili'), isTrue, reason: name);
      }
      expect(sameDish('Chicken Tacos', 'chicken taco'), isTrue);
      expect(sameDish('Easy 5 Ingredient Pasta', 'pasta'), isTrue);
    });

    test('another dish is another dish', () {
      expect(sameDish('Chili mac', 'Chili'), isFalse);
      expect(sameDish("Mom's chili", 'Chili'), isFalse);
      expect(sameDish('White chicken chili', 'Chili'), isFalse);
    });

    test('a name that is all filler compares whole', () {
      expect(dishNameKey('Best Recipe'), 'best recipe');
      expect(sameDish('Best Recipe', 'Easy recipe'), isFalse);
    });

    test('words ending in ss and short ones keep their s', () {
      expect(dishNameKey('Bass'), 'bass');
      expect(dishNameKey('Hummus'), 'hummu');
      expect(dishNameKey('Gas'), 'gas');
    });
  });
}
