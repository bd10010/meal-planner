import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_choice.dart';
import 'package:meal_planner/domain/pantry/pantry_use.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';

void main() {
  const flat = PantryChoice.shared('flat');
  PantryItem onions(String id, double n, {String? pantry}) => PantryItem(
    id: id,
    name: 'onions',
    key: 'onion',
    quantity: n,
    place: PantryPlace.cupboard,
    addedOn: Day(2027, 1, 4),
    pantryId: pantry,
  );
  ShoppingSource need(double n, {String? plan}) => ShoppingSource(
    mealId: 'm$n$plan',
    day: Day(2027, 1, 9),
    slot: MealSlot.dinner,
    recipeTitle: 'Chili',
    name: 'onion',
    quantity: n,
    sharedPlanId: plan,
  );

  test('a choice survives being stored, and holds only its own food', () {
    for (final c in [PantryChoice.mine, PantryChoice.none, flat]) {
      expect(PantryChoice.parse(c.value), c);
    }
    expect(PantryChoice.parse(null), isNull);
    final mine = onions('a', 1), ours = onions('b', 1, pantry: 'flat');
    expect(
      [PantryChoice.mine.has(mine), PantryChoice.mine.has(ours)],
      [true, false],
    );
    expect([flat.has(mine), flat.has(ours)], [false, true]);
    expect(
      [PantryChoice.none.has(mine), PantryChoice.none.has(ours)],
      [false, false],
    );
  });

  test('a plan with no pick follows your own meals; a pantry you left counts '
      'as no pick', () {
    const none = PantryChoices();
    expect(
      (none.own, none.forPlan('game')),
      (PantryChoice.mine, PantryChoice.mine),
    );
    const c = PantryChoices(
      own: flat,
      plans: {
        'game': PantryChoice.none,
        'trip': PantryChoice.mine,
        'old': PantryChoice.shared('left'),
      },
      live: {'flat'},
    );
    expect(c.own, flat);
    expect(c.forPlan(null), flat);
    expect(c.forPlan('game'), PantryChoice.none);
    expect(c.forPlan('trip'), PantryChoice.mine);
    expect(c.forPlan('old'), flat);
    expect(
      [c.picked('game'), c.picked('old'), c.picked('new')],
      [true, false, false],
    );
    const left = PantryChoices(own: flat);
    expect(left.own, PantryChoice.mine);
  });

  test('one list, two pantries: each meal is covered only by its own plan\'s, '
      'and food is never counted twice', () {
    const picks = PantryChoices(
      own: flat,
      plans: {'game': PantryChoice.none},
      live: {'flat'},
    );
    CoverKind cover(
      List<ShoppingSource> sources,
      List<PantryItem> items, {
      List<ShoppingSource> before = const [],
    }) => pantryCover(
      buildShoppingLines(sources),
      items,
      before: before,
      uses: (s, i) => picks.forPlan(s.sharedPlanId).has(i),
    ).values.single.kind;

    final ours = onions('b', 4, pantry: 'flat'), mine = onions('a', 9);
    expect(cover([need(2)], [ours]), CoverKind.full);
    expect(cover([need(2)], [mine]), CoverKind.none);
    expect(cover([need(2, plan: 'game')], [ours, mine]), CoverKind.none);
    expect(cover([need(2), need(1, plan: 'game')], [ours]), CoverKind.part);
    expect(cover([need(3), need(2)], [ours]), CoverKind.part);
    // Meals before the shop use only their own pantry first.
    expect(cover([need(3)], [ours], before: [need(2)]), CoverKind.part);
    expect(
      cover([need(3)], [ours], before: [need(2, plan: 'game')]),
      CoverKind.full,
    );
  });
}
