import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry_choice.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/pantry/shared_pantry.dart';
import 'package:meal_planner/features/receipts/receipt_providers.dart';

import '../fake_account_backend.dart';
import '../fake_sync_server.dart';
import '../helpers.dart';
import '../sync_phone.dart';
import 'receipts_test.dart' show FakeScanner, kroger;

/// Shared pantries on the Pantry tab (5c-3, PLAN_5c3), through the real
/// app: the phone is Sam's; Ben is another phone on the same fake server.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Thursday 7 January 2027, noon.
  DateTime now() => DateTime(2027, 1, 7, 12);

  late FakeSyncServer server;
  late Phone ben;

  /// Sam's phone on the Pantry tab. [mine]: what's in My pantry. [flat]:
  /// Ben's "Apartment" (with milk and eggs) exists, and Sam is in it.
  Future<({AppDatabase db, PantryRepository pantry, String flat})> pumpSam(
    WidgetTester tester, {
    bool signedIn = true,
    bool flat = false,
    List<String> mine = const [],
  }) async {
    server = FakeSyncServer()..addProfile('p-sam', 'user-sam', 'Sam Lee');
    final account = FakeAccountBackend(next: sam)
      ..profiles['user-sam'] = const RemoteProfile(
        id: 'p-sam',
        userId: 'user-sam',
        displayName: 'Sam Lee',
      );
    ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    addTearDown(() => ben.close());
    await ben.signIn('Ben Ito');
    var id = '';
    if (flat) {
      id = await ben.pantries.create(name: 'Apartment');
      await ben.pantry.add('1 gallon milk', pantryId: id);
      await ben.pantry.add('12 eggs', pantryId: id);
      await ben.sync.syncNow();
      await server.as('user-sam').rpc('join_shared_pantry', {
        'p_code': pantryCode(server, id),
      });
    }
    final scanner = FakeScanner([kroger]);
    final db = testDatabase();
    final pantry = PantryRepository(db, now: now);
    for (final m in mine) {
      await pantry.add(m);
    }
    await PeriodRepository(
      db,
      PlanRepository(db),
    ).addPeriod(Day(2027, 1, 7), Day(2027, 1, 13));
    if (signedIn) await AccountRepository(db, account).signIn();
    await pumpApp(
      tester,
      db: db,
      overrides: [
        clockProvider.overrideWithValue(now),
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as('user-sam')),
        receiptScannerProvider.overrideWithValue(scanner),
        receiptTextLogProvider.overrideWithValue(scanner),
      ],
    );
    await settle(tester);
    await tester.tap(navTab('Pantry'));
    await tester.pumpAndSettle();
    return (db: db, pantry: pantry, flat: id);
  }

  Future<void> menu(WidgetTester tester, String item) async {
    await tester.tap(find.byTooltip('Pantry options').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  Future<void> switchTo(WidgetTester tester, String name) async {
    await tester.tap(find.byType(PantryTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, name));
    await tester.pumpAndSettle();
  }

  Future<PantryChoice> own(PantryRepository p) async => (await p.choices()).own;

  testWidgets('signed out: New shared pantry signs in first, then makes it '
      'with your food in it, used for your meals, and offers Invite', (
    tester,
  ) async {
    final w = await pumpSam(tester, signedIn: false, mine: ['milk', 'rice']);
    expect(visibleTitle('Pantry'), findsOneWidget);
    await menu(tester, 'New shared pantry');
    expect(find.text('Share a pantry'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await settle(tester);

    expect(find.text('New shared pantry'), findsOneWidget);
    final create = find.widgetWithText(FilledButton, 'Create');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
    await tester.enterText(fieldLabelled('Name'), 'Apartment');
    await tester.pumpAndSettle();
    expect(find.text('Bring my 2 items'), findsOneWidget);
    expect(find.text('Use it for my meals'), findsOneWidget);
    await tester.tap(create);
    await settle(tester);

    expect(visibleTitle('Apartment'), findsOneWidget);
    expect(find.text('Made Apartment'), findsOneWidget);
    expect(find.text('Just you so far'), findsOneWidget);
    expect(find.textContaining('Your meals use it'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Invite'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    final flat = server.rows('shared_pantries').single['id']! as String;
    expect(await own(w.pantry), PantryChoice.shared(flat));
    expect(
      {for (final r in server.rows('pantry_items')) r['name']},
      {'milk', 'rice'},
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('joining keeps your own food apart unless you bring it; the '
      'title switches between the two', (tester) async {
    final w = await pumpSam(tester, mine: ['yogurt']);
    final flat = await ben.pantries.create(name: 'Apartment');
    await ben.pantry.add('12 eggs', pantryId: flat);
    await ben.sync.syncNow();

    await menu(tester, 'Join with a code');
    await tester.enterText(fieldWithHint('K7QM'), 'zzzzzzzz');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(find.text('No pantry has that code.'), findsOneWidget);
    await tester.enterText(fieldWithHint('K7QM'), pantryCode(server, flat));
    await tester.pumpAndSettle();
    // Not used for Sam's meals, this time.
    await tester.tap(find.text('Use it for my meals'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await settle(tester);

    expect(visibleTitle('Apartment'), findsOneWidget);
    expect(find.text('Joined Apartment'), findsOneWidget);
    expect(find.text('You and Ben'), findsOneWidget);
    expect(find.textContaining('Not used for your meals'), findsOneWidget);
    expect(find.text('Eggs'), findsOneWidget);
    expect(find.text('Yogurt'), findsNothing);
    expect(await own(w.pantry), PantryChoice.mine);

    await switchTo(tester, 'My pantry');
    expect(visibleTitle('My pantry'), findsOneWidget);
    expect(find.text('Yogurt'), findsOneWidget);
    expect(find.text('Eggs'), findsNothing);
    expect(find.text('You and Ben'), findsNothing);
  });

  testWidgets('"+" and a swipe work on the pantry shown, and reach the other '
      'phone', (tester) async {
    final w = await pumpSam(tester, flat: true);
    await PlanRepository(w.db, now: now).addMeal(
      day: Day(2027, 1, 8),
      slot: MealSlot.dinner,
      recipeId: await addRecipe(w.db, 'Tacos', ingredients: '8 tortillas'),
      servings: 4,
      people: 1,
    );
    await switchTo(tester, 'Apartment');
    await tester.tap(find.byTooltip('Add to the pantry'));
    await tester.pumpAndSettle();
    expect(find.text('Add to Apartment'), findsOneWidget);
    await tester.enterText(fieldWithHint('2 lb'), 'butter');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Butter'), findsWidgets);
    // Something off the shopping list goes in the same one.
    final chip = find.descendant(
      of: find.byType(FilterChip),
      matching: find.textContaining('ortillas'),
    );
    await tester.tap(chip.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Done'));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Milk'), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Milk used up'), findsOneWidget);
    await settle(tester);
    await tester.runAsync(ben.sync.syncNow);
    expect(
      {for (final i in await ben.pantry.items()) i.name.toLowerCase()},
      {'eggs', 'butter', 'tortillas'},
    );
    expect((await w.pantry.items()).every((i) => i.pantryId == w.flat), isTrue);

    // Food you put in yourself doesn't say who added it.
    await tester.tap(find.text('Butter'));
    await tester.pumpAndSettle();
    expect(find.text('Move to My pantry'), findsOneWidget);
    expect(find.textContaining('added by'), findsNothing);
  });

  testWidgets('a scanned receipt goes to the pantry shown, and says which', (
    tester,
  ) async {
    final w = await pumpSam(tester, flat: true);
    await switchTo(tester, 'Apartment');
    await tester.tap(find.byTooltip('Add to the pantry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan a receipt'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('to Apartment').last);
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Added .* to Apartment$')), findsOne);
    final items = await w.pantry.items();
    expect(items.length, greaterThan(2));
    expect(items.every((i) => i.pantryId == w.flat), isTrue);
  });

  testWidgets("someone else's food says who added it; Move takes it to My "
      'pantry, with Undo', (tester) async {
    final w = await pumpSam(tester, flat: true);
    await switchTo(tester, 'Apartment');
    await tester.tap(find.text('Eggs'));
    await tester.pumpAndSettle();
    expect(find.textContaining('added by Ben'), findsOneWidget);
    await tester.ensureVisible(find.text('Move to My pantry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to My pantry'));
    await tester.pumpAndSettle();
    expect(find.text('Moved Eggs to My pantry'), findsOneWidget);
    expect(find.text('Eggs'), findsNothing);
    expect(
      (await w.pantry.items()).singleWhere((i) => i.name == 'eggs').pantryId,
      isNull,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);
  });

  testWidgets('leaving: the food stays for Ben, Undo joins again; alone, the '
      'menu says Stop sharing and the food moves to My pantry', (tester) async {
    final w = await pumpSam(tester, flat: true);
    await switchTo(tester, 'Apartment');
    await menu(tester, 'Leave pantry');
    await settle(tester);
    expect(find.text('Left Apartment. The food stays there.'), findsOneWidget);
    // No shared pantry left: the plain title again.
    expect(visibleTitle('Pantry'), findsOneWidget);
    expect(await w.pantry.items(), isEmpty);
    expect(await ben.pantry.items(), hasLength(2));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(visibleTitle('Apartment'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);

    await tester.runAsync(() async {
      await ben.sync.syncNow();
      await ben.pantries.leave(w.flat);
    });
    await settle(tester);
    expect(find.text('Just you so far'), findsOneWidget);
    await menu(tester, 'Stop sharing');
    await settle(tester);
    expect(
      find.text('Stopped sharing Apartment. The food is in My pantry.'),
      findsOneWidget,
    );
    expect(visibleTitle('Pantry'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect((await w.pantry.items()).every((i) => i.pantryId == null), isTrue);
  });

  testWidgets('People: who is in it and the code; a name change shows on the '
      'title', (tester) async {
    final w = await pumpSam(tester, flat: true);
    await switchTo(tester, 'Apartment');
    await tester.tap(find.text('You and Ben'));
    await tester.pumpAndSettle();
    expect(find.text('Sam Lee'), findsOneWidget);
    expect(find.text('Ben Ito'), findsOneWidget);
    final code = pantryCode(server, w.flat);
    expect(
      find.text('Code ${code.substring(0, 4)}-${code.substring(4)}'),
      findsOneWidget,
    );
    expect(find.text('The food stays for the others'), findsOneWidget);
    await pressBack(tester);
    await menu(tester, 'Change name');
    await tester.enterText(find.byType(TextField).last, 'Flat 4');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(visibleTitle('Flat 4'), findsOneWidget);
  });

  testWidgets('the shopping list checks the pantry picked for your meals, and '
      'a shared plan its own (D-279)', (tester) async {
    final w = await pumpSam(tester, flat: true);
    final plans = PlanRepository(w.db, now: now);
    final omelette = await addRecipe(w.db, 'Omelette', ingredients: '2 eggs');
    await plans.addMeal(
      day: Day(2027, 1, 8),
      slot: MealSlot.breakfast,
      recipeId: omelette,
      servings: 4,
      people: 1,
    );
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    // My pantry is empty; the eggs are in Apartment.
    expect(find.text('Eggs'), findsOneWidget);
    expect(find.textContaining('You probably have'), findsNothing);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantry it checks'));
    await tester.pumpAndSettle();
    expect(find.text('Pantry for your meals'), findsOneWidget);
    expect(find.text('Same as your meals'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'Apartment'));
    await tester.pumpAndSettle();
    expect(find.text('Your meals use Apartment'), findsOneWidget);
    expect(find.text('You probably have · 1'), findsOneWidget);
    expect(await own(w.pantry), PantryChoice.shared(w.flat));

    // Game night, picked None: its sheet starts on "Same as your meals".
    final plan = await tester.runAsync(() async {
      final id = await ben.shared.create(
        name: 'Game night',
        start: sat9,
        end: sat9,
      );
      final code = server.row('shared_plans', id)!['invite_code'];
      await server.as('user-sam').rpc('join_shared_plan', {'p_code': code});
      return id;
    });
    await settle(tester);
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Shared'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Shared plan options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantry for this plan'));
    await tester.pumpAndSettle();
    expect(find.text('Pantry for Game night'), findsOneWidget);
    expect(find.text('Same as your meals'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'None'));
    await tester.pumpAndSettle();
    expect(find.text('Game night uses no pantry'), findsOneWidget);
    final picks = await w.pantry.choices();
    expect(picks.forPlan(plan), PantryChoice.none);
    expect(picks.own, PantryChoice.shared(w.flat));
  });

  testWidgets('changes that come in while another tab is open are there when '
      'you come back', (tester) async {
    final w = await pumpSam(tester, flat: true, mine: ['rice']);
    await switchTo(tester, 'Apartment');
    for (final tab in ['Shopping', 'Plan']) {
      await tester.tap(navTab(tab));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await ben.pantry.add('butter $tab', pantryId: w.flat);
        await ben.pantries.rename(w.flat, 'Flat $tab');
        await ben.sync.syncNow();
      });
      await w.pantry.add('beans $tab');
      await w.pantry.pick(
        null,
        tab == 'Plan' ? PantryChoice.none : PantryChoice.shared(w.flat),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(navTab('Pantry'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(visibleTitle('Flat $tab'), findsOneWidget);
      expect(find.text('Butter $tab'), findsOneWidget);
      expect(find.text('Beans $tab'), findsNothing);
    }
    // Sam leaves it on another phone, with this tab closed.
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await server.as('user-sam').rpc('leave_shared_pantry', {
        'p_pantry': w.flat,
      });
    });
    await settle(tester);
    await tester.tap(navTab('Pantry'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(visibleTitle('Pantry'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
  });

  testWidgets("chosen recipes (D-300) check your meals' pantry too: their "
      "list, and the recipe page's sheet", (tester) async {
    final w = await pumpSam(tester, flat: true);
    final id = await addRecipe(w.db, 'Omelette', ingredients: '2 eggs');
    // A list of their own: no period.
    final periods = PeriodRepository(w.db, PlanRepository(w.db));
    await periods.deletePeriod(
      (await tester.runAsync(() => periods.watchPeriods().first))!.single.id,
    );
    await ChosenRecipeRepository(w.db).choose({id: null});
    await tester.pumpAndSettle();

    Future<void> sheetSays(Matcher atHome) async {
      await tester.tap(navTab('Library'));
      await tester.pumpAndSettle();
      // Signed in, the Library opens on Home (D-301).
      await tester.tap(find.text('Mine'));
      await settle(tester);
      await tester.tap(find.text('Omelette'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Shopping list'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping list'));
      await tester.pumpAndSettle();
      expect(find.text('You probably have'), atHome);
      await pressBack(tester);
      await pressBack(tester);
    }

    await sheetSays(findsNothing);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);
    expect(find.textContaining('You probably have'), findsNothing);
    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantry it checks'));
    await tester.pumpAndSettle();
    expect(find.text('Pantry for your meals'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, 'Apartment'));
    await tester.pumpAndSettle();
    expect(find.text('Your meals use Apartment'), findsOneWidget);
    expect(find.text('You probably have · 1'), findsOneWidget);
    await sheetSays(findsOneWidget);

    // Changed while Shopping is in the background (L-305).
    await w.pantry.pick(null, PantryChoice.mine);
    await tester.pumpAndSettle();
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('You probably have'), findsNothing);
  });

  testWidgets('offline, making one says so and keeps what was typed', (
    tester,
  ) async {
    await pumpSam(tester);
    server.offline = true;
    await menu(tester, 'New shared pantry');
    await tester.enterText(fieldLabelled('Name'), 'Apartment');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(find.textContaining("You're offline"), findsOneWidget);
    // The hint says Apartment too: read the field itself.
    final field = tester.widget<TextField>(fieldLabelled('Name'));
    expect(field.controller!.text, 'Apartment');
  });
}
