import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_choice.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';
import 'shopping_test.dart' show pumpShopping, tapText, thursday, ticked;

/// "Add N ticked items to the pantry" (D-460). It's Tuesday 15 December
/// 2026; Chili (onion, garlic, beef, salt) is planned for Thursday.
void main() {
  // `FilledButton.tonalIcon` makes a subclass of its own.
  Finder button(String text) => find.ancestor(
    of: find.text(text),
    matching: find.bySubtype<FilledButton>(),
  );
  final anyButton = find.textContaining('to the pantry');

  Future<Map<String, PantryItem>> pantryOf(AppDatabase db) async => {
    for (final i in await PantryRepository(db).items()) i.name: i,
  };

  Future<void> addByHand(WidgetTester tester, String text) async {
    await tester.tap(find.byTooltip('Add an item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('adds what is ticked, with its amount, and Undo takes it back '
      'out; what is not food stays out', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await addByHand(tester, 'Paper towels');
    await addByHand(tester, '2 lemons');
    expect(anyButton, findsNothing);
    await tapText(tester, 'Paper towels');
    expect(anyButton, findsNothing);
    await tapText(tester, 'Ground beef');
    expect(button('Add 1 ticked item to the pantry'), findsOneWidget);
    await tapText(tester, 'Garlic');
    await tapText(tester, '2 lemons');

    await tapText(tester, 'Add 3 ticked items to the pantry');
    expect(
      find.text('Added 3 items to the pantry · left out Paper towels'),
      findsOneWidget,
    );
    expect(button('Add 3 ticked items to the pantry'), findsNothing);
    final pantry = await pantryOf(db);
    expect(pantry.keys, unorderedEquals(['Ground beef', 'Garlic', 'lemons']));
    expect(pantry['Ground beef']!.quantity, 1);
    expect(pantry['Ground beef']!.unit, 'lb');
    expect(pantry['Ground beef']!.addedOn, Day(2026, 12, 15));
    // "2 cloves" isn't how garlic is sold: some.
    expect(pantry['Garlic']!.quantity, isNull);
    expect(pantry['lemons']!.quantity, 2);
    // The list keeps its ticks.
    expect(ticked(tester, '2 lemons'), isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await pantryOf(db), isEmpty);
    expect(button('Add 3 ticked items to the pantry'), findsOneWidget);
  });

  testWidgets('a second time adds only what was ticked since, also once the '
      'first is used up', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tapText(tester, 'Ground beef');
    await tapText(tester, 'Add 1 ticked item to the pantry');
    expect(find.textContaining('ticked item'), findsNothing);

    await tapText(tester, 'Onion');
    await tapText(tester, 'Add 1 ticked item to the pantry');
    expect((await pantryOf(db)).keys, ['Ground beef', 'Onion']);

    final repo = PantryRepository(db);
    await repo.markGone([
      for (final i in await repo.items()) i.id,
    ], PantryGone.used);
    await tester.pumpAndSettle();
    expect(find.textContaining('ticked item'), findsNothing);

    // Untick all and its Undo are not a new shop.
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Untick all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Onion'), isTrue);
    expect(find.textContaining('ticked item'), findsNothing);
  });

  testWidgets('a double tap adds once', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tapText(tester, 'Ground beef');
    final add = button('Add 1 ticked item to the pantry');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(await PantryRepository(db).items(), hasLength(1));
  });

  testWidgets('what the pantry got another way since (a receipt, its "+") is '
      'not offered', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tapText(tester, 'Ground beef');
    await tapText(tester, 'Onion');
    // Less than the list asks for, so the list still wants it.
    await PantryRepository(db).add('½ lb ground beef');
    await tester.pumpAndSettle();
    expect(button('Add 1 ticked item to the pantry'), findsOneWidget);
  });

  testWidgets('a meal made since: what it used up is left out, the rest of a '
      'head of garlic is not', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tapText(tester, 'Ground beef');
    await tapText(tester, 'Garlic');
    final meal = (await db.select(db.plannedMeals).get()).single;
    await PlanRepository(db).setStatus(meal.id, MealStatus.made);
    await tester.pumpAndSettle();
    await tapText(tester, 'Add 1 ticked item to the pantry');
    expect((await pantryOf(db)).keys, ['Garlic']);
  });

  testWidgets('a ticked staple goes in once', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tapText(tester, 'You probably have · 1');
    // The first is in the fold's own line of names.
    await tester.tap(find.text('Salt').last);
    await tester.pumpAndSettle();
    await tapText(tester, 'Add 1 ticked item to the pantry');
    expect((await pantryOf(db)).keys, ['Salt']);
    expect(find.textContaining('ticked item'), findsNothing);
  });

  testWidgets('chosen recipes: bought for one goes in, and only the rest once '
      'a planned meal needs more', (tester) async {
    final db = await pumpShopping(tester);
    final chili = await addRecipe(db, 'Chili', ingredients: '1 lb ground beef');
    await ChosenRecipeRepository(db).choose({chili: null});
    await tester.pumpAndSettle();
    await tapText(tester, 'Ground beef');
    await tapText(tester, 'Add 1 ticked item to the pantry');
    expect(find.textContaining('ticked item'), findsNothing);

    final tacos = await addRecipe(db, 'Tacos', ingredients: '2 lb ground beef');
    await PlanRepository(db).addMeal(
      day: thursday,
      slot: MealSlot.dinner,
      recipeId: tacos,
      servings: 4,
      people: 1,
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'Ground beef');
    await tapText(tester, 'Add 1 ticked item to the pantry');
    final beef = await PantryRepository(db).items();
    expect(beef.map((i) => i.quantity), [1, 2]);
  });

  testWidgets('goes in the shared pantry the list checks, and says so', (
    tester,
  ) async {
    final db = await pumpShopping(tester, day: thursday);
    final me = await (db.select(
      db.profiles,
    )..where((p) => p.isMe.equals(true))).getSingle();
    await db
        .into(db.sharedPantries)
        .insert(
          SharedPantriesCompanion.insert(
            id: const Value('flat'),
            name: 'Apartment',
            inviteCode: 'ABCDEFGH',
          ),
        );
    await db
        .into(db.pantryMembers)
        .insert(
          PantryMembersCompanion.insert(pantryId: 'flat', profileId: me.id),
        );
    await PantryRepository(db).pick(null, const PantryChoice.shared('flat'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Onion');
    await tapText(tester, 'Add 1 ticked item to Apartment');
    expect(find.text('Added 1 item to Apartment'), findsOneWidget);
    expect((await PantryRepository(db).items()).single.pantryId, 'flat');
  });

  testWidgets('hidden while picking what to send', (tester) async {
    await pumpShopping(tester, day: thursday);
    await tapText(tester, 'Onion');
    expect(find.textContaining('ticked item'), findsOneWidget);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send some items'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ticked item'), findsNothing);
  });
}
