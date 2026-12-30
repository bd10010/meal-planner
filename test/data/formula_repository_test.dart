import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart' show useOwnFoods;
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/planner/planner.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/formulas/formula_format.dart';

import '../helpers.dart';

/// Meal formulas saved on the phone (D-415), and what their parts can name.
void main() {
  late AppDatabase db;
  late FormulaRepository repo;
  setUp(() {
    db = testDatabase();
    repo = FormulaRepository(db);
  });
  tearDown(() async {
    useOwnFoods(const []);
    await db.close();
  });

  const lunch = MealFormula(
    id: '',
    name: ' Sandwich lunch ',
    meals: {MealSlot.lunch, MealSlot.snack},
    parts: [
      FormulaPart(tagIds: ['t1']),
      FormulaPart(count: 3, recipeIds: ['r2', 'r1'], anySide: true),
    ],
  );

  test('saved, changed, deleted and brought back; by name', () async {
    final id = await repo.save(lunch);
    await repo.save(const MealFormula(id: '', name: 'chicken dinner'));
    expect(
      [for (final f in await repo.all()) f.name],
      ['chicken dinner', 'Sandwich lunch'],
    );
    final saved = (await repo.byId(id))!;
    expect(saved, lunch.copyWith(id: id, name: 'Sandwich lunch'));

    await repo.save(saved.copyWith(name: 'Lunchbox'));
    expect((await repo.byId(id))!.name, 'Lunchbox');
    expect(await repo.all(), hasLength(2));

    await repo.delete(id);
    expect(await repo.byId(id), isNull);
    expect(await PlanRepository(db).mealFormulas(), hasLength(1));
    await repo.restore(id);
    expect((await repo.byId(id))!.parts, lunch.parts);
  });

  test('the choices: own recipes and simple foods, no restaurant food; tags '
      'with a recipe, but not Side; too few to fill a part', () async {
    final tags = TagRepository(db);
    final sandwich = await tags.addTag(TagKind.custom, 'Sandwich');
    final unused = await tags.addTag(TagKind.custom, 'Unused');
    final side = await tagId(db, 'Side');
    final turkey = await addRecipe(db, 'Turkey', tagIds: {sandwich.id});
    final ham = await addRecipe(db, 'Ham', tagIds: {sandwich.id});
    await addRecipe(db, 'Slaw', tagIds: {side});
    final foods = OwnFoodRepository(db);
    final chips = await foods.save(
      OwnFood(id: '', name: 'Chips', per: parseFoodAmount('1 bag')!),
    );
    await foods.save(
      OwnFood(
        id: '',
        name: 'Burger',
        per: parseFoodAmount('1')!,
        bought: BoughtFrom.restaurant,
        place: 'Diner',
      ),
    );

    var c = await repo.watchChoices().first;
    expect(c.titles.values, containsAll(['Turkey', 'Ham', 'Slaw', 'Chips']));
    expect(c.titles.values, isNot(contains('Burger')));
    expect([for (final i in c.items) i.title], ['Chips']);
    expect([for (final t in c.tags) t.name], ['Sandwich']);

    final chipsId = (await foods.sideItemOf(chips))!.id;
    final any = FormulaPart(tagIds: [sandwich.id]);
    expect(partText(any, c), 'Any Sandwich');
    expect(c.countOf(any), 2);
    expect(c.tooFew(any), isFalse);
    expect(c.tooFew(any.copyWith(count: 3)), isTrue);
    expect(tooFewText(any, c), 'Only 2 dishes to pick from');
    // One it has twice, by its tag and by name, counts once.
    expect(c.countOf(any.copyWith(recipeIds: [turkey, chipsId])), 3);
    expect(c.countOf(const FormulaPart(anySide: true)), isNull);
    expect(c.countOf(FormulaPart(tagIds: [unused.id])), 0);

    // A deleted one is no longer a choice, nor named.
    await RecipeRepository(db).delete(ham);
    c = await repo.watchChoices().first;
    expect(c.countOf(any), 1);
    expect(tooFewText(any, c), 'Only 1 dish to pick from');
    expect(partText(FormulaPart(recipeIds: [ham]), c), 'Nothing left to pick');
  });

  test('a part and a formula in words', () {
    const c = FormulaChoices(
      titles: {
        'a': 'Chips',
        'b': 'Raisins',
        'c': 'Yogurt',
        'd': 'Nuts',
        'e': 'Pear',
      },
      tagNames: {'t': 'Sandwich'},
    );
    String text(int n, List<String> ids) =>
        partText(FormulaPart(count: n, recipeIds: ids), c);
    expect(text(1, ['a']), 'Chips');
    expect(text(2, ['a']), '2 × Chips');
    expect(text(1, ['a', 'b']), 'Chips or Raisins');
    expect(text(1, ['a', 'b', 'c']), 'Chips, Raisins or Yogurt');
    expect(text(3, ['a', 'b', 'c', 'd']), '3 of Chips, Raisins, Yogurt, Nuts');
    expect(
      text(3, ['a', 'b', 'c', 'd', 'e']),
      '3 of Chips, Raisins, Yogurt and 2 more',
    );
    const f = MealFormula(
      id: 'f',
      name: 'f',
      meals: {MealSlot.dinner, MealSlot.lunch},
      parts: [
        FormulaPart(tagIds: ['t']),
        FormulaPart(count: 3, anySide: true),
      ],
    );
    expect(formulaText(f, c), 'Any Sandwich + 3 × Any side');
    expect(formulaMeals(f), 'Lunch, Dinner');
  });
}
