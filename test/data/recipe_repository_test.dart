import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/estimate.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_names.dart';

late AppDatabase db;
late RecipeRepository repo;
late TagRepository tagRepo;

Future<Tag> tag(String name) =>
    (db.select(db.tags)..where((t) => t.name.equals(name))).getSingle();

RecipeDraft draft(
  String title, {
  String? id,
  String ingredients = '',
  Set<String> tagIds = const {},
  int? prep,
  int? cook,
  int? total,
  List<VariantDraft> variants = const [],
  List<StepDraft> steps = const [],
}) => RecipeDraft(
  id: id,
  title: title,
  prepMinutes: prep,
  cookMinutes: cook,
  totalMinutes: total,
  tagIds: tagIds,
  variants: variants,
  steps: steps,
  ingredients: ingredientDraftsFromText(ingredients, newId: newId),
);

Future<List<String>> titles([LibraryFilter f = const LibraryFilter()]) async =>
    [for (final c in await repo.watchLibrary(f).first) c.title];

void main() {
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = RecipeRepository(db);
    tagRepo = TagRepository(db);
  });
  tearDown(() => db.close());

  test('a new database has the owner profile and starter tags', () async {
    expect(await repo.meId(), isNotEmpty);
    final tags = await tagRepo.watchTags().first;
    expect(
      tags.where((t) => t.kind == TagKind.cuisine).length,
      greaterThan(30),
    );
    expect(
      tags.map((t) => t.name),
      containsAll(['Air fryer', 'Italian', 'Dinner']),
    );
    // Sorted by kind (enum order), then name.
    expect(tags.first.kind, TagKind.cuisine);
    expect(tags.first.name, 'American');
  });

  test('save and load a whole recipe', () async {
    final italian = await tag('Italian'), dinner = await tag('Dinner');
    final oven = await tag('Oven'), airFryer = await tag('Air fryer');
    final id = await repo.saveRecipe(
      draft(
        'Chicken parm',
        ingredients:
            '2 chicken breasts\n1 cup breadcrumbs\n\nSauce:\n1 can tomatoes',
        tagIds: {italian.id, dinner.id},
        prep: 15,
        cook: 25,
        variants: [
          VariantDraft(
            id: 'v-oven',
            name: 'Oven',
            methodTagId: oven.id,
            cookMinutes: 25,
          ),
          VariantDraft(
            id: 'v-air',
            name: 'Air fryer',
            methodTagId: airFryer.id,
            cookMinutes: 12,
          ),
        ],
        steps: const [
          StepDraft(id: 's1', text: 'Bread the chicken.'),
          StepDraft(
            id: 's2',
            text: 'Bake at 220°C.',
            variantId: 'v-oven',
            timerSeconds: 1500,
          ),
          StepDraft(
            id: 's3',
            text: 'Air fry at 200°C.',
            variantId: 'v-air',
            timerSeconds: 720,
          ),
          StepDraft(id: 's4', text: 'Top with sauce and cheese.'),
        ],
      ),
    );

    final d = (await repo.loadRecipe(id))!;
    expect(d.recipe.title, 'Chicken parm');
    expect(d.totalMinutes, 40);
    expect(d.tags.map((t) => t.name), ['Italian', 'Dinner']);
    expect(d.ingredients.map((i) => i.name), [
      'chicken breasts',
      'breadcrumbs',
      'tomatoes',
    ]);
    expect(d.ingredients.last.groupName, 'Sauce');
    expect(d.ingredients.every((i) => i.ingredientId != null), isTrue);
    expect(d.variants.map((v) => v.name), ['Oven', 'Air fryer']);
    expect(d.stepsFor('v-air').map((s) => s.id), ['s1', 's3', 's4']);
    // No variant chosen: the first one.
    expect(d.stepsFor(null).map((s) => s.id), ['s1', 's2', 's4']);
    expect(d.recipe.ownerId, await repo.meId());
  });

  test(
    'editing replaces the parts but keeps favorite, rating and createdAt',
    () async {
      final id = await repo.saveRecipe(
        draft('Soup', ingredients: '1 onion\n2 carrots'),
      );
      await repo.setFavorite(id, true);
      await repo.setRating(id, 4);
      final before = (await repo.loadRecipe(id))!;

      final edit = before.toDraft();
      await repo.saveRecipe(
        RecipeDraft(
          id: edit.id,
          title: 'Carrot soup',
          ingredients: ingredientDraftsFromText('3 carrots', newId: newId),
        ),
      );

      final after = (await repo.loadRecipe(id))!;
      expect(after.recipe.title, 'Carrot soup');
      expect(after.ingredients.map((i) => i.name), ['carrots']);
      expect(after.recipe.isFavorite, isTrue);
      expect(after.recipe.rating, 4);
      expect(after.recipe.createdAt, before.recipe.createdAt);
      expect(await titles(), ['Carrot soup']);
    },
  );

  test('nutrition per serving and its source are saved and loaded '
      '(D-085)', () async {
    Future<RecipeDraft> roundTrip(RecipeDraft d) async =>
        (await repo.loadRecipe(await repo.saveRecipe(d)))!.toDraft();

    const site = ServingNutrition(kcal: 350.63, protein: 21.43, fat: 18.85);
    final imported = await roundTrip(
      const RecipeDraft(
        title: 'Ramen stir fry',
        nutrition: site,
        nutritionSource: NutritionSource.site,
      ),
    );
    expect(imported.nutrition, site);
    expect(imported.nutritionSource, NutritionSource.site);

    // Numbers with no source were typed in; no numbers, no source.
    final typed = await roundTrip(
      const RecipeDraft(title: 'Typed', nutrition: ServingNutrition(kcal: 500)),
    );
    expect(typed.nutritionSource, NutritionSource.manual);
    final none = await roundTrip(
      const RecipeDraft(title: 'None', nutritionSource: NutritionSource.site),
    );
    expect(none.nutrition.isEmpty, isTrue);
    expect(none.nutritionSource, isNull);
  });

  test('the same ingredient name shares one canonical ingredient', () async {
    await repo.saveRecipe(draft('A', ingredients: '1 Onion'));
    await repo.saveRecipe(draft('B', ingredients: '2 onion, sliced'));
    final all = await db.select(db.ingredients).get();
    expect(all.map((i) => i.name), ['onion']);
  });

  test('a step for a removed variant becomes a shared step', () async {
    final id = await repo.saveRecipe(
      draft(
        'X',
        steps: const [StepDraft(id: 's', text: 'Go', variantId: 'gone')],
      ),
    );
    expect((await repo.loadRecipe(id))!.steps.single.variantId, isNull);
  });

  group('library filters', () {
    late Tag italian, mexican, dinner, lunch;

    setUp(() async {
      italian = await tag('Italian');
      mexican = await tag('Mexican');
      dinner = await tag('Dinner');
      lunch = await tag('Lunch');
      await repo.saveRecipe(
        draft(
          'Lasagna',
          ingredients: '1 lb ground beef\n9 lasagna noodles',
          tagIds: {italian.id, dinner.id},
          prep: 30,
          cook: 60,
        ),
      );
      await repo.saveRecipe(
        draft(
          'Tacos',
          ingredients: '1 lb ground beef\n8 tortillas',
          tagIds: {mexican.id, dinner.id},
          total: 20,
        ),
      );
      await repo.saveRecipe(
        draft(
          'Caprese sandwich',
          ingredients: '1 tomato\n1 ball mozzarella',
          tagIds: {italian.id, lunch.id},
          prep: 5,
        ),
      );
      await repo.saveRecipe(draft('Mystery stew'));
    });

    test('newest first', () async {
      expect(await titles(), [
        'Mystery stew',
        'Caprese sandwich',
        'Tacos',
        'Lasagna',
      ]);
    });

    test('search finds titles and ingredient names, any case', () async {
      expect(await titles(const LibraryFilter(search: 'TACO')), ['Tacos']);
      expect(await titles(const LibraryFilter(search: 'ground beef')), [
        'Tacos',
        'Lasagna',
      ]);
      expect(await titles(const LibraryFilter(search: '100%')), isEmpty);
    });

    test('tags: OR within a kind, AND across kinds', () async {
      var f = const LibraryFilter().toggleTag(italian).toggleTag(mexican);
      expect(await titles(f), ['Caprese sandwich', 'Tacos', 'Lasagna']);
      f = f.toggleTag(dinner);
      expect(await titles(f), ['Tacos', 'Lasagna']);
      f = f.toggleTag(mexican);
      expect(await titles(f), ['Lasagna']);
      expect(f.hasTag(mexican), isFalse);
    });

    test('max time excludes recipes with no known time', () async {
      expect(await titles(const LibraryFilter(maxMinutes: 30)), [
        'Caprese sandwich',
        'Tacos',
      ]);
    });

    test('favorites only', () async {
      final tacos =
          (await repo.watchLibrary(const LibraryFilter(search: 'Tacos')).first)
              .single;
      await repo.setFavorite(tacos.id, true);
      expect(await titles(const LibraryFilter(favoritesOnly: true)), ['Tacos']);
    });

    test('cards carry the time and first cuisine', () async {
      final cards = await repo.watchLibrary(const LibraryFilter()).first;
      final lasagna = cards.firstWhere((c) => c.title == 'Lasagna');
      expect((lasagna.totalMinutes, lasagna.cuisine), (90, 'Italian'));
      final stew = cards.firstWhere((c) => c.title == 'Mystery stew');
      expect((stew.totalMinutes, stew.cuisine), (null, null));
    });
  });

  test('cards carry protein and cost per serving (1h, D-086)', () async {
    const lines = '1 lb chicken breast\n1 cup rice\nsalt to taste';
    RecipeEstimate estimate(String text) =>
        estimateRecipe(ingredientDraftsFromText(text, newId: newId), 4);
    Future<RecipeCard> card(String title) async =>
        (await repo.watchLibrary(const LibraryFilter()).first).firstWhere(
          (c) => c.title == title,
        );

    // The estimate, from the ingredients.
    final id = await repo.saveRecipe(
      draft('Chicken and rice', ingredients: lines),
    );
    var c = await card('Chicken and rice');
    expect(c.protein, closeTo(estimate(lines).protein, 0.001));
    expect(c.cents, closeTo(estimate(lines).cents, 0.001));
    expect(c.costIsEstimate, isTrue);

    // More chicken: the next card has more protein.
    const more = '2 lb chicken breast\n1 cup rice\nsalt to taste';
    await repo.saveRecipe(draft('Chicken and rice', id: id, ingredients: more));
    c = await card('Chicken and rice');
    expect(c.protein, closeTo(estimate(more).protein, 0.001));
    expect(c.protein, greaterThan(estimate(lines).protein));

    // The recipe's own protein and typed cost win.
    await repo.saveRecipe(
      RecipeDraft(
        title: 'Own numbers',
        servings: 4,
        costPerServingCents: 250,
        nutrition: const ServingNutrition(protein: 30),
        ingredients: ingredientDraftsFromText(lines, newId: newId),
      ),
    );
    c = await card('Own numbers');
    expect((c.protein, c.cents, c.costIsEstimate), (30, 250, false));

    // No ingredients: nothing to show.
    await repo.saveRecipe(draft('Toast'));
    c = await card('Toast');
    expect((c.protein, c.cents, c.costIsEstimate), (null, null, false));
  });

  test('recipeNameKey ignores case, spacing and apostrophe kinds', () {
    expect(recipeNameKey('  Mum’s   Chili '), recipeNameKey("mum's chili"));
    expect(recipeNameKey('Chili'), isNot(recipeNameKey('Chili 2')));
  });

  test('no two recipes share a name (D-027)', () async {
    final id = await repo.saveRecipe(draft('Mum’s Chili'));
    await expectLater(
      repo.saveRecipe(draft("  mum's   chili")),
      throwsA(
        isA<DuplicateRecipeName>().having(
          (e) => e.existingTitle,
          'existingTitle',
          'Mum’s Chili',
        ),
      ),
    );
    expect(await titles(), ['Mum’s Chili']);
    // Saving a recipe under its own name is fine, in any case.
    await repo.saveRecipe(draft('MUM’S CHILI', id: id));
    expect(await repo.sameNameAs('Mum’s chili', exceptId: id), isNull);
    // A deleted recipe's name is free again.
    await repo.delete(id);
    expect(await repo.sameNameAs('Mum’s chili'), isNull);
    await repo.saveRecipe(draft('Mum’s chili'));
  });

  test('delete hides a recipe and restore brings it back', () async {
    final id = await repo.saveRecipe(draft('Toast'));
    expect(await repo.watchCount().first, 1);
    await repo.delete(id);
    expect(await titles(), isEmpty);
    expect(await repo.loadRecipe(id), isNull);
    expect(await repo.watchCount().first, 0);
    await repo.restore(id);
    expect(await titles(), ['Toast']);
  });

  test('watchRecipe updates live, including comments', () async {
    final id = await repo.saveRecipe(draft('Pancakes'));
    final seen = <int>[];
    final sub = repo
        .watchRecipe(id)
        .listen((d) => seen.add(d!.comments.length));
    await pumpEventQueue();
    await repo.addComment(id, 'Use buttermilk next time');
    await repo.addComment(id, '   ');
    await pumpEventQueue();
    final comment = (await repo.loadRecipe(id))!.comments.single;
    expect(comment.body, 'Use buttermilk next time');
    await repo.deleteComment(comment.id);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.first, 0);
    expect(seen, contains(1));
    expect(seen.last, 0);
  });

  test('addTag reuses a tag with the same name in any case', () async {
    final a = await tagRepo.addTag(TagKind.cuisine, '  italian ');
    expect(a.id, (await tag('Italian')).id);
    final b = await tagRepo.addTag(TagKind.custom, 'Date night');
    final c = await tagRepo.addTag(TagKind.custom, 'date  night');
    expect(c.id, b.id);
    expect(b.name, 'Date night');
  });

  test(
    'a deleted tag leaves every list and recipe; restoring it, or '
    'adding its name again, brings it back with its recipes (D-031)',
    () async {
      final date = await tagRepo.addTag(TagKind.custom, 'Date night');
      final pasta = await repo.saveRecipe(draft('Pasta', tagIds: {date.id}));
      final gone = await repo.saveRecipe(draft('Gone', tagIds: {date.id}));
      await repo.delete(gone);
      expect(await tagRepo.recipeCount(date.id), 1);

      await tagRepo.deleteTag(date.id);
      expect(
        (await tagRepo.watchTags().first).map((t) => t.name),
        isNot(contains('Date night')),
      );
      expect((await repo.loadRecipe(pasta))!.tags, isEmpty);

      await tagRepo.restoreTag(date.id);
      expect((await repo.loadRecipe(pasta))!.tags.single.name, 'Date night');

      await tagRepo.deleteTag(date.id);
      final again = await tagRepo.addTag(TagKind.custom, 'date night');
      expect(again.id, date.id);
      expect((await repo.loadRecipe(pasta))!.tags.single.id, date.id);
    },
  );

  test('renameTag refuses a name another live tag of the kind has', () async {
    final a = await tagRepo.addTag(TagKind.custom, 'Weeknight');
    final b = await tagRepo.addTag(TagKind.custom, 'Party');
    expect(await tagRepo.renameTag(b, 'weeknight'), isFalse);
    expect(await tagRepo.renameTag(b, '  Game  day '), isTrue);
    expect((await tag('Game day')).id, b.id);
    // Only another kind's tag, or a deleted one, has the name: fine.
    expect(await tagRepo.renameTag(a, 'Italian'), isTrue);
    await tagRepo.deleteTag(a.id);
    expect(await tagRepo.renameTag(b, 'Italian'), isTrue);
    expect((await tagRepo.addTag(TagKind.custom, 'italian')).id, b.id);
  });

  test('foreign keys are on', () async {
    final rows = await db.customSelect('PRAGMA foreign_keys').get();
    expect(rows.single.data.values.single, 1);
    expect(
      () => db
          .into(db.recipeTags)
          .insert(RecipeTagsCompanion.insert(recipeId: 'nope', tagId: 'nope')),
      throwsA(isA<SqliteException>()),
    );
  });

  test('the date-time option stores text', () async {
    await repo.saveRecipe(draft('Toast'));
    final raw = await db
        .customSelect('SELECT created_at FROM recipes')
        .getSingle();
    expect(raw.data['created_at'], isA<String>());
  });

  group('"Goes with" (D-115)', () {
    test('saved from the page, read back in order with their names', () async {
      final parm = await repo.saveRecipe(draft('Chicken Parmesan'));
      final bread = await repo.saveRecipe(draft('Garlic bread'));
      final veggie = await tagRepo.addTag(TagKind.custom, 'Veggie');
      await repo.setSides(
        parm,
        sideCount: 2,
        onlyListedSides: true,
        goesWith: [
          SideDraft.recipe(bread),
          SideDraft.tag(veggie.id),
          SideDraft.recipe(bread), // twice: kept once
          SideDraft.recipe(parm), // itself: dropped
        ],
      );
      final d = (await repo.loadRecipe(parm))!;
      expect(d.recipe.sideCount, 2);
      expect(d.recipe.onlyListedSides, isTrue);
      expect(
        [for (final s in d.goesWith) (s.name, s.isTag)],
        [('Garlic bread', false), ('Veggie', true)],
      );
    });

    test('editing the recipe keeps its sides', () async {
      final parm = await repo.saveRecipe(draft('Chicken Parmesan'));
      final bread = await repo.saveRecipe(draft('Garlic bread'));
      await repo.setSides(
        parm,
        sideCount: 1,
        onlyListedSides: false,
        goesWith: [SideDraft.recipe(bread)],
      );
      // As the editor saves: from the loaded draft.
      await repo.saveRecipe((await repo.loadRecipe(parm))!.toDraft());
      final d = (await repo.loadRecipe(parm))!;
      expect(d.recipe.sideCount, 1);
      expect([for (final s in d.goesWith) s.name], ['Garlic bread']);
    });

    test('a deleted side is hidden, kept, and back with Undo', () async {
      final parm = await repo.saveRecipe(draft('Chicken Parmesan'));
      final bread = await repo.saveRecipe(draft('Garlic bread'));
      final salad = await repo.saveRecipe(draft('Caesar salad'));
      final veggie = await tagRepo.addTag(TagKind.custom, 'Veggie');
      await repo.setSides(
        parm,
        sideCount: 1,
        onlyListedSides: false,
        goesWith: [
          SideDraft.recipe(bread),
          SideDraft.recipe(salad),
          SideDraft.tag(veggie.id),
        ],
      );
      await repo.delete(bread);
      await tagRepo.deleteTag(veggie.id);
      var d = (await repo.loadRecipe(parm))!;
      expect([for (final s in d.goesWith) s.name], ['Caesar salad']);
      // A save in between (the editor) keeps the hidden rows.
      await repo.saveRecipe(d.toDraft());
      await repo.restore(bread);
      await tagRepo.restoreTag(veggie.id);
      d = (await repo.loadRecipe(parm))!;
      expect(
        [for (final s in d.goesWith) s.name],
        ['Garlic bread', 'Caesar salad', 'Veggie'],
      );
    });

    test('at most $maxSides sides', () async {
      final parm = await repo.saveRecipe(draft('Chicken Parmesan'));
      await repo.setSides(
        parm,
        sideCount: 40,
        onlyListedSides: false,
        goesWith: const [],
      );
      expect((await repo.loadRecipe(parm))!.recipe.sideCount, maxSides);
    });

    test('the sheet offers the sides and their tags', () async {
      final side = await tag('Side');
      final veggie = await tagRepo.addTag(TagKind.custom, 'Veggie');
      final dinner = await tag('Dinner');
      final italian = await tag('Italian');
      await repo.saveRecipe(
        draft('Roasted broccoli', tagIds: {side.id, veggie.id, dinner.id}),
      );
      final salad = await tag('Salad');
      final oven = await tag('Oven');
      await repo.saveRecipe(
        draft('Garlic bread', tagIds: {side.id, italian.id, oven.id}),
      );
      await repo.saveRecipe(draft('Caesar salad', tagIds: {side.id, salad.id}));
      await repo.saveRecipe(draft('Lasagna', tagIds: {italian.id, dinner.id}));
      final gone = await repo.saveRecipe(draft('Old side', tagIds: {side.id}));
      await repo.delete(gone);
      final choices = await repo.watchSideChoices().first;
      expect(
        [for (final r in choices.recipes) r.title],
        ['Caesar salad', 'Garlic bread', 'Roasted broccoli'],
      );
      // Courses (not Side itself) and own tags; no cuisines, methods or
      // meals.
      expect([for (final t in choices.tags) t.name], ['Salad', 'Veggie']);
    });
  });
}
