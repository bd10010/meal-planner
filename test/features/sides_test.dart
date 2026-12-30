import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/common/tag_picker.dart';
import 'package:meal_planner/features/ingredients/own_food_sheet.dart';
import 'package:meal_planner/features/recipe/sides_parts.dart';

import '../helpers.dart';

/// The recipe page's "Goes with" (D-115).
void main() {
  Finder tile(String title) =>
      find.descendant(of: find.byType(GridView), matching: find.text(title));

  Future<void> openRecipe(WidgetTester tester, String title) async {
    await openLibrary(tester);
    await tester.tap(tile(title));
    await tester.pumpAndSettle();
  }

  Finder chip(String label) =>
      find.widgetWithText(FilterChip, label, skipOffstage: false);

  Future<String> setUpLibrary(AppDatabase db) async {
    final side = await tagId(db, 'Side');
    final veggie = await TagRepository(db).addTag(TagKind.custom, 'Veggie');
    await addRecipe(db, 'Garlic bread', tagIds: {side});
    await addRecipe(db, 'Roasted broccoli', tagIds: {side, veggie.id});
    await addRecipe(db, 'Tomato soup');
    return addRecipe(db, 'Chicken Parmesan');
  }

  testWidgets('pick sides, how many and "Only these" on a recipe\'s page', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    await openRecipe(tester, 'Chicken Parmesan');

    await scrollTo(tester, find.text('Suggested sides'));
    expect(find.text('No sides yet.'), findsOneWidget);
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();

    // The sides as chips, their tag as a kind of side.
    expect(chip('Garlic bread'), findsOneWidget);
    expect(chip('Roasted broccoli'), findsOneWidget);
    expect(chip('Any Veggie'), findsOneWidget);
    expect(chip('Chicken Parmesan'), findsNothing);
    expect(find.text('None'), findsOneWidget);
    // Nothing to keep to yet.
    expect(find.text('Pick some sides first.'), findsOneWidget);

    // The first side picked makes it 1 side.
    await tester.tap(chip('Garlic bread'));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    await tester.ensureVisible(chip('Any Veggie'));
    await tester.tap(chip('Any Veggie'));
    await tester.ensureVisible(find.byTooltip('More sides'));
    await tester.tap(find.byTooltip('More sides'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);

    // A recipe that isn't tagged Side, found by name.
    await tester.enterText(fieldLabelled('Search sides'), 'soup');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Tomato soup'));
    await tester.pumpAndSettle();
    expect(chip('Tomato soup'), findsOneWidget);
    expect(tester.widget<FilterChip>(chip('Tomato soup')).selected, isTrue);

    final only = find.text('Only these sides');
    await tester.ensureVisible(only);
    await tester.tap(only);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(
      find.text('Plans add 2 sides with it, only from these.'),
      findsOneWidget,
    );
    // In the order picked: recipes open, a tag only shows.
    expect(find.widgetWithText(InputChip, 'Garlic bread'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Tomato soup'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Any Veggie'), findsOneWidget);
    final d0 = (await RecipeRepository(db).loadRecipe(parm))!;
    expect(
      [for (final s in d0.goesWith) s.name],
      ['Garlic bread', 'Veggie', 'Tomato soup'],
    );
    final d = (await RecipeRepository(db).loadRecipe(parm))!;
    expect(d.recipe.sideCount, 2);
    expect(d.recipe.onlyListedSides, isTrue);

    // A side's chip opens that recipe.
    await tester.tap(find.widgetWithText(InputChip, 'Garlic bread'));
    await tester.pumpAndSettle();
    expect(find.text('Suggested sides'), findsNothing); // a side has none
    expect(find.text('Garlic bread'), findsWidgets);
  });

  testWidgets('closing the sheet any way saves; untouched, nothing changes', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    await openRecipe(tester, 'Chicken Parmesan');
    final before = (await RecipeRepository(db).loadRecipe(parm))!;

    await scrollTo(tester, find.text('Suggested sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(192, 40)); // above the sheet
    await tester.pumpAndSettle();
    final same = (await RecipeRepository(db).loadRecipe(parm))!;
    expect(same.recipe.updatedAt, before.recipe.updatedAt);

    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    await tester.tap(chip('Roasted broccoli'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(192, 40));
    await tester.pumpAndSettle();
    expect(
      find.text('Plans add 1 side with it, mostly from these.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(InputChip, 'Roasted broccoli'), findsOneWidget);
  });

  testWidgets('saving the recipe in the editor keeps its sides', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    final bread = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Garlic bread'))).getSingle()).id;
    await RecipeRepository(db).setSides(
      parm,
      sideCount: 1,
      onlyListedSides: true,
      goesWith: [SideDraft.recipe(bread)],
    );
    await openRecipe(tester, 'Chicken Parmesan');
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(fieldLabelled('Recipe name'), 'Chicken Parm');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final d = (await RecipeRepository(db).loadRecipe(parm))!;
    expect(d.recipe.title, 'Chicken Parm');
    expect(d.recipe.sideCount, 1);
    expect(d.recipe.onlyListedSides, isTrue);
    expect([for (final s in d.goesWith) s.name], ['Garlic bread']);
  });

  testWidgets('a deleted side stays on the list through the sheet, for Undo', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    final repo = RecipeRepository(db);
    final soup = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Tomato soup'))).getSingle()).id;
    await repo.setSides(
      parm,
      sideCount: 1,
      onlyListedSides: false,
      goesWith: [SideDraft.recipe(soup)],
    );
    await repo.delete(soup);
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    expect(chip('Tomato soup'), findsNothing);
    await tester.tap(chip('Garlic bread'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await repo.restore(soup);
    final d = (await repo.loadRecipe(parm))!;
    expect(
      [for (final s in d.goesWith) s.name],
      ['Garlic bread', 'Tomato soup'],
    );
  });

  // Found on the emulator: the box lost focus as soon as the keyboard came
  // up, so nothing could be typed (L-127).
  testWidgets('the search box keeps the keyboard, above it', (tester) async {
    final db = await pumpApp(tester);
    await setUpLibrary(db);
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();

    final box = fieldLabelled('Search sides');
    // Below the sheet's sections (D-151): scrolled to first.
    await tester.ensureVisible(box);
    await tester.pumpAndSettle();
    await tester.tap(box);
    await tester.pump();
    // The keyboard: 300 dp from the bottom.
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final editable = find.descendant(
      of: box,
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
    // Above the keyboard.
    expect(tester.getBottomLeft(box).dy, lessThan(832 - 300));

    await tester.enterText(box, 'soup');
    await tester.pumpAndSettle();
    final result = find.widgetWithText(ListTile, 'Tomato soup');
    expect(result, findsOneWidget);
    expect(tester.getBottomLeft(result).dy, lessThanOrEqualTo(832 - 300));
  });

  testWidgets('single items (D-108): picked as sides; the chip opens the '
      "item's own page, not the Library's", (tester) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Chips',
        per: parseFoodAmount('1 bag (28 g)')!,
        kcal: 150,
        meals: const {MealSlot.lunch},
      ),
    );
    await tester.pumpAndSettle();
    // Not in the Library.
    await openLibrary(tester);
    expect(tile('Chips'), findsNothing);
    await tester.tap(tile('Chicken Parmesan'));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.text('Suggested sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    expect(find.text('Simple foods'), findsOneWidget);
    await tester.ensureVisible(chip('Chips'));
    await tester.tap(chip('Chips'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final d = (await RecipeRepository(db).loadRecipe(parm))!;
    expect([for (final s in d.goesWith) s.name], ['Chips']);

    await tester.tap(find.widgetWithText(InputChip, 'Chips'));
    await tester.pumpAndSettle();
    expect(find.text('A simple food from More → Foods'), findsOneWidget);
    expect(find.text('One serving: 1 bag (28 g)'), findsOneWidget);
    expect(find.text('Good for lunch'), findsOneWidget);
    expect(find.text('Steps'), findsNothing);
    await tester.tap(find.text('Change it'));
    await tester.pumpAndSettle();
    expect(find.text('Edit food'), findsOneWidget);
  });

  Future<void> openEditor(WidgetTester tester, String title) async {
    await openRecipe(tester, title);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
  }

  Finder ownField(String label) => find.descendant(
    of: find.byType(OwnFoodSheet),
    matching: fieldLabelled(label),
  );

  // The owner: "this should be in edit" (D-190).
  testWidgets('the editor has "Goes with": picked there, saved with Save', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    final repo = RecipeRepository(db);
    final soup = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Tomato soup'))).getSingle()).id;
    final bread = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Garlic bread'))).getSingle()).id;
    await repo.setSides(
      parm,
      sideCount: 1,
      onlyListedSides: false,
      goesWith: [SideDraft.recipe(bread), SideDraft.recipe(soup)],
    );
    // A deleted side: not shown, kept for Undo.
    await repo.delete(soup);
    await openEditor(tester, 'Chicken Parmesan');

    // Open, as it has sides.
    await scrollTo(tester, find.text('Suggested sides'));
    expect(
      find.text('Plans add 1 side with it, mostly from these.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(InputChip, 'Garlic bread'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Tomato soup'), findsNothing);

    await tester.ensureVisible(find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(chip('Garlic bread')).selected, isTrue);
    await tester.tap(chip('Roasted broccoli'));
    await tester.ensureVisible(chip('Any Veggie'));
    await tester.tap(chip('Any Veggie'));
    await tester.ensureVisible(find.byTooltip('More sides'));
    await tester.tap(find.byTooltip('More sides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(InputChip, 'Roasted broccoli'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Any Veggie'), findsOneWidget);
    expect(
      find.text('Plans add 2 sides with it, mostly from these.'),
      findsOneWidget,
    );
    // Not saved until Save.
    expect((await repo.loadRecipe(parm))!.recipe.sideCount, 1);

    // A chip's × takes it off.
    final bread0 = find.widgetWithText(InputChip, 'Garlic bread');
    await tester.tap(
      find.descendant(
        of: bread0,
        matching: find.byTooltip('Take off the list'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Garlic bread'), findsNothing);

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final d = (await repo.loadRecipe(parm))!;
    expect(d.recipe.sideCount, 2);
    expect(
      [for (final s in d.goesWith) s.name],
      ['Roasted broccoli', 'Veggie'],
    );
    await repo.restore(soup);
    expect(
      [for (final s in (await repo.loadRecipe(parm))!.goesWith) s.name],
      ['Roasted broccoli', 'Veggie', 'Tomato soup'],
    );
  });

  testWidgets('the editor hides "Goes with" once only Side is left', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await setUpLibrary(db);
    final main = await tagId(db, 'Main');
    final side = await tagId(db, 'Side');
    await addRecipe(db, 'Burger', tagIds: {main, side});
    await openEditor(tester, 'Burger');
    await scrollTo(tester, find.text('Suggested sides'));
    expect(find.text('No sides yet.'), findsNothing); // folded, no sides
    await tester.tap(find.text('Suggested sides'));
    await tester.pumpAndSettle();
    expect(find.text('No sides yet.'), findsOneWidget);

    // Back up to the tags: Course → Main off leaves Side.
    final mainChip = find.widgetWithText(TagChip, 'Main');
    await tester.scrollUntilVisible(
      mainChip,
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(mainChip);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Tools and planning'));
    expect(find.text('Suggested sides'), findsNothing);
  });

  // The owner: "what if i want to add another directly from here?" (D-190).
  testWidgets('"New simple food" in the sheet: saved to Ingredients, ticked', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    // Before "Pickle spears" from A to Z.
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Apple',
        per: parseFoodAmount('1 apple')!,
        kcal: 95,
      ),
    );
    await tester.pumpAndSettle();
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();

    final add = find.widgetWithText(ActionChip, 'New simple food');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('New food'), findsOneWidget);
    await tester.enterText(ownField('Name'), 'Pickle spears');
    await tester.enterText(ownField('Serving size'), '2 spears');
    await tester.enterText(ownField('Calories'), '10');
    final save = find.widgetWithText(FilledButton, 'Save').last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    // Back in the sheet, ticked, right after "New simple food" (not down
    // the A-to-Z list), and the recipe gets its first side.
    expect(tester.widget<FilterChip>(chip('Pickle spears')).selected, isTrue);
    final chips = [
      for (final w in tester.widgetList<Widget>(
        find.byWidgetPredicate((w) => w is ActionChip || w is FilterChip),
      ))
        switch (w) {
          ActionChip(:final Text label) ||
          FilterChip(:final Text label) => label.data,
          _ => null,
        },
    ];
    final at = chips.indexOf('New simple food');
    expect(chips[at + 1], 'Pickle spears');
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final d = (await RecipeRepository(db).loadRecipe(parm))!;
    expect([for (final s in d.goesWith) s.name], ['Pickle spears']);
    expect(d.recipe.sideCount, 1);
    final foods = await OwnFoodRepository(db).all();
    expect([for (final f in foods) f.name], contains('Pickle spears'));
  });

  // The owner: "i cant search for specific ones there. and if i add one,
  // i cant delete it from there" (D-220).
  testWidgets('one search finds side recipes, single items, kinds and any '
      'recipe', (tester) async {
    final db = await pumpApp(tester);
    await setUpLibrary(db);
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Banana',
        per: parseFoodAmount('1 banana')!,
        kcal: 105,
        meals: const {MealSlot.lunch},
      ),
    );
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    final box = fieldLabelled('Search sides');

    await tester.enterText(box, 'BAN');
    await tester.pumpAndSettle();
    expect(chip('Banana'), findsOneWidget);
    expect(chip('Garlic bread'), findsNothing);
    expect(find.text('Side recipes'), findsNothing);
    expect(find.text('Kinds of side'), findsNothing);
    await tester.tap(chip('Banana'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(chip('Banana')).selected, isTrue);

    await tester.enterText(box, 'veg');
    await tester.pumpAndSettle();
    expect(chip('Any Veggie'), findsOneWidget);
    expect(chip('Banana'), findsNothing);

    await tester.enterText(box, 'soup');
    await tester.pumpAndSettle();
    expect(find.text('Other recipes'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Tomato soup'), findsOneWidget);

    await tester.enterText(box, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing called "zzz".'), findsOneWidget);
    expect(find.text('New simple food'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear the search'));
    await tester.pumpAndSettle();
    expect(chip('Garlic bread'), findsOneWidget);
    expect(chip('Banana'), findsOneWidget);
  });

  testWidgets("the sheet's Picked chips come off with their ×", (tester) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Pick sides'));
    await tester.tap(find.text('Pick sides'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing yet. Tick sides below.'), findsOneWidget);

    await tester.tap(chip('Garlic bread'));
    await tester.ensureVisible(chip('Any Veggie'));
    await tester.tap(chip('Any Veggie'));
    await tester.pumpAndSettle();
    final picked = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(InputChip),
    );
    expect(
      [
        for (final c in tester.widgetList<InputChip>(picked))
          (c.label as Text).data,
      ],
      ['Garlic bread', 'Any Veggie'],
    );

    final x = find.descendant(
      of: find.widgetWithText(InputChip, 'Garlic bread'),
      matching: find.byTooltip('Take off the list'),
    );
    await tester.ensureVisible(x);
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Garlic bread'), findsNothing);
    expect(tester.widget<FilterChip>(chip('Garlic bread')).selected, isFalse);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final d = (await RecipeRepository(db).loadRecipe(parm))!;
    expect([for (final s in d.goesWith) s.name], ['Veggie']);
  });

  testWidgets("a side's × on the recipe page takes it off, with Undo", (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final parm = await setUpLibrary(db);
    final repo = RecipeRepository(db);
    final bread = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Garlic bread'))).getSingle()).id;
    final veggie = await tagId(db, 'Veggie');
    await repo.setSides(
      parm,
      sideCount: 2,
      onlyListedSides: true,
      goesWith: [SideDraft.recipe(bread), SideDraft.tag(veggie)],
    );
    await openRecipe(tester, 'Chicken Parmesan');
    await scrollTo(tester, find.text('Suggested sides'));

    final x = find.descendant(
      of: find.widgetWithText(InputChip, 'Garlic bread'),
      matching: find.byTooltip('Take off the list'),
    );
    await tester.ensureVisible(x);
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Garlic bread'), findsNothing);
    var d = (await repo.loadRecipe(parm))!;
    expect([for (final s in d.goesWith) s.name], ['Veggie']);
    expect(d.recipe.sideCount, 2);
    expect(d.recipe.onlyListedSides, isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    d = (await repo.loadRecipe(parm))!;
    expect([for (final s in d.goesWith) s.name], ['Garlic bread', 'Veggie']);

    // The last one off: "Only these sides" goes with it.
    for (final name in ['Garlic bread', 'Any Veggie']) {
      final off = find.descendant(
        of: find.widgetWithText(InputChip, name),
        matching: find.byTooltip('Take off the list'),
      );
      await tester.ensureVisible(off);
      await tester.tap(off);
      await tester.pumpAndSettle();
    }
    d = (await repo.loadRecipe(parm))!;
    expect(d.goesWith, isEmpty);
    expect(d.recipe.sideCount, 2);
    expect(d.recipe.onlyListedSides, isFalse);
  });

  test('sideMatches: any part of the name, any case', () {
    expect(sideMatches('Garlic bread', ''), isTrue);
    expect(sideMatches('Garlic bread', ' BREAD '), isTrue);
    expect(sideMatches('Garlic bread', 'lic b'), isTrue);
    expect(sideMatches('Garlic bread', 'rice'), isFalse);
  });
}
