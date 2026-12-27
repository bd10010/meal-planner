import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/seed/sample_recipes.dart';
import 'package:meal_planner/domain/ingredients/ingredient_line_parser.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late RecipeRepository recipes;
  late TagRepository tags;

  setUp(() {
    db = testDatabase();
    recipes = RecipeRepository(db);
    tags = TagRepository(db);
  });
  tearDown(() => db.close());

  Future<List<RecipeDetail>> loadAll() async => [
    for (final c in await recipes.watchLibrary(const LibraryFilter()).first)
      (await recipes.loadRecipe(c.id))!,
  ];

  test('loads every sample once; a second load adds none', () async {
    expect(await loadSampleRecipes(recipes, tags), sampleRecipes.length);
    expect(sampleRecipes.length, 25);
    expect(await loadSampleRecipes(recipes, tags), 0);
    expect(await recipes.watchCount().first, 25);
  });

  test("a sample whose name the owner's own recipe has is skipped "
      '(D-027)', () async {
    final first = sampleRecipes.first.title;
    await addRecipe(db, first.toUpperCase());
    expect(await loadSampleRecipes(recipes, tags), sampleRecipes.length - 1);
    expect(await recipes.watchCount().first, sampleRecipes.length);
  });

  test('the library shows them in the listed order', () async {
    await loadSampleRecipes(recipes, tags);
    final cards = await recipes.watchLibrary(const LibraryFilter()).first;
    expect(
      [for (final c in cards) c.title],
      [for (final s in sampleRecipes) s.title],
    );
  });

  test('no sample has a cost or nutrition of its own: the estimate shows '
      '(D-080)', () async {
    await loadSampleRecipes(recipes, tags);
    for (final d in await loadAll()) {
      expect(d.recipe.costPerServingCents, isNull, reason: d.recipe.title);
      expect(d.ownNutrition.isEmpty, isTrue, reason: d.recipe.title);
    }
  });

  test('every sample has a meal type and is marked as a sample', () async {
    await loadSampleRecipes(recipes, tags);
    for (final d in await loadAll()) {
      expect(d.recipe.sourceType, RecipeSource.sample, reason: d.recipe.title);
      expect(
        d.tagsOf(TagKind.mealType),
        isNotEmpty,
        reason: '${d.recipe.title} has no meal type',
      );
    }
  });

  test('every ingredient line reads with a name, and an amount if it starts '
      'with a number', () {
    for (final s in sampleRecipes) {
      for (final line in parseIngredientLines(s.ingredients)) {
        if (line is! IngredientLine) continue;
        final where = '${s.title}: "${line.raw}"';
        expect(line.name, isNotEmpty, reason: where);
        if (RegExp(r'^\d').hasMatch(line.raw)) {
          expect(line.quantity, isNotNull, reason: where);
        }
      }
    }
  });

  test('each cooking method has steps of its own', () async {
    await loadSampleRecipes(recipes, tags);
    var withVariants = 0;
    for (final d in await loadAll()) {
      if (d.variants.isEmpty) continue;
      withVariants++;
      expect(d.variants.length, greaterThan(1), reason: d.recipe.title);
      for (final v in d.variants) {
        expect(
          d.steps.where((s) => s.variantId == v.id),
          isNotEmpty,
          reason: '${d.recipe.title}: ${v.name}',
        );
        expect(v.methodTagId, isNotNull);
        expect(d.tags.map((t) => t.id), contains(v.methodTagId));
      }
    }
    expect(withVariants, 5);
  });

  test('removing the samples keeps my own recipes, and undo brings them '
      'back', () async {
    await addRecipe(db, 'My own soup');
    await loadSampleRecipes(recipes, tags);
    expect(await recipes.watchCount().first, 26);

    final removed = await recipes.deleteSamples();
    expect(removed, hasLength(25));
    final left = await recipes.watchLibrary(const LibraryFilter()).first;
    expect([for (final c in left) c.title], ['My own soup']);

    await recipes.restoreAll(removed);
    expect(await recipes.watchCount().first, 26);
  });
}
