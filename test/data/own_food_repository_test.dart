import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/plan_repository.dart';
import 'package:meal_planner/data/repositories/recipe_repository.dart';
import 'package:meal_planner/data/repositories/shopping_repository.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/shopping/shopping_list.dart';
import 'package:meal_planner/domain/planner/day.dart';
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
      final gone = await save('C', '1 tsp fenugreek');
      await recipes.delete(gone);
      final names = await recipes.ingredientNames();
      expect(names.first.toLowerCase(), 'rice');
      expect(names.where((n) => n.toLowerCase() == 'rice'), hasLength(1));
      expect(names, containsAll(['eggs', 'onion']));
      expect(names, isNot(contains('fenugreek')));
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

  group('drinks (D-210)', () {
    OwnFood drink(String name, {Set<MealSlot> meals = const {}}) => OwnFood(
      id: '',
      name: name,
      per: parseFoodAmount('1 cup (244 g)')!,
      kcal: 122,
      meals: meals,
      course: ItemCourse.drink,
    );

    test('a drink item: course "drink" to the planner, never a side; in '
        "the meals' drinks with recipes tagged Drink", () async {
      await repo.save(drink('Milk', meals: {MealSlot.breakfast}));
      await repo.save(
        OwnFood(
          id: '',
          name: 'Chips',
          per: parseFoodAmount('1 bag (28 g)')!,
          meals: const {MealSlot.lunch},
        ),
      );
      final drinkTag = await (db.select(
        db.tags,
      )..where((t) => t.name.equals('Drink'))).getSingle();
      final recipes = RecipeRepository(db);
      await recipes.saveRecipe(
        RecipeDraft(title: 'Lemonade', tagIds: {drinkTag.id}),
      );
      await recipes.saveRecipe(const RecipeDraft(title: 'Chili'));

      final planned = {
        for (final r in await PlanRepository(db).plannerRecipes()) r.title: r,
      };
      final milk = planned['Milk']!;
      expect((milk.isItem, milk.isDrinkItem, milk.isSide), (true, true, false));
      expect(milk.mealSlots, {MealSlot.breakfast});
      expect(milk.canBe(DishCourse.drink), isTrue);
      expect(planned['Chips']!.isDrinkItem, isFalse);
      expect(planned['Lemonade']!.isDrinkItem, isFalse);

      // "Pick sides" leaves the drink out (D-210).
      final sides = await recipes.watchSideChoices().first;
      expect([for (final i in sides.items) i.title], ['Chips']);
      // A meal's "Drink…" offers both drinks, nothing else.
      expect(
        [for (final d in await recipes.watchDrinkChoices().first) d.title],
        ['Lemonade', 'Milk'],
      );
    });

    test('marked a food again, it is a side again', () async {
      final id = await repo.save(drink('Milk'));
      final milk = (await repo.all()).single;
      expect(milk.isDrink, isTrue);
      await repo.save(
        OwnFood(id: id, name: milk.name, per: milk.per, kcal: milk.kcal),
      );
      expect((await repo.all()).single.isDrink, isFalse);
      final recipes = RecipeRepository(db);
      expect(await recipes.watchDrinkChoices().first, isEmpty);
      expect((await recipes.watchSideChoices().first).items, hasLength(1));
    });
  });

  group('restaurant and store food (D-180)', () {
    OwnFood burger({String id = '', Set<MealSlot> meals = const {}}) => OwnFood(
      id: id,
      name: 'Cheeseburger',
      per: parseFoodAmount('1 burger')!,
      kcal: 300,
      protein: 15,
      fat: 13,
      carbs: 32,
      priceCents: 279,
      place: "McDonald's",
      bought: BoughtFrom.restaurant,
      meals: meals,
    );
    OwnFood pizza() => OwnFood(
      id: '',
      name: 'Frozen pizza',
      per: parseFoodAmount('1 pizza (560 g)')!,
      kcal: 1320,
      protein: 52,
      priceCents: 599,
      place: 'Walmart',
      bought: BoughtFrom.store,
    );

    test("a restaurant's: its recipe has the place in its name, its own "
        'cost and no ingredient; never an ingredient to the matcher; not '
        'a side; on the shopping list never', () async {
      final id = await repo.save(burger());
      final saved = (await repo.all()).single;
      expect(
        (saved.place, saved.bought, saved.itemTitle),
        ("McDonald's", BoughtFrom.restaurant, "McDonald's Cheeseburger"),
      );
      final bought = await repo.watchBought().first;
      expect(bought.single.food.id, id);
      final recipe = (await (db.select(
        db.recipes,
      )..where((r) => r.id.equals(bought.single.recipeId))).getSingle());
      expect(
        (recipe.title, recipe.costPerServingCents, recipe.caloriesPerServing),
        ("McDonald's Cheeseburger", 279, 300.0),
      );
      expect(
        (await RecipeRepository(db).loadRecipe(recipe.id))!.ingredients,
        isEmpty,
      );
      expect(ownFoods, isEmpty);
      expect(
        (await RecipeRepository(db).watchSideChoices().first).items,
        isEmpty,
      );

      // Planned for Tuesday's lunch: nothing to buy.
      final plans = PlanRepository(db);
      final week = PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27));
      await plans.addMeal(
        day: Day(2026, 12, 22),
        slot: MealSlot.lunch,
        recipeId: recipe.id,
        servings: 1,
        people: 1,
      );
      expect(
        buildShoppingLines(
          await ShoppingRepository(db).watchSources(week).first,
        ),
        isEmpty,
      );

      // Publishing again writes nothing; a new price follows.
      final before = recipe.updatedAt;
      await repo.publish();
      expect(
        (await (db.select(
          db.recipes,
        )..where((r) => r.id.equals(recipe.id))).getSingle()).updatedAt,
        before,
      );
      await repo.save(
        OwnFood(
          id: id,
          name: 'Cheeseburger',
          per: saved.per,
          kcal: 300,
          priceCents: 299,
          place: "McDonald's",
          bought: BoughtFrom.restaurant,
        ),
      );
      expect(
        (await (db.select(
              db.recipes,
            )..where((r) => r.id.equals(recipe.id))).getSingle())
            .costPerServingCents,
        299,
      );
    });

    test("a store's is a single item that goes on the shopping list", () async {
      await repo.save(pizza());
      expect([for (final f in ownFoods) f.match.single], ['Frozen pizza']);
      final bought = (await repo.watchBought().first).single;
      final plans = PlanRepository(db);
      await plans.addMeal(
        day: Day(2026, 12, 22),
        slot: MealSlot.dinner,
        recipeId: bought.recipeId,
        servings: 1,
        people: 1,
      );
      final lines = buildShoppingLines(
        await ShoppingRepository(
          db,
        ).watchSources(PlanPeriod(Day(2026, 12, 21), Day(2026, 12, 27))).first,
      );
      expect([for (final l in lines) l.name], ['Frozen pizza']);
      expect(
        (await RecipeRepository(
          db,
        ).watchSideChoices().first).items.single.title,
        'Frozen pizza',
      );
    });

    test('the planner: a main at the meals ticked, none when none is '
        'ticked', () async {
      await repo.save(burger(meals: const {MealSlot.lunch}));
      await repo.save(
        OwnFood(
          id: '',
          name: 'Crunchy Taco',
          per: parseFoodAmount('1 taco')!,
          kcal: 170,
          place: 'Taco Bell',
          bought: BoughtFrom.restaurant,
        ),
      );
      final planned = {
        for (final r in await PlanRepository(db).plannerRecipes()) r.title: r,
      };
      final b = planned["McDonald's Cheeseburger"]!;
      expect(
        (b.eatenOut, b.isItem, b.isSide, b.sideOnly, b.autoPlan, b.cents),
        (true, false, false, false, true, 279.0),
      );
      expect(b.mealSlots, {MealSlot.lunch});
      expect(b.sidesWith(2), 0);
      expect(planned['Taco Bell Crunchy Taco']!.autoPlan, isFalse);
    });

    test('the same name at another place is another food; the starter '
        'list adds once and removes only its own', () async {
      expect(sameFoodKey(burger()), "mcdonald's|cheeseburger");
      expect(
        sameFoodKey(OwnFood(id: '', name: 'Cheeseburger', per: burger().per)),
        'cheeseburger',
      );
      final first = await repo.addMissing([burger(), pizza()]);
      expect(first, 2);
      expect(await repo.addMissing([burger()]), 0);
    });

    test('sideItemOf (D-190): the one-line recipe of a food or store food, '
        "never a restaurant's or a deleted food's", () async {
      final barId = await repo.save(bar());
      final pizzaId = await repo.save(pizza());
      final burgerId = await repo.save(burger());
      expect((await repo.sideItemOf(barId))?.title, 'Kroger protein bar');
      final item = (await repo.sideItemOf(pizzaId))!;
      final recipe = await (db.select(
        db.recipes,
      )..where((r) => r.id.equals(item.id))).getSingle();
      expect(recipe.ownFoodId, pizzaId);
      expect(await repo.sideItemOf(burgerId), isNull);
      await repo.delete(barId);
      expect(await repo.sideItemOf(barId), isNull);
    });
  });
}
