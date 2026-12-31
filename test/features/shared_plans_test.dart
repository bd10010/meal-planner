import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/features/plan/shared/shared_format.dart';
import 'package:meal_planner/features/plan/shared/shared_view.dart';

import '../fake_account_backend.dart';
import '../fake_sync_server.dart';
import '../helpers.dart';
import '../sync_phone.dart';

/// The Shared tab and the shared parts of Mine (5c-1, PLAN_5c1), through
/// the real app: the phone is Sam's; Ben is another phone on the same
/// fake server.
void main() {
  // Sam's phone and Ben's, side by side.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Thursday 7 January 2027, noon: Game night is on Saturday the 9th.
  final clock = clockProvider.overrideWithValue(() => DateTime(2027, 1, 7, 12));

  late FakeSyncServer server;
  late Phone ben;

  /// Pumps Sam's phone with a shopping period from Thu 7 to Wed 13 Jan.
  /// [signedIn]: Sam is signed in already. [joined]: Ben's Game night
  /// (with his Chili for dinner on the 9th) exists, and Sam is in it.
  Future<({AppDatabase db, String plan, String dish})> pumpSam(
    WidgetTester tester, {
    bool signedIn = true,
    bool joined = false,
    bool period = true,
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
    var plan = '', dish = '';
    if (joined) {
      plan = await ben.shared.create(
        name: 'Game night',
        start: sat9,
        end: sat9,
      );
      final chili = await ben.recipe('Chili', lines: ['1 lb beef']);
      dish = await ben.sharedDish(plan, sat9, chili);
      await ben.sync.syncNow();
      final code = server.row('shared_plans', plan)!['invite_code']!;
      await server.as('user-sam').rpc('join_shared_plan', {'p_code': code});
    }

    final db = testDatabase();
    if (period) {
      await PeriodRepository(
        db,
        PlanRepository(db),
      ).addPeriod(Day(2027, 1, 7), Day(2027, 1, 13));
    }
    if (signedIn) await AccountRepository(db, account).signIn();
    await pumpApp(
      tester,
      db: db,
      overrides: [
        clock,
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as('user-sam')),
      ],
    );
    await settle(tester);
    return (db: db, plan: plan, dish: dish);
  }

  Future<void> openShared(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(Tab, 'Shared'));
    await tester.pumpAndSettle();
  }

  Future<PlannedMeal> mealIn(AppDatabase db, String id) =>
      (db.select(db.plannedMeals)..where((m) => m.id.equals(id))).getSingle();

  testWidgets('signed out, Shared says what it is and signs in right there; '
      'then New shared plan makes one and shows it, with Invite', (
    tester,
  ) async {
    await pumpSam(tester, signedIn: false);
    expect(find.text('Plan meals'), findsOneWidget);
    await openShared(tester);
    expect(find.text('Plan together'), findsOneWidget);
    // Generating doesn't fill shared plans (D-281).
    expect(find.text('Plan meals'), findsNothing);

    await tester.tap(find.text('Continue with Google'));
    await settle(tester);
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Join with a code'), findsOneWidget);

    await tester.tap(find.text('New shared plan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      'Game night',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();
    expect(find.text('Made Game night'), findsOneWidget);
    await settle(tester);

    expect(find.text('Game night'), findsOneWidget);
    expect(find.text('Thu 7 – Wed 13 Jan'), findsOneWidget);
    expect(find.text('Just you so far'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Invite'), findsOneWidget);
    // No help card above the days (D-425).
    expect(find.text('Nothing planned yet'), findsNothing);
    expect(find.byTooltip("Add today's dinner"), findsOneWidget);
    expect(server.rows('shared_plans').single['name'], 'Game night');
  });

  testWidgets('Join with a code shows Ben\'s plan; the dish sheet claims it '
      'onto your list, and tapping Ben off drops a serving', (tester) async {
    final w = await pumpSam(tester);
    final plan = await ben.shared.create(
      name: 'Game night',
      start: sat9,
      end: sat9,
    );
    final chili = await ben.recipe('Chili', lines: ['1 lb beef']);
    final dish = await ben.sharedDish(plan, sat9, chili);
    await ben.sync.syncNow();
    final code = server.row('shared_plans', plan)!['invite_code']! as String;

    await openShared(tester);
    await tester.tap(find.text('Join with a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), code.toLowerCase());
    await tester.pump();
    expect(find.text(codeText(code)), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await settle(tester);

    expect(find.text('Game night'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(SharedPlanBar),
        matching: find.text('Sat 9 Jan'),
      ),
      findsOneWidget,
    );
    expect(find.text('You and Ben'), findsOneWidget);
    expect(find.textContaining("Ben's plan"), findsOneWidget);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('For 2 · Needs a cook'), findsOneWidget);

    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    expect(find.text("Nobody's making it yet"), findsOneWidget);
    Finder servings() => find.descendant(
      of: find.ancestor(
        of: find.text('Servings to cook'),
        matching: find.byType(Row),
      ),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(servings().last).data, '2');

    await tester.tap(find.text("I'll make it"));
    await tester.pumpAndSettle();
    expect(find.text("You're making it · on your list"), findsOneWidget);
    expect((await mealIn(w.db, dish)).claimedBy, 'p-sam');
    // A watch stream's first value never comes under the test's fake
    // clock (L-286): read it in real time.
    final list = (await tester.runAsync(
      () => ShoppingRepository(w.db).watchSources(PlanPeriod(sat9, sat9)).first,
    ))!;
    expect([for (final s in list) s.name], ['1 lb beef']);

    await tester.tap(find.widgetWithText(FilterChip, 'Ben'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(servings().last).data, '1');

    await pressBack(tester);
    expect(find.text("For 1 · You're making it"), findsOneWidget);
    await settle(tester);
    await ben.sync.syncNow();
    expect((await ben.meal(dish))!.claimedBy, 'p-sam');
    expect((await ben.meal(dish))!.people, 1);
  });

  testWidgets('with no shopping period, "I\'ll make it" puts the food on '
      'Shopping under the plan\'s name, and makes no period; a period made '
      'later has it, ticks kept (D-283)', (tester) async {
    final w = await pumpSam(tester, joined: true, period: false);
    final shopping = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Shopping'),
    );
    await tester.tap(shopping);
    await tester.pumpAndSettle();
    expect(find.text('No shopping period yet'), findsOneWidget);

    await tester.runAsync(
      () => (w.db.update(w.db.plannedMeals)..where((m) => m.id.equals(w.dish)))
          .write(const PlannedMealsCompanion(claimedBy: Value('p-sam'))),
    );
    await settle(tester);
    expect(find.text('Game night'), findsOneWidget);
    expect(
      find.text('For Sat 9 · no shopping period yet · 1 to buy'),
      findsOneWidget,
    );
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.tap(find.byType(Checkbox).first);
    await settle(tester);
    expect(find.textContaining('all ticked'), findsOneWidget);

    final periods = PeriodRepository(w.db, PlanRepository(w.db));
    expect(await tester.runAsync(periods.periods), isEmpty);
    await tester.runAsync(
      () => periods.addPeriod(Day(2027, 1, 7), Day(2027, 1, 13)),
    );
    await settle(tester);
    expect(find.text('Game night'), findsNothing);
    expect(find.text('Thu 7 – Wed 13'), findsOneWidget);
    expect(find.textContaining('all ticked'), findsOneWidget);
  });

  testWidgets('Mine shows the shared dish with its badge and plan; "Not '
      'eating it" takes it off Mine, with Undo; its recipe page is Ben\'s, '
      'with Save to my recipes', (tester) async {
    final w = await pumpSam(tester, joined: true);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Game night · for 2 · Needs a cook'), findsOneWidget);
    expect(find.byIcon(Icons.group), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Meal options'));
    await tester.pumpAndSettle();
    expect(find.text('Delete for everyone'), findsNothing);
    await tester.ensureVisible(find.text('Not eating it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not eating it'));
    await tester.pumpAndSettle();
    expect(find.text("You're not eating Chili"), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);

    await openShared(tester);
    await tester.tap(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text("Ben's recipe"), findsOneWidget);
    expect(find.text('Add to plan'), findsNothing);
    await tester.tap(find.text('Save to my recipes'));
    await tester.pumpAndSettle();
    expect(find.text('Saved to your recipes'), findsOneWidget);
    final mine = await (w.db.select(
      w.db.recipes,
    )..where((r) => r.ownerId.equals('p-sam'))).get();
    expect([for (final r in mine) r.title], ['Chili']);
  });

  testWidgets('on Shared, a selection claims dishes at once, or deletes them '
      'for everyone, with Undo', (tester) async {
    final w = await pumpSam(tester, joined: true);
    await openShared(tester);
    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byTooltip("I'll make these"));
    await tester.pumpAndSettle();
    expect(
      find.text("You're making 1 dish: it's on your list"),
      findsOneWidget,
    );
    expect((await mealIn(w.db, w.dish)).claimedBy, 'p-sam');

    await tester.longPress(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete for everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted 1 dish for everyone'), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);
  });

  testWidgets('Share these days… brings your meals onto a new shared plan, '
      'unclaimed; they stay on Mine with the badge', (tester) async {
    final w = await pumpSam(tester);
    final soup = await addRecipe(w.db, 'Soup', ingredients: '1 onion');
    await PlanRepository(w.db).addMeal(
      day: Day(2027, 1, 8),
      slot: MealSlot.dinner,
      recipeId: soup,
      servings: 1,
      people: 1,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Period options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share these days…'));
    await tester.pumpAndSettle();
    expect(find.text('Bring my 1 meal'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await settle(tester);

    expect(find.text('Thu 7 – Wed 13 Jan'), findsOneWidget);
    expect(find.text('Soup'), findsOneWidget);
    expect(find.text('For 1 · Needs a cook'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'My plan'));
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsOneWidget);
    expect(find.byIcon(Icons.group), findsOneWidget);
    expect(server.rows('planned_meals'), hasLength(1));
  });

  testWidgets('Shared → Month dots the shared days; the picked day lists its '
      'dishes with their plan', (tester) async {
    await pumpSam(tester, joined: true);
    await openShared(tester);
    await openMonth(tester);
    expect(find.text('January 2027'), findsOneWidget);
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Game night · for 2 · Needs a cook'), findsOneWidget);
  });

  testWidgets('Shared has "Today" too (D-465): in Month, and in List to the '
      'plan that has today', (tester) async {
    await pumpSam(tester, joined: true);
    await openShared(tester);
    final button = find.widgetWithText(TextButton, 'Today');
    // Game night is on the 9th, and no plan has today (the 7th).
    expect(find.text('Game night'), findsOneWidget);
    expect(button, findsNothing);

    await openMonth(tester);
    expect(button, findsNothing);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('Today · Thu 7 Jan'), findsOneWidget);
    expect(button, findsNothing);
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);

    // A plan from the 6th to the 12th is now the one shown first.
    await tester.tap(planView('List'));
    await tester.pumpAndSettle();
    final app = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    await app
        .read(sharedPlanRepositoryProvider)!
        .create(
          name: 'Ski trip',
          start: Day(2027, 1, 6),
          end: Day(2027, 1, 12),
        );
    await settle(tester);
    expect(find.text('Ski trip'), findsOneWidget);
    expect(button, findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.text('Today · Thu 7 Jan'), findsNothing);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Today · Thu 7 Jan'), findsOneWidget);
    expect(button, findsNothing);

    await tester.tap(find.byTooltip('Next shared plan'));
    await tester.pumpAndSettle();
    expect(find.text('Game night'), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Ski trip'), findsOneWidget);
  });

  testWidgets('People: who\'s in it and who owns it; Leave plan keeps a copy '
      'of what you were eating on Mine', (tester) async {
    final w = await pumpSam(tester, joined: true);
    await openShared(tester);
    await tester.tap(find.text('You and Ben'));
    await tester.pumpAndSettle();
    expect(find.text('Ben Ito'), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Sam Lee'), findsOneWidget);
    expect(find.text('Delete plan'), findsNothing);
    await tester.tap(find.text('Leave plan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Left Game night'), findsOneWidget);
    await settle(tester);
    expect(find.text('Plan together'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'My plan'));
    await tester.pumpAndSettle();
    expect(find.text('Chili'), findsOneWidget);
    expect(find.byIcon(Icons.group), findsNothing);
    final live = await (w.db.select(
      w.db.plannedMeals,
    )..where((m) => m.deletedAt.isNull())).get();
    expect(live.single.sharedPlanId, isNull);
  });

  /// Sam's own plan for Fri 8, made on another phone; [others] join.
  Future<String> samsPlan({
    required String name,
    List<String> others = const [],
  }) async {
    final plan = 'plan-$name';
    final backend = server.as('user-sam');
    final row =
        await backend.rpc('create_shared_plan', {
              'p_id': plan,
              'p_name': name,
              'p_start_day': '2027-01-08',
              'p_end_day': '2027-01-08',
            })
            as Map;
    for (final user in others) {
      await server.as(user).rpc('join_shared_plan', {
        'p_code': row['invite_code'],
      });
    }
    return plan;
  }

  /// Opens the list of plans from the bar, then [name]'s ⋮.
  Future<void> rowMenu(WidgetTester tester, String shown, String name) async {
    await tester.tap(
      find.descendant(
        of: find.byType(SharedPlanBar),
        matching: find.text(shown),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Shared plans'), findsOneWidget);
    await tester.tap(find.byTooltip('Options for $name'));
    await tester.pumpAndSettle();
  }

  testWidgets('the list of plans has a ⋮ on each: the options of that plan, '
      'also when another is shown (D-435)', (tester) async {
    await pumpSam(tester, joined: true);
    await samsPlan(name: 'Brunch');
    await openShared(tester);
    await settle(tester);
    // Brunch, on Fri 8, comes first.
    expect(find.text('Just you so far'), findsOneWidget);

    // Your own, alone in it: nobody to hand it to.
    await rowMenu(tester, 'Brunch', 'Brunch');
    for (final text in [
      'Invite people',
      'People',
      'Pantry for this plan',
      'Change name and dates',
      'Delete plan',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Leave plan'), findsNothing);
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Shared plans'), findsNothing);
    expect(find.text('Sam Lee'), findsOneWidget);
    expect(find.text('Leave plan'), findsNothing);
    expect(find.text('Delete plan'), findsOneWidget);
    await pressBack(tester);

    // Ben's, not the one shown: left, and Brunch stays put.
    await rowMenu(tester, 'Brunch', 'Game night');
    expect(find.text('Change name and dates'), findsNothing);
    expect(find.text('Delete plan'), findsNothing);
    await tester.tap(find.text('Leave plan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Left Game night'), findsOneWidget);
    expect(find.text('Shared plans'), findsNothing);
    expect(find.text('Brunch'), findsOneWidget);
    expect(server.rows('shared_plans'), hasLength(2));
  });

  testWidgets('the owner leaves: with one other person it asks, and they own '
      'it (D-435)', (tester) async {
    await pumpSam(tester);
    final plan = await samsPlan(name: 'Brunch', others: ['user-ben']);
    await openShared(tester);
    await settle(tester);

    Future<void> leave() async {
      await tester.tap(find.byTooltip('Shared plan options'));
      await tester.pumpAndSettle();
      expect(find.text('Delete plan'), findsOneWidget);
      await tester.tap(find.text('Leave plan'));
      await tester.pumpAndSettle();
      expect(find.text('Leave Brunch?'), findsOneWidget);
      expect(find.textContaining('Ben will own it.'), findsOneWidget);
    }

    await leave();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-sam');
    expect(find.text('Brunch'), findsOneWidget);

    await leave();
    await tester.tap(find.widgetWithText(TextButton, 'Leave'));
    await settle(tester);
    expect(find.text('Left Brunch. Ben owns it now.'), findsOneWidget);
    expect(find.text('Plan together'), findsOneWidget);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-ben');
    expect(server.row('shared_plans', plan)!['deleted_at'], isNull);
  });

  testWidgets('the owner leaves a plan with more people: "Who takes over?", '
      'also from People (D-435)', (tester) async {
    await pumpSam(tester);
    server.addProfile('p-alex', 'user-alex', 'Alex Kim');
    final plan = await samsPlan(
      name: 'Brunch',
      others: ['user-ben', 'user-alex'],
    );
    await openShared(tester);
    await settle(tester);

    await tester.tap(find.text('You, Alex and Ben'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave plan'));
    await tester.pumpAndSettle();
    expect(find.text('Who takes over?'), findsOneWidget);
    expect(find.text('Sam Lee'), findsNothing);
    // Closed without a pick: nothing happened.
    await pressBack(tester);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-sam');

    await rowMenu(tester, 'Brunch', 'Brunch');
    await tester.tap(find.text('Leave plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alex Kim'));
    await settle(tester);
    expect(find.text('Left Brunch. Alex owns it now.'), findsOneWidget);
    expect(find.text('Plan together'), findsOneWidget);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-alex');
  });
}
