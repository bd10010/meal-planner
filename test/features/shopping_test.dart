import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/share_receiver.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon. [pumpShopping] makes two shopping
/// periods (D-040): Mon 14 – Sun 20, under way (shopped Mon 14), and
/// Mon 21 – Sun 27 (shop Mon 21).
final clock = clockProvider.overrideWithValue(() => DateTime(2026, 12, 15, 12));
final thursday = Day(2026, 12, 17);
final nextTuesday = Day(2026, 12, 22);

const chiliIngredients =
    '1 onion, chopped\n'
    '2 cloves garlic\n'
    '1 lb ground beef\n'
    'salt to taste';

/// Adds the shopping periods [from]…[to] (day numbers of December 2026;
/// past 31 goes on into January).
Future<void> addPeriods(AppDatabase db, List<(int, int)> spans) async {
  final periods = PeriodRepository(db, PlanRepository(db));
  for (final (from, to) in spans) {
    await periods.addPeriod(Day(2026, 12, from), Day(2026, 12, to));
  }
}

/// Opens the Shopping tab with Chili planned on [day] (4 servings, as the
/// recipe makes), and the periods Mon 14 – Sun 20 and Mon 21 – Sun 27
/// unless [periods] is false.
Future<AppDatabase> pumpShopping(
  WidgetTester tester, {
  Day? day,
  bool periods = true,
}) async {
  final db = await pumpApp(tester, overrides: [clock]);
  if (periods) await addPeriods(db, [(14, 20), (21, 27)]);
  if (day != null) {
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    // Planned on Sun 13, before the first period's shop (D-050).
    await PlanRepository(db, now: () => DateTime(2026, 12, 13, 18)).addMeal(
      day: day,
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 4,
      people: 1,
    );
  }
  await tester.tap(navTab('Shopping'));
  await tester.pumpAndSettle();
  return db;
}

ChoiceChip chip(WidgetTester tester, String label) =>
    tester.widget(find.widgetWithText(ChoiceChip, label));

/// A row of the list, by its name.
Finder row(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(ListTile)).first;

bool ticked(WidgetTester tester, String name) => tester
    .widget<Checkbox>(
      find.descendant(of: row(name), matching: find.byType(Checkbox)),
    )
    .value!;

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no shopping period: a way to make one on the Plan tab', (
    tester,
  ) async {
    await pumpShopping(tester, periods: false);
    expect(find.text('No shopping period yet'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.tap(find.text('Go to the plan'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets('no shopping period: + still adds, to a list of its own; a '
      'period made later takes it over', (tester) async {
    final db = await pumpShopping(tester, periods: false);
    Future<void> add(String text) async {
      await tester.tap(find.byTooltip('Add an item'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
    }

    await add('Paper towels');
    expect(find.text('Your list'), findsOneWidget);
    expect(find.text('No shopping period yet · 1 to buy'), findsOneWidget);
    expect(find.text('No meals planned for these days yet.'), findsNothing);
    // Undo of the only one: back to the way to make a period.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Paper towels'), findsNothing);
    expect(find.text('Go to the plan'), findsOneWidget);

    await add('Paper towels');
    await add('2 lemons');
    // Ticked, it stays, struck through.
    await tester.tap(find.text('2 lemons'));
    await tester.pumpAndSettle();
    expect(ticked(tester, '2 lemons'), isTrue);
    expect(find.text('No shopping period yet · 1 to buy'), findsOneWidget);

    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await addPeriods(db, [(21, 27)]);
    await tester.pumpAndSettle();
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Your list'), findsNothing);
    expect(find.text('Mon 21 – Sun 27'), findsOneWidget);
    expect(ticked(tester, 'Paper towels'), isFalse);
  });

  testWidgets('no shopping period: what was never bought from the last one '
      'is still on the list', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(7, 13)]);
    final shop = ShoppingRepository(db);
    await shop.addItem(Day(2026, 12, 13), 'Paper towels');
    final bought = await shop.addItem(Day(2026, 12, 13), 'Batteries');
    await shop.setItemTicked(bought!, true);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(find.text('No shopping period yet · 1 to buy'), findsOneWidget);
    expect(find.text('Paper towels'), findsOneWidget);
    expect(find.text('Batteries'), findsNothing);
  });

  testWidgets('nothing planned: both periods offered, the next one shown, '
      'and a way to the plan', (tester) async {
    await pumpShopping(tester);
    expect(visibleTitle('Shopping list'), findsOneWidget);
    expect(find.text('Nothing to buy yet'), findsOneWidget);
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);
    expect(chip(tester, 'Mon 14 – Sun 20').selected, isFalse);
    expect(find.text('Shopping day: Mon 21'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.share_outlined),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.text('Go to the plan'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets('a meal in this period only: the list opens on it, by '
      'aisle, with salt folded away', (tester) async {
    await pumpShopping(tester, day: thursday);
    expect(chip(tester, 'Mon 14 – Sun 20').selected, isTrue);
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);

    expect(find.text('Produce'), findsOneWidget);
    expect(find.text('Meat & fish'), findsOneWidget);
    expect(
      find.descendant(of: row('Garlic'), matching: find.text('2 cloves')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row('Ground beef'), matching: find.text('1 lb')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row('Onion'), matching: find.text('Chili')),
      findsOneWidget,
    );
    // Thursday is 3 days after the shop; ground beef keeps 1 (D-048).
    expect(
      find.descendant(
        of: row('Ground beef'),
        matching: find.text('Chili · Freeze it'),
      ),
      findsOneWidget,
    );
    // Store order: produce before meat.
    expect(
      tester.getTopLeft(find.text('Onion')).dy,
      lessThan(tester.getTopLeft(find.text('Ground beef')).dy),
    );
    // Salt is a staple: folded, named, not counted.
    expect(find.text('You probably have · 1'), findsOneWidget);
    expect(find.text('Salt'), findsOneWidget); // the folded section's names
    await tapText(tester, 'You probably have · 1');
    expect(find.byType(Checkbox), findsNWidgets(4));

    // The next period has nothing yet.
    await tester.ensureVisible(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to buy yet'), findsOneWidget);
    expect(find.text('Shopping day: Mon 21'), findsOneWidget);
    await tester.tap(find.text('Mon 14 – Sun 20'));
    await tester.pumpAndSettle();
    expect(find.text('Garlic'), findsOneWidget);
  });

  testWidgets('a meal in the next period: the list opens on it', (
    tester,
  ) async {
    await pumpShopping(tester, day: nextTuesday);
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);
    expect(find.text('Shopping day: Mon 21 · 3 to buy'), findsOneWidget);
    expect(find.text('Garlic'), findsOneWidget);
  });

  testWidgets("on a period's own shopping day its list opens, and the next "
      'period is a chip away', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(15, 20), (21, 27)]);
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    final soup = await addRecipe(db, 'Soup', ingredients: '2 carrots');
    final plans = PlanRepository(db);
    for (final (day, recipe) in [(thursday, chili), (nextTuesday, soup)]) {
      await plans.addMeal(
        day: day,
        slot: MealSlot.dinner,
        recipeId: recipe,
        servings: 4,
        people: 1,
      );
    }
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();

    expect(chip(tester, 'Tue 15 – Sun 20').selected, isTrue);
    expect(find.text('Shopping day: today · 3 to buy'), findsOneWidget);
    expect(find.text('Garlic'), findsOneWidget);
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping day: Mon 21 · 1 to buy'), findsOneWidget);
    expect(find.text('Carrots'), findsOneWidget);
    expect(find.text('Garlic'), findsNothing);
  });

  testWidgets('a tap ticks an item and moves it to the end of its aisle; '
      'another tap unticks it', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    expect(
      tester.getTopLeft(find.text('Garlic')).dy,
      lessThan(tester.getTopLeft(find.text('Onion')).dy),
    );

    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Garlic'), isTrue);
    expect(find.text('Shopping day was Mon 14 · 2 to buy'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Garlic')).dy,
      greaterThan(tester.getTopLeft(find.text('Onion')).dy),
    );
    final items = await db.select(db.shoppingItems).get();
    expect(items.single.itemKey, 'garlic');
    expect(items.single.tripEnd, Day(2026, 12, 20));
    expect(items.single.checkedAt, isNotNull);

    // The tick box does the same.
    await tester.tap(
      find.descendant(of: row('Garlic'), matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Garlic'), isFalse);
    expect((await db.select(db.shoppingItems).get()).single.checkedAt, isNull);
  });

  testWidgets('+ adds an item by hand; Undo takes it away; its sheet '
      'deletes it with Undo', (tester) async {
    await pumpShopping(tester, day: thursday);
    await tester.tap(find.byTooltip('Add an item'));
    await tester.pumpAndSettle();
    expect(find.text('Add to the list'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2 lemons');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Added 2 lemons'), findsOneWidget);
    expect(
      find.descendant(of: row('2 lemons'), matching: find.text('Added by you')),
      findsOneWidget,
    );
    expect(find.text('Shopping day was Mon 14 · 4 to buy'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('2 lemons'), findsNothing);

    // Again, then Delete from its sheet.
    await tester.tap(find.byTooltip('Add an item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Paper towels');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Paper towels'));
    await tester.longPress(find.text('Paper towels'));
    await tester.pumpAndSettle();
    expect(find.text('Aisle'), findsOneWidget);
    expect(find.text('I always have this'), findsNothing);
    await tapText(tester, 'Delete');
    expect(find.text('Deleted Paper towels'), findsOneWidget);
    expect(find.text('Paper towels'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Paper towels', skipOffstage: false), findsOneWidget);
  });

  testWidgets('an item added for an earlier period carries over until it is '
      'ticked, and stays on the list ticked', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20), (21, 27)]);
    final shop = ShoppingRepository(db);
    await shop.addItem(Day(2026, 12, 20), 'Paper towels');
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    await PlanRepository(db).addMeal(
      day: nextTuesday,
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 4,
      people: 1,
    );
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);

    await scrollTo(tester, find.text('Paper towels'));
    await tester.tap(find.text('Paper towels'));
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Paper towels'), isTrue);
    final item = (await db.select(db.shoppingItems).get()).single;
    expect(item.tripEnd, Day(2026, 12, 27));
  });

  testWidgets('press and hold: what needs it; "I always have this" moves it '
      'to the staples, with Undo', (tester) async {
    await pumpShopping(tester, day: thursday);
    await tester.longPress(find.text('Garlic'));
    await tester.pumpAndSettle();
    expect(find.text('For'), findsOneWidget);
    expect(find.text('Thu 17 · Chili · 2 cloves'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Produce'))
          .selected,
      isTrue,
    );

    await tapText(tester, 'I always have this');
    expect(find.text('Moved Garlic to You probably have'), findsOneWidget);
    expect(find.text('You probably have · 2'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 2 to buy'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('You probably have · 1'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);

    // And salt back onto the list.
    await tapText(tester, 'You probably have · 1');
    await tester.longPress(find.text('Salt').last);
    await tester.pumpAndSettle();
    await tapText(tester, 'I always have this');
    expect(find.text('Salt is back on the list'), findsOneWidget);
    expect(find.textContaining('You probably have'), findsNothing);
    expect(find.text('Salt'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 4 to buy'), findsOneWidget);
  });

  testWidgets('an aisle chip moves the item, with Undo', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    await tester.longPress(find.text('Onion'));
    await tester.pumpAndSettle();
    final other = find.widgetWithText(ChoiceChip, 'Frozen');
    await tester.ensureVisible(other);
    await tester.pumpAndSettle();
    await tester.tap(other);
    await tester.pumpAndSettle();

    expect(find.text('Moved Onion to Frozen'), findsOneWidget);
    expect(find.text('Frozen'), findsOneWidget);
    final pref = (await db.select(db.shoppingPrefs).get()).single;
    expect(pref.itemKey, 'onion');

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Frozen'), findsNothing);
    expect((await db.select(db.shoppingPrefs).get()).single.aisle, isNull);
  });

  testWidgets('Share sends what is left to buy, by aisle, without staples '
      'or ticked items', (tester) async {
    MethodCall? sent;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShareReceiver.channel,
      (call) async {
        if (call.method == 'shareText') sent = call;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ShareReceiver.channel,
        null,
      ),
    );
    await pumpShopping(tester, day: thursday);
    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Share the list'));
    await tester.pumpAndSettle();

    final args = sent!.arguments as Map;
    expect(args['subject'], 'Shopping list · Mon 14 – Sun 20');
    expect(
      args['text'],
      'Shopping list · Mon 14 – Sun 20\n'
      '\n'
      'Produce\n'
      '• Onion: 1\n'
      '\n'
      'Meat & fish\n'
      '• Ground beef: 1 lb (freeze it)',
    );
  });

  testWidgets('Share without a share sheet copies the list', (tester) async {
    // No Android side, as when the channel has no handler. (An unanswered
    // channel replies outside the test's clock, so fake the answer.)
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShareReceiver.channel,
      (call) async =>
          call.method == 'shareText' ? throw MissingPluginException() : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ShareReceiver.channel,
        null,
      ),
    );
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpShopping(tester, day: thursday);
    await tester.tap(find.byTooltip('Share the list'));
    await tester.pumpAndSettle();
    expect(find.text('Copied the list'), findsOneWidget);
    expect(copied, startsWith('Shopping list · Mon 14 – Sun 20\n'));
    expect(copied, contains('• Garlic: 2 cloves'));
  });

  group('Send some items (D-284)', () {
    /// The messages handed to Android's share sheet.
    List<Map<Object?, Object?>> recordShares(WidgetTester tester) {
      final sent = <Map<Object?, Object?>>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(ShareReceiver.channel, (call) async {
        if (call.method == 'shareText') sent.add(call.arguments as Map);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ShareReceiver.channel, null),
      );
      return sent;
    }

    Future<void> startPicking(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send some items'));
      await tester.pumpAndSettle();
    }

    IconButton send(WidgetTester tester) =>
        tester.widget(find.widgetWithIcon(IconButton, Icons.send_outlined));

    testWidgets('sends only the picked items, a staple too, and ticks '
        'nothing', (tester) async {
      final sent = recordShares(tester);
      final db = await pumpShopping(tester, day: thursday);
      await startPicking(tester);
      expect(find.text('Pick items'), findsOneWidget);
      expect(find.byTooltip('Add an item'), findsNothing);
      expect(send(tester).onPressed, isNull);

      await tapText(tester, 'Ground beef');
      await tapText(tester, 'Garlic');
      await tapText(tester, 'Onion');
      await tapText(tester, 'Onion'); // Dropped again.
      await tapText(tester, 'You probably have · 1');
      // The first is the section's own line of names.
      final salt = find.text('Salt').last;
      await tester.ensureVisible(salt);
      await tester.pumpAndSettle();
      await tester.tap(salt);
      await tester.pumpAndSettle();
      expect(find.text('3 selected'), findsOneWidget);

      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(sent.single['subject'], 'Shopping list');
      // Store order, and no "freeze it": that's for the cook.
      expect(
        sent.single['text'],
        'From my shopping list:\n'
        '• Garlic: 2 cloves\n'
        '• Ground beef: 1 lb\n'
        '• Salt',
      );

      // Picking is over, and nothing was ticked off.
      expect(visibleTitle('Shopping list'), findsOneWidget);
      expect(find.byTooltip('Add an item'), findsOneWidget);
      expect(await db.select(db.shoppingItems).get(), isEmpty);
    });

    testWidgets("Select all takes what's left to buy; a press picks too", (
      tester,
    ) async {
      final sent = recordShares(tester);
      await pumpShopping(tester, day: thursday);
      await tester.tap(find.text('Garlic'));
      await tester.pumpAndSettle();
      await startPicking(tester);
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.byTooltip('Select all'), findsNothing);

      // No item sheet, and the ticked garlic stays ticked.
      await tester.longPress(find.text('Onion'));
      await tester.pumpAndSettle();
      expect(find.text('Aisle'), findsNothing);
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      expect(
        sent.single['text'],
        'From my shopping list:\n• Ground beef: 1 lb',
      );
      expect(ticked(tester, 'Garlic'), isTrue);
    });

    testWidgets('back, ✕ and another list end picking', (tester) async {
      await pumpShopping(tester, day: thursday);
      await startPicking(tester);
      await tapText(tester, 'Onion');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(visibleTitle('Shopping list'), findsOneWidget);
      expect(ticked(tester, 'Onion'), isFalse);

      // Starts from nothing again.
      await startPicking(tester);
      expect(find.text('Pick items'), findsOneWidget);
      await tester.tap(find.byTooltip('Cancel selection'));
      await tester.pumpAndSettle();
      expect(visibleTitle('Shopping list'), findsOneWidget);

      await startPicking(tester);
      await tapText(tester, 'Onion');
      await tester.ensureVisible(find.text('Mon 21 – Sun 27'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mon 21 – Sun 27'));
      await tester.pumpAndSettle();
      expect(visibleTitle('Shopping list'), findsOneWidget);
    });
  });

  testWidgets('a meal marked made needs nothing any more: what was not '
      'bought goes, what was ticked stays, and other meals keep theirs '
      '(D-455)', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    final plans = PlanRepository(db);
    final eggs = await addRecipe(
      db,
      'Omelette',
      ingredients: '2 eggs\n1 onion',
      servings: 1,
    );
    final today = await plans.addMeal(
      day: Day(2026, 12, 15),
      slot: MealSlot.breakfast,
      recipeId: eggs,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    Finder amount(String name, String text) =>
        find.descendant(of: row(name), matching: find.text(text));
    expect(find.text('Eggs'), findsOneWidget);
    expect(amount('Onion', '2'), findsOneWidget);

    await plans.setStatus(today, MealStatus.made);
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsNothing);
    expect(find.textContaining('3 to buy'), findsOneWidget);
    // The chili still needs its onion; ticking it is for that one.
    expect(amount('Onion', '1'), findsOneWidget);
    await tapText(tester, 'Onion');
    expect(ticked(tester, 'Onion'), isTrue);
    expect(amount('Onion', '1'), findsOneWidget);

    // Not made after all: back, and the eggs with it.
    await plans.setStatus(today, MealStatus.planned);
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);

    // Bought, then made: it stays, ticked.
    await tapText(tester, 'Eggs');
    await plans.setStatus(today, MealStatus.made);
    await tester.pumpAndSettle();
    expect(ticked(tester, 'Eggs'), isTrue);
  });

  testWidgets('every meal made: nothing to buy, and it says why', (
    tester,
  ) async {
    final db = await pumpShopping(tester, day: thursday);
    final meal = (await db.select(db.plannedMeals).get()).single;
    await PlanRepository(db).setStatus(meal.id, MealStatus.made);
    await tester.pumpAndSettle();
    expect(find.text('Nothing to buy'), findsOneWidget);
    expect(
      find.text('Every meal planned for Mon 14 – Sun 20 is made.'),
      findsOneWidget,
    );
    // An item added by hand: no "No meals planned" above it.
    await tester.tap(find.byTooltip('Add an item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Paper towels');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Paper towels'), findsOneWidget);
    expect(find.text('No meals planned for these days yet.'), findsNothing);
  });

  testWidgets('Untick all, then Undo', (tester) async {
    await pumpShopping(tester, day: thursday);
    await tester.tap(find.text('Garlic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onion'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping day was Mon 14 · 1 to buy'), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Untick all'));
    await tester.pumpAndSettle();
    expect(find.text('Unticked 2 items'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping day was Mon 14 · 1 to buy'), findsOneWidget);
    expect(ticked(tester, 'Garlic'), isTrue);
  });

  testWidgets('the list follows the plan by itself: a meal added, moved or '
      'deleted, and new dates for the period (D-052 item 7)', (tester) async {
    final db = await pumpShopping(tester, day: thursday);
    final plans = PlanRepository(db);
    // Picked, so the list stays on it once the next period has meals.
    await tester.tap(find.text('Mon 14 – Sun 20'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);

    final salad = await addRecipe(db, 'Salad', ingredients: '1 cucumber');
    final saladMeal = await plans.addMeal(
      day: Day(2026, 12, 19),
      slot: MealSlot.dinner,
      recipeId: salad,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    expect(find.text('Cucumber'), findsOneWidget);
    expect(find.text('Shopping day was Mon 14 · 4 to buy'), findsOneWidget);

    // Moved into the next period: off this list.
    await plans.moveMeal(saladMeal, nextTuesday, MealSlot.dinner);
    await tester.pumpAndSettle();
    expect(find.text('Cucumber'), findsNothing);
    expect(find.text('Shopping day was Mon 14 · 3 to buy'), findsOneWidget);

    // New dates that leave Thursday out delete its chili (D-041).
    final period = (await db.select(db.shoppingPeriods).get()).firstWhere(
      (p) => p.startDay == Day(2026, 12, 14),
    );
    await PeriodRepository(
      db,
      plans,
    ).changeDates(period.id, Day(2026, 12, 14), Day(2026, 12, 16));
    await tester.pumpAndSettle();
    expect(find.text('Ground beef'), findsNothing);
    expect(chip(tester, 'Mon 14 – Wed 16').selected, isTrue);
    expect(find.text('Nothing to buy yet'), findsOneWidget);
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    expect(find.text('Cucumber'), findsOneWidget);
  });

  testWidgets('Refresh list and pulling down read the plan again, and '
      'notice a new day (D-054)', (tester) async {
    var now = DateTime(2026, 12, 15, 12);
    final db = await pumpApp(
      tester,
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    await addPeriods(db, [(14, 20), (21, 27)]);
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    final plans = PlanRepository(db);
    for (final day in [thursday, nextTuesday]) {
      await plans.addMeal(
        day: day,
        slot: MealSlot.dinner,
        recipeId: chili,
        servings: 4,
        people: 1,
      );
    }
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);
    expect(find.text('Shopping day: Mon 21 · 3 to buy'), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refresh list'));
    await tester.pumpAndSettle();
    expect(find.text('The list matches the plan'), findsOneWidget);
    expect(find.text('Shopping day: Mon 21 · 3 to buy'), findsOneWidget);

    // The app stayed open past midnight into the next period's shopping
    // day: a pull down brings the list up to date.
    now = DateTime(2026, 12, 21, 9);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.fling(find.text('Garlic'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('The list matches the plan'), findsOneWidget);
    expect(find.text('Shopping day: today · 3 to buy'), findsOneWidget);
    // The period that ended is no longer offered: no chips, just the dates.
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Mon 21 – Sun 27'), findsOneWidget);
  });

  testWidgets("the calendar's Shopping badge opens the list", (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20), (21, 27)]);
    await tester.pumpAndSettle();
    // The Plan tab opens on the period under way (D-042).
    await tapBadge(tester, 'Mon 21 Dec', periodsAhead: 1);
    expect(visibleTitle('Shopping list'), findsOneWidget);
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);
  });

  testWidgets("a period's badge opens what its shop buys, whichever period "
      'was picked before (D-038)', (tester) async {
    // As on the emulator: a period under way, shopped today.
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(15, 20), (21, 27), (28, 34)]);
    final chili = await addRecipe(db, 'Chili', ingredients: chiliIngredients);
    final plans = PlanRepository(db);
    for (final day in [thursday, Day(2026, 12, 29)]) {
      await plans.addMeal(
        day: day,
        slot: MealSlot.dinner,
        recipeId: chili,
        servings: 4,
        people: 1,
      );
    }
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon 21 – Sun 27'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to buy yet'), findsOneWidget);

    // Today's badge: today's period, not the one picked last.
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tapBadge(tester, 'Today · Tue 15 Dec');
    expect(chip(tester, 'Tue 15 – Sun 20').selected, isTrue);
    expect(find.text('Shopping day: today · 3 to buy'), findsOneWidget);

    // The Plan tab shows one period at a time and remembers which.
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tapBadge(tester, 'Mon 21 Dec', periodsAhead: 1);
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);

    // A later period the chips don't usually offer gets a chip of its own
    // while it's picked.
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tapBadge(tester, 'Mon 28 Dec', periodsAhead: 1);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(chip(tester, 'Mon 28 – Sun 3').selected, isTrue);
    expect(find.text('Shopping day: Mon 28 · 3 to buy'), findsOneWidget);
    await tester.tap(find.text('Tue 15 – Sun 20'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    expect(find.text('Garlic'), findsOneWidget);
  });

  testWidgets('only items added by hand: a line says no meals are planned, '
      'and names get a capital', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addPeriods(db, [(14, 20), (21, 27)]);
    await ShoppingRepository(db).addItem(Day(2026, 12, 20), 'paper towels');
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(chip(tester, 'Mon 21 – Sun 27').selected, isTrue);
    expect(find.text('Nothing to buy yet'), findsNothing);
    expect(find.text('Paper towels'), findsOneWidget);
    expect(find.text('No meals planned for these days yet.'), findsOneWidget);

    await tester.tap(find.text('Go to the plan'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}

/// Taps the 🛒 Shopping badge in the calendar's day [heading], after
/// going [periodsAhead] periods on from the one the Plan tab shows.
Future<void> tapBadge(
  WidgetTester tester,
  String heading, {
  int periodsAhead = 0,
}) async {
  for (var i = 0; i < periodsAhead; i++) {
    await tester.tap(find.byTooltip('Next period'));
    await tester.pumpAndSettle();
  }
  await scrollTo(tester, find.text(heading));
  await tester.tap(
    find.descendant(
      of: find
          .ancestor(of: find.text(heading), matching: find.byType(Row))
          .first,
      matching: find.text('Shopping'),
    ),
  );
  await tester.pumpAndSettle();
}
