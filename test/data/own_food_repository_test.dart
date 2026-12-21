import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/plan_repository.dart';
import 'package:meal_planner/data/repositories/recipe_repository.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late OwnFoodRepository repo;

  setUp(() {
    db = testDatabase();
    repo = OwnFoodRepository(db);
  });
  tearDown(() async {
    useOwnFoods(const []);
    await db.close();
  });

  OwnFood bar({String id = ''}) => OwnFood(
    id: id,
    name: ' Kroger protein bar ',
    per: parseFoodAmount('1 bar (60 g)')!,
    kcal: 190,
    protein: 20,
    fat: 7,
    carbs: 22,
    priceCents: 599,
    priceFor: parseFoodAmount('6 bars'),
  );

  test(
    'save, read back, change, delete and restore; the matcher follows',
    () async {
      final id = await repo.save(bar());
      var all = await repo.all();
      expect(all.single.id, id);
      expect(all.single.name, 'Kroger protein bar');
      expect(all.single.per, parseFoodAmount('1 bar (60 g)'));
      expect(all.single.priceFor, parseFoodAmount('6 bars'));
      expect(all.single.priceCents, 599);
      expect(matchFood('2 kroger protein bars')?.id, 'own:$id');

      await repo.save(
        OwnFood(
          id: id,
          name: 'Kroger protein bar',
          per: parseFoodAmount('1 bar')!,
          kcal: 200,
        ),
      );
      all = await repo.all();
      expect(all, hasLength(1));
      expect((all.single.kcal, all.single.priceCents), (200.0, null));
      expect(matchFood('kroger protein bar')!.priced, isFalse);

      await repo.delete(id);
      expect(await repo.all(), isEmpty);
      expect(matchFood('kroger protein bar'), isNull);
      await repo.restore(id);
      expect(await repo.all(), hasLength(1));
      expect(matchFood('kroger protein bar')?.id, 'own:$id');
    },
  );

  test('a library list redoes its estimate when one is added', () async {
    final recipes = RecipeRepository(db);
    await recipes.saveRecipe(
      RecipeDraft(
        title: 'Snack plate',
        servings: 1,
        ingredients: ingredientDraftsFromText(
          '2 kroger protein bars',
          newId: newId,
        ),
      ),
    );
    final cards = recipes
        .watchLibrary(const LibraryFilter())
        .map((c) => c.single.protein);
    final seen = <double?>[];
    final sub = cards.listen(seen.add);
    await pumpEventQueue();
    expect(seen.last, isNull);
    await repo.save(bar());
    await pumpEventQueue();
    expect(seen.last, closeTo(40, 0.01));
    await sub.cancel();
  });

  test(
    'ingredientNames: most used first, one per name, live recipes only',
    () async {
      final recipes = RecipeRepository(db);
      Future<String> save(String title, String lines) => recipes.saveRecipe(
        RecipeDraft(
          title: title,
          ingredients: ingredientDraftsFromText(lines, newId: newId),
        ),
      );
      await save('A', '1 cup rice\n2 eggs');
      await save('B', '1 cup Rice\n1 onion');
      final gone = await save('C', '1 tsp saffron');
      await recipes.delete(gone);
      final names = await recipes.ingredientNames();
      expect(names.first.toLowerCase(), 'rice');
      expect(names.where((n) => n.toLowerCase() == 'rice'), hasLength(1));
      expect(names, containsAll(['eggs', 'onion']));
      expect(names, isNot(contains('saffron')));
    },
  );

  group('single items: each own ingredient has a one-line recipe (D-108)', () {
    OwnFood chips({String id = '', String amount = '1 bag (28 g)'}) => OwnFood(
      id: id,
      name: 'Chips',
      per: parseFoodAmount(amount)!,
      kcal: 150,
      protein: 2,
      fat: 10,
      carbs: 15,
      meals: const {MealSlot.lunch, MealSlot.snack},
    );

    Future<List<Recipe>> items() =>
        (db.select(db.recipes)..where((r) => r.ownFoodId.isNotNull())).get();

    test('made with its line and numbers, kept out of the Library and the '
        'name check, and kept in step', () async {
      final recipes = RecipeRepository(db);
      final id = await repo.save(chips());
      expect((await repo.all()).single.meals, {MealSlot.lunch, MealSlot.snack});

      final item = (await items()).single;
      expect(
        (item.title, item.servings, item.ownFoodId, item.caloriesPerServing),
        ('Chips', 1, id, 150.0),
      );
      final detail = (await recipes.loadRecipe(item.id))!;
      final line = detail.ingredients.single;
      expect(
        (line.rawText, line.name, line.quantity, line.unit),
        ('1 bag Chips', 'Chips', 1.0, 'bag'),
      );

      expect(await recipes.watchLibrary(const LibraryFilter()).first, isEmpty);
      expect(await recipes.watchCount().first, 0);
      expect(await recipes.sameNameAs('chips'), isNull);
      await recipes.saveRecipe(const RecipeDraft(title: 'Chips'));
      expect(await recipes.watchCount().first, 1);

      // Publishing again writes nothing when nothing changed.
      final before = (await items()).single.updatedAt;
      await repo.publish();
      expect((await items()).single.updatedAt, before);

      // A change follows, on the same recipe.
      await repo.save(chips(id: id, amount: '2 oz'));
      final changed = (await items()).single;
      expect(changed.id, item.id);
      expect(
        (await recipes.loadRecipe(item.id))!.ingredients.single.rawText,
        '2 oz Chips',
      );

      // Deleted with the ingredient, back with Undo.
      await repo.delete(id);
      expect((await items()).single.deletedAt, isNotNull);
      await repo.restore(id);
      expect((await items()).single.deletedAt, isNull);
    });

    test('the planner sees it as a single item with its meals and '
        'calories; "Pick sides" offers it', () async {
      await repo.save(chips());
      await repo.save(
        OwnFood(id: '', name: 'Salsa', per: parseFoodAmount('2 tbsp')!),
      );
      final planned = {
        for (final r in await PlanRepository(db).plannerRecipes()) r.title: r,
      };
      final c = planned['Chips']!;
      expect(
        (c.isItem, c.isSide, c.sideOnly, c.kcal),
        (true, true, true, 150.0),
      );
      expect(c.mealSlots, {MealSlot.lunch, MealSlot.snack});
      expect(planned['Salsa']!.mealSlots, isEmpty);
      final choices = await RecipeRepository(db).watchSideChoices().first;
      expect([for (final i in choices.items) i.title], ['Chips', 'Salsa']);
      expect(choices.recipes, isEmpty);
    });
  });
}
