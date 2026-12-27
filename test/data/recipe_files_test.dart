import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/photos/photo_store.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/sharing/recipe_files.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_file.dart';

import '../helpers.dart' show testDatabase, tagId;

/// One phone: its database, photos and recipe files.
class Phone {
  Phone()
    : db = testDatabase(),
      docs = Directory.systemTemp.createTempSync('meal_planner_phone_') {
    photos = PhotoStore(docs);
    recipes = RecipeRepository(db);
    files = RecipeFiles(db, recipes, photos);
  }

  final AppDatabase db;
  final Directory docs;
  late final PhotoStore photos;
  late final RecipeRepository recipes;
  late final RecipeFiles files;

  Future<void> close() async {
    await db.close();
    docs.deleteSync(recursive: true);
  }

  Future<String> tag(String name) => tagId(db, name);

  Future<String> addTag(TagKind kind, String name) async =>
      (await TagRepository(db).addTag(kind, name)).id;
}

late Phone mine;
late Phone theirs;

void main() {
  // Two phones: two separate in-memory databases, on purpose.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    mine = Phone();
    theirs = Phone();
  });
  tearDown(() async {
    await mine.close();
    await theirs.close();
  });

  /// "Sheet-pan Chicken" on [mine], with a photo, two ways to cook, a
  /// step for one of them with its own photo, tags (one only this phone
  /// has), and sides: a recipe, a tag, and a recipe the other phone lacks.
  Future<String> chicken() async {
    final rice = await mine.recipes.saveRecipe(
      const RecipeDraft(title: 'Garlic Rice'),
    );
    final slaw = await mine.recipes.saveRecipe(
      const RecipeDraft(title: 'Kimchi slaw'),
    );
    final cover = mine.photos.saveBytes([1, 2, 3], '.jpg');
    final stepPhoto = mine.photos.saveBytes([4, 5], '.png');
    final spicy = await mine.addTag(TagKind.custom, 'Spicy');
    return mine.recipes.saveRecipe(
      RecipeDraft(
        title: 'Sheet-pan Chicken',
        coverPhoto: cover,
        servings: 3,
        cookMinutes: 35,
        sourceType: RecipeSource.sample,
        tagIds: {await mine.tag('American'), await mine.tag('Dinner'), spicy},
        variants: [
          VariantDraft(
            id: 'v-oven',
            name: 'Oven',
            methodTagId: await mine.tag('Oven'),
          ),
          VariantDraft(
            id: 'v-air',
            name: 'Air fryer',
            methodTagId: await mine.tag('Air fryer'),
          ),
        ],
        steps: [
          const StepDraft(id: 's-1', text: 'Season the chicken.'),
          StepDraft(
            id: 's-2',
            text: 'Roast at 425°F.',
            photo: stepPhoto,
            timerSeconds: 2100,
            variantId: 'v-oven',
          ),
        ],
        ingredients: ingredientDraftsFromText(
          '1 ½ lb chicken thighs\n2 cloves garlic',
          newId: newId,
        ),
        tools: const ['Sheet pan'],
        sideCount: 1,
        onlyListedSides: true,
        goesWith: [
          SideDraft.recipe(rice),
          SideDraft.tag(await mine.tag('Salad')),
          SideDraft.recipe(slaw),
        ],
      ),
    );
  }

  test('a recipe sent to another phone comes out as its own', () async {
    final id = await chicken();
    final rice = await theirs.recipes.saveRecipe(
      const RecipeDraft(title: 'garlic rice'),
    );

    final file = (await mine.files.write(id))!;
    expect(file.name, 'Sheet-pan Chicken.mealplan');
    final got = await theirs.files.open(file.bytes);
    final d = got.draft;

    expect(d.id, isNull);
    expect(d.title, 'Sheet-pan Chicken');
    expect(d.servings, 3);
    expect(d.cookMinutes, 35);
    expect(d.tools, ['Sheet pan']);
    // A sample there is an ordinary recipe here.
    expect(d.sourceType, RecipeSource.manual);

    // This phone's own tags, matched by name; Spicy isn't here.
    expect(d.tagIds, {
      await theirs.tag('American'),
      await theirs.tag('Dinner'),
    });
    expect(got.missingTags, ['Spicy']);
    expect(
      [for (final v in d.variants) v.methodTagId],
      [await theirs.tag('Oven'), await theirs.tag('Air fryer')],
    );

    // New ids, with the step still pointing at its variant.
    final oven = d.variants.first;
    expect(oven.id, isNot('v-oven'));
    expect(d.steps.map((s) => s.id), isNot(contains('s-1')));
    expect(d.steps[1].variantId, oven.id);
    expect(d.steps[0].variantId, isNull);
    expect(
      [for (final i in d.ingredients) i.name],
      ['chicken thighs', 'garlic'],
    );

    // Sides: their Garlic rice (by name), the tag Salad; no Kimchi slaw.
    expect(d.goesWith, [
      SideDraft.recipe(rice),
      SideDraft.tag(await theirs.tag('Salad')),
    ]);
    expect(got.sideNames[SideDraft.recipe(rice)], 'garlic rice');
    expect(got.missingSides, ['Kimchi slaw']);
    expect(d.sideCount, 1);
    expect(d.onlyListedSides, isTrue);

    // Photos are this phone's files now.
    expect(theirs.photos.file(d.coverPhoto!).readAsBytesSync(), [1, 2, 3]);
    expect(theirs.photos.file(d.steps[1].photo!).readAsBytesSync(), [4, 5]);
    expect(d.steps[1].photo, endsWith('.png'));

    // Nothing is saved until the owner saves it.
    final before = await theirs.db.select(theirs.db.recipes).get();
    expect(before.map((r) => r.title), ['garlic rice']);
    final saved = await theirs.recipes.saveRecipe(d);
    final detail = (await theirs.recipes.loadRecipe(saved))!;
    expect(detail.steps.length, 2);
    expect(detail.goesWith.map((g) => g.name), ['garlic rice', 'Salad']);
  });

  test('the same file opened twice saves twice under two names', () async {
    final file = (await mine.files.write(await chicken()))!;
    final first = await theirs.files.open(file.bytes);
    final second = await theirs.files.open(file.bytes);
    await theirs.recipes.saveRecipe(first.draft);
    // Same name: D-027's check, as for any new recipe.
    expect(
      () => theirs.recipes.saveRecipe(second.draft),
      throwsA(isA<Exception>()),
    );
    final again = second.draft;
    await theirs.recipes.saveRecipe(
      RecipeDraft(
        title: 'Sheet-pan Chicken (Sam)',
        variants: again.variants,
        steps: again.steps,
        ingredients: again.ingredients,
      ),
    );
    final titles = [
      for (final r in await theirs.db.select(theirs.db.recipes).get()) r.title,
    ];
    expect(titles, ['Sheet-pan Chicken', 'Sheet-pan Chicken (Sam)']);
  });

  test(
    'sent back to the first phone, nothing of the original changes',
    () async {
      final id = await chicken();
      final there = await theirs.files.open(
        (await mine.files.write(id))!.bytes,
      );
      final theirId = await theirs.recipes.saveRecipe(
        RecipeDraft(
          title: 'Sam’s Chicken',
          variants: there.draft.variants,
          steps: there.draft.steps,
          ingredients: there.draft.ingredients,
        ),
      );
      final back = await mine.files.open(
        (await theirs.files.write(theirId))!.bytes,
      );
      await mine.recipes.saveRecipe(back.draft);
      final original = (await mine.recipes.loadRecipe(id))!;
      expect(original.steps.map((s) => s.id), ['s-1', 's-2']);
      expect(original.variants.map((v) => v.id), ['v-oven', 'v-air']);
    },
  );

  test("a photo that's gone is left out of the file", () async {
    final id = await chicken();
    final cover = (await mine.recipes.loadRecipe(id))!.recipe.coverPhoto!;
    await mine.photos.delete(cover);
    final sent = readRecipeFile((await mine.files.write(id))!.bytes);
    expect(sent.draft.coverPhoto, isNull);
    expect(sent.photos.length, 1);
  });

  test('a deleted recipe has no file', () async {
    final id = await chicken();
    await mine.recipes.delete(id);
    expect(await mine.files.write(id), isNull);
  });

  test('recipeFileName', () {
    expect(recipeFileName('Mac & Cheese'), 'Mac & Cheese');
    expect(recipeFileName('Chili: A/B "best"?'), 'Chili A B best');
    expect(recipeFileName('...'), 'Recipe');
    expect(recipeFileName('a' * 80).length, 60);
  });
}
