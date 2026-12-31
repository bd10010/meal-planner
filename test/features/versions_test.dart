import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

import '../helpers.dart';

/// Versions of a recipe on the screens (D-230): Chili A, B, C.

/// Tuesday 15 December 2026, noon.
final today = Day(2026, 12, 15);
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));

Future<String> saveVersion(
  AppDatabase db,
  String title, {
  required String of,
  int? minutes,
}) => RecipeRepository(db).saveRecipe(
  RecipeDraft(title: title, totalMinutes: minutes),
  versionOf: of,
);

/// A 1×1 PNG.
const onePixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
    '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

String fieldText(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

void main() {
  testWidgets('the Library shows one tile with "2 versions"; the page '
      'switches between A and B', (tester) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili', minutes: 45);
    final b = await saveVersion(db, "Mom's chili", of: a, minutes: 90);
    final repo = RecipeRepository(db);
    await repo.setRating(a, 4);
    await repo.setRating(b, 5);
    await openLibrary(tester);

    // The best tasting version is the tile.
    expect(find.text("Mom's chili"), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
    expect(find.text('2 versions'), findsOneWidget);

    await tester.tap(find.text("Mom's chili"));
    await tester.pumpAndSettle();
    expect(chip('A ★4'), findsOneWidget);
    expect(chip('B ★5'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(chip('B ★5')).selected, isTrue);
    expect(find.text('Best tasting: B · Quickest: A, 45 min'), findsOneWidget);

    await tester.tap(chip('A ★4'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsWidgets);
    expect(tester.widget<ChoiceChip>(chip('A ★4')).selected, isTrue);
    // Back goes to the Library, not to B: switching replaces the page.
    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('⋮ Add a version → Type it in: the editor says which version '
      'it is, and the name may be the same', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Chili');
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    // No versions yet: no switcher.
    expect(find.text('Versions'), findsNothing);

    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a version'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type it in'));
    await tester.pumpAndSettle();

    expect(find.text('Version B of Chili'), findsOneWidget);
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Chili');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Versions'), findsOneWidget);
    expect(chip('A'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(chip('B')).selected, isTrue);
    // The page switched in place: A's page isn't left under it, and A
    // after B is still one page.
    await tester.tap(chip('A'));
    await tester.pumpAndSettle();
    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('⋮ Add a version → Copy this recipe: filled in to change, saved '
      'as version B, and the first stays as it was (D-387)', (tester) async {
    final db = await pumpApp(tester);
    final photos = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    ).read(photoStoreProvider);
    final photo = photos.saveBytes(base64Decode(onePixel), '.png');
    final repo = RecipeRepository(db);
    final a = await repo.saveRecipe(
      RecipeDraft(
        title: 'Chili',
        coverPhoto: photo,
        servings: 6,
        variants: const [VariantDraft(id: 'pot', name: 'Slow cooker')],
        steps: const [
          StepDraft(id: 's1', text: 'Simmer it.', variantId: 'pot'),
        ],
        ingredients: ingredientDraftsFromText('1 lb beef', newId: newId),
      ),
      visibility: RecipeVisibility.private,
    );
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();

    Future<void> copy() async {
      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a version'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy this recipe'));
      await tester.pumpAndSettle();
    }

    int photoFiles() => photos.file(photo).parent.listSync().length;

    // Changed nothing: back just leaves, and its photo goes with it.
    await copy();
    expect(find.text('Version B of Chili'), findsOneWidget);
    expect(photoFiles(), 2);
    await pressBack(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.text('Versions'), findsNothing);
    expect(photoFiles(), 1);

    await copy();
    final name = fieldLabelled('Recipe name');
    expect(fieldText(tester, name), 'Chili');
    await tester.enterText(name, 'Hot chili');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(chip('B')).selected, isTrue);
    expect(find.text('Hot chili'), findsWidgets);

    final b = (await repo.versionsOf(a)).last.id;
    final first = (await repo.loadRecipe(a))!;
    final second = (await repo.loadRecipe(b))!;
    expect(b, isNot(a));
    expect(first.recipe.title, 'Chili');
    expect(first.recipe.coverPhoto, photo);
    expect(first.steps.single.id, 's1');
    expect(first.ingredients.single.rawText, '1 lb beef');
    expect(second.recipe.servings, 6);
    // An Only me recipe's copy isn't shown to everyone.
    expect(second.recipe.visibility, RecipeVisibility.private);
    expect(second.ingredients.single.rawText, '1 lb beef');
    expect(second.steps.single.body, 'Simmer it.');
    expect(second.steps.single.variantId, second.variants.single.id);
    expect(second.variants.single.id, isNot('pot'));
    // Each has a photo file of its own.
    expect(second.recipe.coverPhoto, isNot(photo));
    expect(photos.file(photo).existsSync(), isTrue);
    expect(photos.file(second.recipe.coverPhoto!).existsSync(), isTrue);
  });

  testWidgets('a new recipe named like one there is: "Add as version B"', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili');
    await openLibrary(tester);
    await tester.tap(find.byTooltip('Add a recipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New recipe'));
    await tester.pumpAndSettle();
    await tester.enterText(
      fieldLabelled('Recipe name'),
      'The Best Easy Chili Recipe',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      find.text('You already have Chili. Add this as its version B?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add as version B'));
    await tester.pumpAndSettle();
    expect(find.text('Version B of Chili'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final versions = await RecipeRepository(db).versionsOf(a);
    expect(
      [for (final v in versions) '${v.letter} ${v.title}'],
      ['A Chili', 'B The Best Easy Chili Recipe'],
    );
  });

  /// Recipes → "+" → New recipe.
  Future<void> openNew(WidgetTester tester) async {
    await openLibrary(tester);
    await tester.tap(find.byTooltip('Add a recipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New recipe'));
    await tester.pumpAndSettle();
  }

  /// Save's arrow → "Save as a version of…" → [title].
  Future<void> saveAsVersionOf(WidgetTester tester, String title) async {
    await tester.tap(find.byTooltip('More ways to save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as a version of…'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, title));
    await tester.pumpAndSettle();
  }

  testWidgets("Keep separate, then Save's arrow → Save as a version of… "
      'saves it as version B', (tester) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili');
    await openNew(tester);
    // Only in the arrow's menu, not on the page.
    expect(find.text('Save as a version of…'), findsNothing);
    await tester.enterText(fieldLabelled('Recipe name'), 'Easy chili');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep separate'));
    await tester.pumpAndSettle();

    await saveAsVersionOf(tester, 'Chili');
    // Saved: on the new recipe's page.
    expect(tester.widget<ChoiceChip>(chip('B')).selected, isTrue);
    final versions = await RecipeRepository(db).versionsOf(a);
    expect(
      [for (final v in versions) '${v.letter} ${v.title}'],
      ['A Chili', 'B Easy chili'],
    );
  });

  testWidgets("Save's arrow: backing out of the list saves nothing", (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili');
    await openNew(tester);
    await tester.enterText(fieldLabelled('Recipe name'), 'Texas red');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More ways to save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as a version of…'));
    await tester.pumpAndSettle();
    await pressBack(tester);
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Texas red');
    // Save alone still makes a recipe of its own.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await RecipeRepository(db).versionsOf(a), isEmpty);
  });

  testWidgets("Save's arrow with nothing filled in: a version, still to "
      'fill in; ✕ undoes it', (tester) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili');
    await openNew(tester);
    await saveAsVersionOf(tester, 'Chili');
    expect(find.text('Version B of Chili'), findsOneWidget);
    expect(await RecipeRepository(db).versionsOf(a), isEmpty);
    // Already a version: Save is all there is.
    expect(find.byTooltip('More ways to save'), findsNothing);

    await tester.tap(find.byTooltip('Not a version'));
    await tester.pumpAndSettle();
    expect(find.text('Version B of Chili'), findsNothing);
    expect(find.byTooltip('More ways to save'), findsOneWidget);
  });

  testWidgets('editing a saved recipe: Save has no arrow', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Chili');
    await openLibrary(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(find.byTooltip('More ways to save'), findsNothing);
  });

  testWidgets('⋮ Make a version of… and Make it its own recipe, with Undo', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final a = await addRecipe(db, 'Chili');
    await addRecipe(db, 'Texas red');
    await openLibrary(tester);
    await tester.tap(find.text('Texas red'));
    await tester.pumpAndSettle();
    Future<void> menu(String item) async {
      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    await menu('Make a version of…');
    // Not itself.
    expect(find.widgetWithText(ListTile, 'Texas red'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'Chili'));
    await tester.pumpAndSettle();
    expect(find.text('Version B of Chili'), findsOneWidget);
    expect(chip('A'), findsOneWidget);
    expect((await RecipeRepository(db).versionsOf(a)).length, 2);

    await menu('Make it its own recipe');
    expect(find.text('Its own recipe now'), findsOneWidget);
    expect(find.text('Versions'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Versions'), findsOneWidget);
  });

  testWidgets('the Plan tab says which version, and the meal sheet '
      'switches it', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(Day(2026, 12, 14), Day(2026, 12, 20));
    final a = await addRecipe(db, 'Chili', minutes: 45);
    final b = await saveVersion(db, 'Chili', of: a, minutes: 30);
    await RecipeRepository(db).setRating(a, 5);
    await PlanRepository(db).addMeal(
      day: today,
      slot: MealSlot.dinner,
      recipeId: a,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    expect(find.text('Chili (A)'), findsOneWidget);

    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    expect(find.text('Best tasting: A · Quickest: B, 30 min'), findsOneWidget);
    await tester.tap(chip('B'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(chip('B')).selected, isTrue);
    await pressBack(tester);
    expect(find.text('Chili (B)'), findsOneWidget);
    final meal = await db.select(db.plannedMeals).getSingle();
    expect(meal.recipeId, b);
  });

  testWidgets('Adjust → Settings has "Which version to cook"', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(Day(2026, 12, 14), Day(2026, 12, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan meals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    await scrollTo(tester, chip('Quickest'));
    expect(find.text('Which version to cook'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(chip('Best tasting')).selected, isTrue);
    await tester.tap(chip('Quickest'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(chip('Quickest')).selected, isTrue);
  });
}
