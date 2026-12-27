import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/serving_nutrition.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_file.dart';

/// A recipe with every field set, as a sender's phone writes it.
SentRecipe fullRecipe() => SentRecipe(
  draft: const RecipeDraft(
    title: 'Sheet-pan Chicken',
    description: 'Crispy thighs',
    coverPhoto: 'photos/1.jpg',
    servings: 3,
    prepMinutes: 10,
    cookMinutes: 35,
    totalMinutes: 50,
    effort: Effort.easy,
    leadTimeMinutes: 120,
    advancePrepNotes: 'Marinate',
    fridgeDays: 4,
    freezerDays: 90,
    freezeInstructions: 'Flat in a bag',
    reheatInstructions: 'Oven, 10 min',
    costPerServingCents: 325,
    nutrition: ServingNutrition(kcal: 512.5, protein: 40, fat: 20, carbs: 30),
    nutritionSource: NutritionSource.site,
    autoPlan: false,
    sourceType: RecipeSource.url,
    sourceUrl: 'https://example.com/chicken',
    notes: 'Use thighs, not breasts',
    variants: [
      VariantDraft(id: 'v1', name: 'Oven', cookMinutes: 35),
      VariantDraft(id: 'v2', name: 'Air fryer', prepMinutes: 5),
    ],
    steps: [
      StepDraft(id: 's1', text: 'Season the chicken.', groupName: 'Prep'),
      StepDraft(
        id: 's2',
        text: 'Roast.',
        photo: 'photos/2.png',
        timerSeconds: 2100,
        variantId: 'v1',
      ),
    ],
    ingredients: [
      IngredientDraft(
        id: 'i1',
        rawText: '1 ½ lb chicken thighs, boneless',
        name: 'chicken thighs',
        quantity: 1.5,
        unit: 'lb',
        note: 'boneless',
      ),
      IngredientDraft(
        id: 'i2',
        rawText: '2-3 cloves garlic',
        name: 'garlic',
        groupName: 'Sauce',
        quantity: 2,
        quantityMax: 3,
        unit: 'clove',
        optional: true,
      ),
    ],
    tools: ['Sheet pan', 'Tongs'],
    sideCount: 2,
    onlyListedSides: true,
  ),
  tags: [
    (name: 'American', kind: TagKind.cuisine),
    (name: 'Dinner', kind: TagKind.mealType),
  ],
  methodTags: {
    'v1': (name: 'Oven', kind: TagKind.method),
    'v2': (name: 'Air fryer', kind: TagKind.method),
  },
  sides: [
    const SentSide.recipe('Garlic rice'),
    const SentSide.tag((name: 'Salad', kind: TagKind.course)),
  ],
  photos: {
    'photos/1.jpg': Uint8List.fromList([1, 2, 3]),
    'photos/2.png': Uint8List.fromList([4, 5]),
  },
);

/// A zip with these entries.
Uint8List zipOf(Map<String, List<int>> files) {
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile(e.key, e.value.length, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

List<int> jsonBytes(Object json) => utf8.encode(jsonEncode(json));

void main() {
  test('a recipe written and read back is the same, photos included', () {
    final back = readRecipeFile(writeRecipeFile(fullRecipe()));
    final d = back.draft;
    expect(d.title, 'Sheet-pan Chicken');
    expect(d.description, 'Crispy thighs');
    expect(d.coverPhoto, 'photos/1.jpg');
    expect(
      [d.servings, d.prepMinutes, d.cookMinutes, d.totalMinutes],
      [3, 10, 35, 50],
    );
    expect(d.effort, Effort.easy);
    expect(d.leadTimeMinutes, 120);
    expect(d.advancePrepNotes, 'Marinate');
    expect([d.fridgeDays, d.freezerDays], [4, 90]);
    expect(d.freezeInstructions, 'Flat in a bag');
    expect(d.reheatInstructions, 'Oven, 10 min');
    expect(d.costPerServingCents, 325);
    expect(
      d.nutrition,
      const ServingNutrition(kcal: 512.5, protein: 40, fat: 20, carbs: 30),
    );
    expect(d.nutritionSource, NutritionSource.site);
    expect(d.autoPlan, isFalse);
    expect(d.sourceType, RecipeSource.url);
    expect(d.sourceUrl, 'https://example.com/chicken');
    expect(d.notes, 'Use thighs, not breasts');
    expect(d.tools, ['Sheet pan', 'Tongs']);
    expect(d.sideCount, 2);
    expect(d.onlyListedSides, isTrue);

    expect([for (final v in d.variants) v.name], ['Oven', 'Air fryer']);
    expect(d.variants[0].cookMinutes, 35);
    expect(d.variants[1].prepMinutes, 5);
    expect(back.methodTags['v1'], (name: 'Oven', kind: TagKind.method));
    expect(back.methodTags['v2'], (name: 'Air fryer', kind: TagKind.method));

    expect(
      [for (final s in d.steps) s.text],
      ['Season the chicken.', 'Roast.'],
    );
    expect(d.steps[0].groupName, 'Prep');
    expect(d.steps[0].variantId, isNull);
    expect(d.steps[1].photo, 'photos/2.png');
    expect(d.steps[1].timerSeconds, 2100);
    expect(d.steps[1].variantId, 'v1');

    final garlic = d.ingredients[1];
    expect(d.ingredients[0].rawText, '1 ½ lb chicken thighs, boneless');
    expect(d.ingredients[0].quantity, 1.5);
    expect(d.ingredients[0].note, 'boneless');
    expect(garlic.name, 'garlic');
    expect(garlic.groupName, 'Sauce');
    expect([garlic.quantity, garlic.quantityMax], [2, 3]);
    expect(garlic.unit, 'clove');
    expect(garlic.optional, isTrue);
    expect(d.ingredients[0].optional, isFalse);

    expect(back.tags, [
      (name: 'American', kind: TagKind.cuisine),
      (name: 'Dinner', kind: TagKind.mealType),
    ]);
    expect(back.sides[0].title, 'Garlic rice');
    expect(back.sides[1].tag, (name: 'Salad', kind: TagKind.course));
    expect(back.photos.keys, ['photos/1.jpg', 'photos/2.png']);
    expect(back.photos['photos/1.jpg'], [1, 2, 3]);
    expect(back.photos['photos/2.png'], [4, 5]);
  });

  test('a recipe with only a name keeps the defaults', () {
    final back = readRecipeFile(
      writeRecipeFile(const SentRecipe(draft: RecipeDraft(title: 'Toast'))),
    );
    expect(back.draft.title, 'Toast');
    expect(back.draft.servings, 4);
    expect(back.draft.autoPlan, isTrue);
    expect(back.draft.sourceType, RecipeSource.manual);
    expect(back.draft.nutrition.isEmpty, isTrue);
    expect(back.draft.steps, isEmpty);
    expect(back.photos, isEmpty);
  });

  test('what a newer app may write is read as far as this one knows', () {
    final bytes = zipOf({
      'recipe.json': jsonBytes({
        'format': recipeFileFormat,
        'version': 7,
        'recipe': {
          'title': 'Soup',
          'effort': 'legendary',
          'sourceType': 'friend',
          'servings': '4 people',
          'flavor': 'umami',
          'tags': [
            {'name': 'Korean', 'kind': 'cuisine'},
            {'name': 'Cozy', 'kind': 'mood'},
          ],
          'steps': [
            {'id': 's1', 'text': 'Boil.', 'variantId': 'nope'},
            {'text': 'No id'},
          ],
        },
      }),
    });
    final back = readRecipeFile(bytes);
    expect(back.draft.title, 'Soup');
    expect(back.draft.effort, isNull);
    expect(back.draft.sourceType, RecipeSource.manual);
    expect(back.draft.servings, 4);
    expect(back.tags, [(name: 'Korean', kind: TagKind.cuisine)]);
    expect(back.draft.steps.single.text, 'Boil.');
    expect(back.draft.steps.single.variantId, isNull);
  });

  test('photos are only read from photos/, by a plain name', () {
    final bytes = zipOf({
      'recipe.json': jsonBytes({
        'format': recipeFileFormat,
        'version': 1,
        'recipe': {
          'title': 'Soup',
          'coverPhoto': '../../databases/app.sqlite',
          'steps': [
            {'id': 's1', 'text': 'One', 'photo': 'photos/../x.jpg'},
            {'id': 's2', 'text': 'Two', 'photo': 'photos/ok.jpg'},
            {'id': 's3', 'text': 'Three', 'photo': 'photos/missing.jpg'},
          ],
        },
      }),
      '../../databases/app.sqlite': [9],
      'photos/ok.jpg': [7],
    });
    final back = readRecipeFile(bytes);
    expect(back.draft.coverPhoto, isNull);
    expect(
      [for (final s in back.draft.steps) s.photo],
      [null, 'photos/ok.jpg', null],
    );
    expect(back.photos.keys, ['photos/ok.jpg']);
  });

  group("files that aren't recipes", () {
    void expectRejected(List<int> bytes, Matcher message) => expect(
      () => readRecipeFile(bytes),
      throwsA(
        isA<RecipeFileError>().having((e) => e.message, 'message', message),
      ),
    );
    const notOurs = "This file isn't a recipe from Meal Planner.";

    test('not a zip', () {
      expectRejected(utf8.encode('hello'), equals(notOurs));
    });

    test('a zip without recipe.json', () {
      expectRejected(
        zipOf({
          'photo.jpg': [1],
        }),
        equals(notOurs),
      );
    });

    test("another app's JSON", () {
      expectRejected(
        zipOf({
          'recipe.json': jsonBytes({'name': 'Soup', 'ingredients': <String>[]}),
        }),
        equals(notOurs),
      );
    });

    test('broken JSON', () {
      expectRejected(
        zipOf({'recipe.json': utf8.encode('{"format":')}),
        equals(notOurs),
      );
    });

    test('a recipe without a name', () {
      expectRejected(
        zipOf({
          'recipe.json': jsonBytes({
            'format': recipeFileFormat,
            'version': 1,
            'recipe': {'title': '  '},
          }),
        }),
        equals(notOurs),
      );
    });

    test('more than the limit, unpacked', () {
      // Zeros pack to almost nothing: the sizes the zip states count.
      final archive = Archive()
        ..addFile(
          ArchiveFile(
            'photos/big.jpg',
            maxRecipeFileBytes + 1,
            Uint8List(maxRecipeFileBytes + 1),
          ),
        );
      final bytes = ZipEncoder().encode(archive)!;
      expect(bytes.length, lessThan(maxRecipeFileBytes));
      expectRejected(bytes, contains('too big'));
    });
  });

  test('photoExtension', () {
    expect(photoExtension('photos/abc.JPG'), '.jpg');
    expect(photoExtension('photos/1.png'), '.png');
    expect(photoExtension('photos/noext'), '.jpg');
  });
}
