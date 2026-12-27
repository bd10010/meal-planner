import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/planner/sides.dart';

/// D-115: the sides a plan adds with a main dish.
void main() {
  PlannerRecipe side(String id, {Set<String> tags = const {}}) =>
      PlannerRecipe(id: id, title: id, isSide: true, tagIds: tags);

  final garlicBread = side('garlic bread');
  final caesar = side('caesar salad');
  final broccoli = side('broccoli', tags: {'veggie'});
  final peas = side('peas', tags: {'veggie'});
  final mash = side('mashed potatoes');
  // Not a side: only ever picked when a list names it.
  final soup = const PlannerRecipe(id: 'soup', title: 'Tomato soup');
  final candidates = [garlicBread, caesar, broccoli, peas, mash, soup];

  PlannerRecipe main({
    Set<String> recipes = const {},
    Set<String> tags = const {},
    bool only = false,
  }) => PlannerRecipe(
    id: 'parm',
    title: 'Chicken Parmesan',
    sideCount: 2,
    onlyListedSides: only,
    goesWithRecipeIds: recipes,
    goesWithTagIds: tags,
  );

  /// The ids picked with 200 seeds, one side each time.
  Map<String, int> tally(
    PlannerRecipe m, {
    required bool fromList,
    List<PlannerRecipe>? from,
  }) {
    final counts = <String, int>{};
    for (var seed = 0; seed < 200; seed++) {
      for (final s in pickSides(
        main: m,
        count: 1,
        fromList: fromList,
        candidates: from ?? candidates,
        rng: Random(seed),
      )) {
        counts[s.id] = (counts[s.id] ?? 0) + 1;
      }
    }
    return counts;
  }

  test('no sides asked for, none picked', () {
    expect(
      pickSides(
        main: main(recipes: {'garlic bread'}),
        count: 0,
        fromList: true,
        candidates: candidates,
        rng: Random(1),
      ),
      isEmpty,
    );
  });

  test('a tag on the list stands for every side with it', () {
    final m = main(tags: {'veggie'});
    expect(goesWith(m, broccoli), isTrue);
    expect(goesWith(m, peas), isTrue);
    expect(goesWith(m, mash), isFalse);
    expect(goesWith(main(recipes: {'soup'}), soup), isTrue);
  });

  test('"Only these sides": only the list, even when the plan says random '
      '(the tick wins)', () {
    final m = main(recipes: {'garlic bread'}, tags: {'veggie'}, only: true);
    for (final fromList in [true, false]) {
      expect(tally(m, fromList: fromList).keys.toSet(), {
        'garlic bread',
        'broccoli',
        'peas',
      });
    }
    // More than the list holds: only what it holds.
    final picked = pickSides(
      main: main(recipes: {'garlic bread', 'caesar salad'}, only: true),
      count: 4,
      fromList: true,
      candidates: candidates,
      rng: Random(3),
    );
    expect(picked.map((s) => s.id).toSet(), {'garlic bread', 'caesar salad'});
  });

  test('not ticked: mostly the list, now and then another side', () {
    final m = main(recipes: {'garlic bread', 'caesar salad'});
    final counts = tally(m, fromList: true);
    final listed =
        (counts['garlic bread'] ?? 0) + (counts['caesar salad'] ?? 0);
    expect(listed, inInclusiveRange(140, 185)); // listShare 0.8 of 200
    expect(counts.keys, containsAll(['broccoli', 'peas', 'mashed potatoes']));
    // Tomato soup isn't a side and isn't listed.
    expect(counts.containsKey('soup'), isFalse);
  });

  test('random sides, or no list: any side, the listed ones included', () {
    final m = main(recipes: {'soup'});
    final counts = tally(m, fromList: false);
    expect(counts.keys.toSet(), {
      'garlic bread',
      'caesar salad',
      'broccoli',
      'peas',
      'mashed potatoes',
      'soup',
    });
    // No list, "from the list": still any side.
    expect(tally(main(), fromList: true).keys.toSet(), {
      'garlic bread',
      'caesar salad',
      'broccoli',
      'peas',
      'mashed potatoes',
    });
    // Ticked with an empty list: the tick means nothing.
    expect(tally(main(only: true), fromList: true).length, 5);
  });

  test('different sides in one meal, never the main itself', () {
    final m = main(recipes: {'garlic bread', 'parm'});
    for (var seed = 0; seed < 50; seed++) {
      final picked = pickSides(
        main: m,
        count: 3,
        fromList: true,
        candidates: [...candidates, m, garlicBread],
        rng: Random(seed),
      );
      expect(picked, hasLength(3));
      expect(picked.map((s) => s.id).toSet(), hasLength(3));
      expect(picked.any((s) => s.id == 'parm'), isFalse);
    }
  });

  test('when the list runs out, other sides fill the meal', () {
    final picked = pickSides(
      main: main(recipes: {'garlic bread'}),
      count: 3,
      fromList: true,
      candidates: candidates,
      rng: Random(7),
    );
    expect(picked, hasLength(3));
    expect(picked.map((s) => s.id), contains('garlic bread'));
  });

  test('sides used elsewhere in the plan only when nothing else is left', () {
    final m = main(recipes: {'garlic bread', 'caesar salad'}, only: true);
    for (var seed = 0; seed < 30; seed++) {
      final one = pickSides(
        main: m,
        count: 1,
        fromList: true,
        candidates: candidates,
        rng: Random(seed),
        alreadyUsed: {'garlic bread'},
      );
      expect(one.single.id, 'caesar salad');
      final two = pickSides(
        main: m,
        count: 2,
        fromList: true,
        candidates: candidates,
        rng: Random(seed),
        alreadyUsed: {'garlic bread', 'caesar salad'},
      );
      expect(two.map((s) => s.id).toSet(), {'garlic bread', 'caesar salad'});
    }
  });

  test('fewer sides than asked when there aren\'t enough', () {
    expect(
      pickSides(
        main: main(),
        count: 3,
        fromList: false,
        candidates: [garlicBread, soup],
        rng: Random(1),
      ).map((s) => s.id),
      ['garlic bread'],
    );
  });

  test('a side is a recipe with the course Side', () {
    expect(isSideCourse(['Side']), isTrue);
    expect(isSideCourse(['Main', ' side ']), isTrue);
    expect(isSideCourse(['Salad']), isFalse);
    expect(isSideCourse([]), isFalse);
  });
}
