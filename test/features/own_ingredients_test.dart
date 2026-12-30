import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/repositories/recipe_repository.dart';
import 'package:meal_planner/data/seed/starter_bought.dart';
import 'package:meal_planner/data/seed/starter_items.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';

import 'package:meal_planner/features/ingredients/own_food_sheet.dart';

import '../helpers.dart';
import 'editor_test.dart' show nameField, openNewRecipe, save;
import 'import_test.dart' show fieldText;

/// The "+ Add ingredient" pop-up's boxes.
final amountBox = find.byKey(const Key('ingredient-amount'));
final nameBox = find.byKey(const Key('ingredient-name'));

Future<void> openAdd(WidgetTester tester) async {
  await scrollTo(tester, find.text('Add ingredient'));
  await tester.tap(find.text('Add ingredient'));
  await tester.pumpAndSettle();
  expect(amountBox, findsOneWidget);
}

/// A box of the "Add its nutrition" form.
Finder ownField(String label) => find.descendant(
  of: find.byType(OwnFoodSheet),
  matching: fieldLabelled(label),
);

/// A row of the editor's ingredient list.
Finder row(String text) => find.byWidgetPredicate(
  (w) => w is RichText && w.text.toPlainText().startsWith(text),
);

void main() {
  testWidgets(
    'the + pop-up: a suggestion, its nutrition, a new ingredient with its '
    'label, then rows to change and swipe away (D-104)',
    (tester) async {
      final db = await pumpApp(tester);
      await addRecipe(db, 'Bread', ingredients: '3 cups flour\n1 tsp salt');
      await openNewRecipe(tester);
      await tester.enterText(nameField, 'Snack plate');

      await openAdd(tester);
      await tester.enterText(amountBox, '2 cups');
      await tester.enterText(nameBox, 'flo');
      await tester.pumpAndSettle();
      // From the Bread recipe, and counted as the table's flour.
      final flour = find.widgetWithText(ListTile, 'flour');
      expect(flour, findsWidgets);
      await tester.tap(flour.first);
      await tester.pumpAndSettle();
      expect(find.text('Counted as flour'), findsOneWidget);
      expect(find.textContaining('kcal'), findsWidgets);

      // "Add another" keeps the pop-up open for the next one.
      await tester.tap(find.text('Add another'));
      await tester.pumpAndSettle();
      expect(find.text('1 added'), findsOneWidget);
      expect(fieldText(tester, amountBox), '');
      expect(fieldText(tester, nameBox), '');

      await tester.enterText(amountBox, '1');
      await tester.enterText(nameBox, 'kroger protein bar');
      await tester.pumpAndSettle();
      expect(
        find.text('No nutrition for “kroger protein bar” yet.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add its nutrition'));
      await tester.pumpAndSettle();
      expect(fieldText(tester, ownField('Name')), 'kroger protein bar');
      await tester.enterText(ownField('Serving size'), '1 bar (60 g)');
      await tester.enterText(ownField('Calories'), '190');
      await tester.enterText(ownField('Protein'), '20');
      await tester.enterText(ownField('Fat'), '7');
      await tester.enterText(ownField('Carbs'), '22');
      await tester.enterText(find.byKey(const Key('own-price')), '5.99');
      await tester.enterText(find.byKey(const Key('own-price-for')), '6 bars');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save').last,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();
      // Back in the pop-up: the new numbers, and its share of the box.
      expect(
        find.text(
          '≈\u00a0190\u00a0kcal · 20\u00a0g protein · 7\u00a0g fat · '
          '22\u00a0g carbs · ≈\u00a0\$1.00',
        ),
        findsOneWidget,
      );
      expect(find.text('From your added foods'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(amountBox, findsNothing);

      // The list: each row with its calories.
      expect(row('2 cups  flour'), findsOneWidget);
      expect(row('1  kroger protein bar'), findsOneWidget);
      expect(find.text('190 kcal'), findsOneWidget);

      // A tap changes the row.
      await tester.tap(row('1  kroger protein bar'));
      await tester.pumpAndSettle();
      expect(find.text('Change ingredient'), findsOneWidget);
      expect(fieldText(tester, amountBox), '1');
      await tester.enterText(amountBox, '2');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save').last,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();
      expect(row('2  kroger protein bar'), findsOneWidget);
      expect(find.text('380 kcal'), findsOneWidget);

      // A swipe removes it, Undo brings it back.
      await tester.drag(row('2 cups  flour'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(row('2 cups  flour'), findsNothing);
      expect(find.text('Removed flour'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(row('2 cups  flour'), findsOneWidget);

      await save(tester);
      final plate = await (db.select(
        db.recipes,
      )..where((r) => r.title.equals('Snack plate'))).getSingle();
      final detail = await RecipeRepository(db).loadRecipe(plate.id);
      expect(detail!.ingredientDrafts.map((i) => i.rawText), [
        '2 cups flour',
        '2 kroger protein bar',
      ]);
    },
  );

  testWidgets('More → My ingredients: change one, delete with Undo', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await OwnFoodRepository(db).save(
      OwnFood(
        id: '',
        name: 'Oat milk',
        per: parseFoodAmount('1 cup')!,
        kcal: 120,
        protein: 3,
      ),
    );
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    expect(find.text('Oat milk'), findsOneWidget);
    expect(
      find.text(
        // Fat and carbs were never given: not shown as 0 (D-241).
        '120\u00a0kcal · 3\u00a0g protein per 1 cup',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Oat milk'));
    await tester.pumpAndSettle();
    await tester.enterText(ownField('Calories'), '90');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save').last);
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('90\u00a0kcal'), findsOneWidget);

    await tester.drag(find.text('Oat milk'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Oat milk'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Oat milk'), findsOneWidget);
    expect(await OwnFoodRepository(db).all(), hasLength(1));
  });

  testWidgets('a box left blank is not known, never 0; a typed 0 is 0 '
      '(D-241)', (tester) async {
    final db = await pumpApp(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add an ingredient'));
    await tester.pumpAndSettle();
    await tester.enterText(ownField('Name'), 'Grandma cookies');
    await tester.enterText(ownField('Serving size'), '1 cookie');
    final saveButton = find.widgetWithText(FilledButton, 'Save').last;
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(find.text('No calories yet per 1 cookie'), findsOneWidget);
    final saved = (await OwnFoodRepository(
      db,
    ).all()).firstWhere((f) => f.name == 'Grandma cookies');
    expect(
      (saved.kcal, saved.protein, saved.fat, saved.carbs),
      (null, null, null, null),
    );
    // Its item recipe has no numbers either: a plan counts it as unknown.
    final recipe = await (db.select(
      db.recipes,
    )..where((r) => r.ownFoodId.equals(saved.id))).getSingle();
    expect(recipe.caloriesPerServing, isNull);

    // Open again: still blank. A typed 0 is a real 0.
    await tester.tap(find.text('Grandma cookies'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, ownField('Calories')), '');
    await tester.enterText(ownField('Calories'), '0');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    final zero = (await OwnFoodRepository(
      db,
    ).all()).firstWhere((f) => f.name == 'Grandma cookies');
    expect((zero.kcal, zero.protein), (0.0, null));
    expect(find.text('0\u00a0kcal per 1 cookie'), findsOneWidget);
  });

  testWidgets('the first start adds the common single items; ⋮ removes '
      'and adds them (D-130)', (tester) async {
    final db = await pumpApp(tester, starterItems: true);
    final repo = OwnFoodRepository(db);
    final all = await repo.all();
    expect(all.where((f) => f.bought == null), hasLength(starterItems.length));
    // And the restaurant and store food, on its own page (D-180).
    expect(all.where((f) => f.bought != null), hasLength(starterBought.length));
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    expect(find.text('Almonds'), findsOneWidget);
    expect(find.textContaining('Good for lunch'), findsWidgets);

    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove simple foods'));
    await tester.pumpAndSettle();
    expect(
      find.text('Removed ${starterItems.length} simple foods'),
      findsOneWidget,
    );
    expect(find.text('Almonds'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Almonds'), findsOneWidget);

    await tester.drag(find.text('Almonds'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Almonds'), findsNothing);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add simple foods'));
    await tester.pumpAndSettle();
    expect(find.text('Added 1 simple food'), findsOneWidget);
    expect(find.text('Almonds'), findsOneWidget);
  });

  testWidgets("with none added yet, the page's own button adds the simple "
      'foods (D-405)', (tester) async {
    final db = await pumpApp(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add simple foods'));
    await tester.pumpAndSettle();
    expect(await OwnFoodRepository(db).all(), hasLength(starterItems.length));
    expect(find.text('Add simple foods'), findsNothing);
    expect(find.text('Almonds'), findsOneWidget);
  });

  testWidgets('Ingredients lists the app’s own foods in groups; a search finds '
      'one by another name; tapping one makes your own copy (D-250)', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foods'));
    await tester.pumpAndSettle();
    expect(find.text('Add simple foods'), findsOneWidget);
    // What the built-in list is for is behind its ⓘ (D-405).
    expect(find.textContaining('from the USDA'), findsNothing);
    await tester.tap(find.byTooltip('About Built-in foods, per 100 g'));
    await tester.pumpAndSettle();
    expect(find.textContaining('from the USDA'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Built-in foods, per 100 g'), findsOneWidget);
    expect(find.text('Poultry'), findsOneWidget);
    expect(find.text('Chicken breast'), findsOneWidget);
    expect(
      find.textContaining(
        '120\u00a0kcal · 22.5\u00a0g protein · 2.6\u00a0g fat · '
        '0\u00a0g carbs',
      ),
      findsOneWidget,
    );

    final search = find.byKey(const Key('own-foods-search'));
    await tester.enterText(search, 'tilapia');
    await tester.pumpAndSettle();
    expect(find.text('Chicken breast'), findsNothing);
    expect(find.text('Fish and shellfish'), findsOneWidget);
    expect(find.text('White fish'), findsOneWidget);
    expect(find.textContaining('Also for “tilapia”'), findsOneWidget);

    await tester.tap(find.text('White fish'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, ownField('Name')), 'White fish');
    expect(fieldText(tester, ownField('Serving size')), '100 g');
    expect(fieldText(tester, ownField('Calories')), '96');
    expect(fieldText(tester, ownField('Protein')), '20.1');
    expect(fieldText(tester, ownField('Fat')), '1.7');
    expect(fieldText(tester, ownField('Carbs')), '0');
    expect(fieldText(tester, ownField('Price')), isNotEmpty);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save').last);
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();

    final saved = (await OwnFoodRepository(db).all()).single;
    expect(saved.name, 'White fish');
    expect(saved.kcal, 96);
    expect(saved.per.text, '100 g');
    // The search is cleared to show it, under Added foods at the top.
    expect(fieldText(tester, search), '');
    expect(find.text('Added foods'), findsOneWidget);
    expect(find.text('White fish'), findsOneWidget);
    // Searched again: yours above the app's own of the same name.
    await tester.enterText(search, 'white fish');
    await tester.pumpAndSettle();
    expect(find.text('White fish'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Added foods')).dy,
      lessThan(tester.getTopLeft(find.text('Built-in foods, per 100 g')).dy),
    );

    await tester.enterText(search, 'zzqx');
    await tester.pumpAndSettle();
    expect(find.text('Nothing matches “zzqx”. Add it with +.'), findsOne);
  });
}
