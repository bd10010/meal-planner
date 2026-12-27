import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/photos/photo_store.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/sharing/recipe_files.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

import '../fake_sync_server.dart';
import '../helpers.dart' show testDatabase;

/// One phone, signed in: its database, repositories and sync service,
/// talking to the shared fake server.
class Phone {
  Phone(this.server, {required this.profileId, required this.userId})
    : db = testDatabase(),
      docs = Directory.systemTemp.createTempSync('meal_planner_sync_') {
    recipes = RecipeRepository(db);
    files = RecipeFiles(db, recipes, PhotoStore(docs));
    plans = PlanRepository(db);
    backend = server.as(userId);
    sync = SyncService(db, backend, recipes, files);
    shared = SharedPlanRepository(db, backend, sync);
  }

  final FakeSyncServer server;
  final String profileId;
  final String userId;
  final AppDatabase db;
  final Directory docs;
  late final RecipeRepository recipes;
  late final RecipeFiles files;
  late final PlanRepository plans;
  late final FakeSyncBackend backend;
  late final SyncService sync;
  late final SharedPlanRepository shared;

  /// Signs in as [name]: the phone's profile takes the account's id, and
  /// the server has it (what `AccountRepository.link` does).
  Future<void> signIn(String name) async {
    await db.customUpdate(
      'UPDATE profiles SET id = ?, user_id = ?, display_name = ? '
      'WHERE is_me = 1',
      variables: [Variable(profileId), Variable(userId), Variable(name)],
      updates: {db.profiles},
    );
    server.addProfile(profileId, userId, name);
  }

  Future<String> recipe(String title, {List<String> lines = const []}) =>
      recipes.saveRecipe(
        RecipeDraft(
          title: title,
          servings: 2,
          ingredients: [
            for (final l in lines)
              IngredientDraft(id: newId(), rawText: l, name: l),
          ],
        ),
      );

  /// A dish on shared plan [plan] (step 5 adds this to the repositories).
  Future<String> sharedDish(String plan, Day day, String recipeId) async {
    final id = await plans.addMeal(
      day: day,
      slot: MealSlot.dinner,
      recipeId: recipeId,
      servings: 1,
      people: 1,
    );
    await (db.update(db.plannedMeals)..where((m) => m.id.equals(id))).write(
      PlannedMealsCompanion(sharedPlanId: Value(plan)),
    );
    return id;
  }

  Future<PlannedMeal?> meal(String id) => (db.select(
    db.plannedMeals,
  )..where((m) => m.id.equals(id))).getSingleOrNull();

  Future<List<PlannedMeal>> liveMeals() =>
      (db.select(db.plannedMeals)..where((m) => m.deletedAt.isNull())).get();

  Future<SharedPlanRow?> plan(String id) => (db.select(
    db.sharedPlans,
  )..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<int> outboxCount() async =>
      (await db.select(db.syncOutbox).get()).length;

  Future<void> close() async {
    await sync.stop();
    await db.close();
    docs.deleteSync(recursive: true);
  }
}

final sat9 = Day(2027, 1, 9);

late FakeSyncServer server;
late Phone ben;
late Phone sam;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    await ben.signIn('Ben');
    await sam.signIn('Sam');
  });
  tearDown(() async {
    await ben.close();
    await sam.close();
  });

  /// Ben makes "Game night" on Sat 9 Jan; Sam joins with its code.
  Future<String> gameNight({bool samJoins = true}) async {
    final id = await ben.shared.create(
      name: 'Game night',
      start: sat9,
      end: sat9,
    );
    if (samJoins) {
      final code = server.row('shared_plans', id)!['invite_code']! as String;
      await sam.shared.join('${code.substring(0, 4)}-${code.substring(4)}');
    }
    return id;
  }

  test('create on one phone, join on the other: both have the plan, its '
      'members and each other\'s names', () async {
    final plan = await gameNight();
    expect((await ben.plan(plan))!.name, 'Game night');
    final onSam = (await sam.plan(plan))!;
    expect(
      (onSam.name, onSam.ownerId, onSam.startDay),
      ('Game night', 'p-ben', sat9),
    );
    await ben.sync.syncNow();
    for (final phone in [ben, sam]) {
      final members = await (phone.db.select(
        phone.db.planMembers,
      )..where((m) => m.planId.equals(plan) & m.deletedAt.isNull())).get();
      expect({for (final m in members) m.profileId}, {'p-ben', 'p-sam'});
    }
    final benOnSam = await (sam.db.select(
      sam.db.profiles,
    )..where((p) => p.id.equals('p-ben'))).getSingle();
    expect((benOnSam.displayName, benOnSam.isMe), ('Ben', false));
    expect(
      () => sam.shared.join('ZZZZ-ZZZZ'),
      throwsA(
        isA<SharedPlanException>().having(
          (e) => e.message,
          'message',
          'No plan has that code.',
        ),
      ),
    );
  });

  test('a dish from one phone shows on the other, with its recipe, and '
      'cooks for everyone eating', () async {
    final plan = await gameNight(samJoins: false);
    final tacos = await ben.recipe(
      'Tacos',
      lines: ['1 lb beef', '8 tortillas'],
    );
    final dish = await ben.sharedDish(plan, sat9, tacos);
    expect(await ben.outboxCount(), 2, reason: 'the dish and its recipe');
    await ben.sync.syncNow();
    expect(await ben.outboxCount(), 0);
    expect(server.row('planned_meals', dish)!['plan_id'], plan);
    expect(server.row('recipes', tacos)!['title'], 'Tacos');

    // Sam joins after the dish was added (and after an earlier sync, so
    // cursors alone would miss it).
    await sam.sync.syncNow();
    final code = server.row('shared_plans', plan)!['invite_code']! as String;
    await sam.shared.join(code);

    final onSam = (await sam.meal(dish))!;
    expect(
      (onSam.sharedPlanId, onSam.recipeId, onSam.day),
      (plan, tacos, sat9),
    );
    expect((onSam.people, onSam.servings), (2, 2), reason: 'Ben and Sam');
    final recipe = await sam.recipes.loadRecipe(tacos);
    expect(recipe!.recipe.title, 'Tacos');
    expect(recipe.recipe.ownerId, 'p-ben');
    expect(
      [for (final i in recipe.ingredientDrafts) i.rawText],
      ['1 lb beef', '8 tortillas'],
    );
    expect(await sam.outboxCount(), 0, reason: 'applied rows stay put');

    // Ben's phone hears Sam joined: 2 people there too.
    await ben.sync.syncNow();
    expect(((await ben.meal(dish))!.people), 2);

    // Ben renames the recipe: it reaches Sam.
    final draft = (await ben.recipes.loadRecipe(tacos))!.toDraft();
    await ben.recipes.saveRecipe(
      RecipeDraft(
        id: draft.id,
        title: 'Fish tacos',
        servings: draft.servings,
        ingredients: draft.ingredients,
      ),
    );
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect((await sam.recipes.loadRecipe(tacos))!.recipe.title, 'Fish tacos');
  });

  test('who\'s eating: Sam taps themselves off, and the servings drop on '
      'both phones', () async {
    final plan = await gameNight();
    final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect((await sam.meal(dish))!.servings, 2);

    await sam.db
        .into(sam.db.mealEaters)
        .insert(
          MealEatersCompanion.insert(
            id: Value(eaterId(dish, 'p-sam')),
            mealId: dish,
            profileId: 'p-sam',
            eating: const Value(false),
          ),
        );
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect(
      ((await ben.meal(dish))!.people, (await ben.meal(dish))!.servings),
      (1, 1),
    );
    expect(server.rows('meal_eaters').single['eating'], false);
  });

  test('the last change to reach the server wins, on both phones', () async {
    final plan = await gameNight();
    final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    await ben.sync.syncNow();
    await sam.sync.syncNow();

    await ben.plans.setNote(dish, 'Ben: mild');
    await sam.plans.setNote(dish, 'Sam: spicy');
    await ben.sync.syncNow();
    await sam.sync.syncNow(); // Sam's reaches the server last.
    await ben.sync.syncNow();
    expect((await ben.meal(dish))!.note, 'Sam: spicy');
    expect((await sam.meal(dish))!.note, 'Sam: spicy');
  });

  test('a row still waiting to go up isn\'t overwritten by a pull', () async {
    final plan = await gameNight();
    final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    await ben.sync.syncNow();
    await sam.sync.syncNow();

    await sam.plans.setNote(dish, 'Sam: bring chips');
    await ben.plans.setNote(dish, 'Ben: bring drinks');
    await ben.sync.syncNow();
    await sam.sync.pullOnly();
    expect((await sam.meal(dish))!.note, 'Sam: bring chips');
    expect(await sam.outboxCount(), 1);
    await sam.sync.syncNow();
    expect(server.row('planned_meals', dish)!['note'], 'Sam: bring chips');
  });

  test('the owner deletes the plan: its dishes go from every phone; Undo '
      'brings them back', () async {
    final plan = await gameNight();
    final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    final own = await sam.plans.addMeal(
      day: sat9,
      slot: MealSlot.lunch,
      title: 'Sandwich',
      servings: 1,
      people: 1,
    );
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect(await sam.meal(dish), isNotNull);

    expect(
      () => sam.shared.delete(plan),
      throwsA(isA<SharedPlanException>()),
      reason: 'only the owner',
    );
    await ben.shared.delete(plan);
    await sam.sync.syncNow();
    for (final phone in [ben, sam]) {
      expect((await phone.meal(dish))!.deletedAt, isNotNull);
      expect((await phone.plan(plan))!.deletedAt, isNotNull);
    }
    expect((await sam.meal(own))!.deletedAt, isNull, reason: 'Sam\'s own');
    expect(await sam.outboxCount(), 0, reason: 'nothing pushed back');
    expect(server.row('planned_meals', dish)!['deleted_at'], isNull);

    await ben.shared.restore(plan);
    await sam.sync.syncNow();
    for (final phone in [ben, sam]) {
      expect((await phone.meal(dish))!.deletedAt, isNull);
      expect((await phone.plan(plan))!.deletedAt, isNull);
    }
  });

  test('leaving keeps copies of the dishes you were eating; the plan and '
      'your claims go', () async {
    final plan = await gameNight();
    final chili = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    final pie = await ben.sharedDish(plan, sat9, await ben.recipe('Pie'));
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    // Sam makes the chili and won't eat the pie.
    await (sam.db.update(sam.db.plannedMeals)..where((m) => m.id.equals(chili)))
        .write(const PlannedMealsCompanion(claimedBy: Value('p-sam')));
    await sam.db
        .into(sam.db.mealEaters)
        .insert(
          MealEatersCompanion.insert(
            id: Value(eaterId(pie, 'p-sam')),
            mealId: pie,
            profileId: 'p-sam',
            eating: const Value(false),
          ),
        );
    await sam.plans.setPortion(chili, 1.5);
    await sam.sync.syncNow();
    expect(server.row('planned_meals', chili)!['claimed_by'], 'p-sam');

    expect(
      () => ben.shared.leave(plan),
      throwsA(isA<SharedPlanException>()),
      reason: 'the owner deletes instead',
    );
    await sam.shared.leave(plan);
    final left = await sam.liveMeals();
    expect(left, hasLength(1));
    final copy = left.single;
    expect(copy.id, isNot(chili));
    expect(
      (copy.recipeId, copy.sharedPlanId, copy.portion, copy.people, copy.day),
      ((await sam.meal(chili))!.recipeId, null, 1.5, 1, sat9),
    );
    expect(copy.servings, 2, reason: 'Sam\'s 1½ portions');
    expect((await sam.plan(plan))!.deletedAt, isNotNull);
    expect(await sam.outboxCount(), 0);

    // The server: Sam is out, the claim and Sam's tap-off are cleared.
    expect(server.row('planned_meals', chili)!['claimed_by'], isNull);
    expect(server.rows('meal_eaters').single['deleted_at'], isNotNull);
    await ben.sync.syncNow();
    final members = await (ben.db.select(
      ben.db.planMembers,
    )..where((m) => m.planId.equals(plan) & m.deletedAt.isNull())).get();
    expect([for (final m in members) m.profileId], ['p-ben']);
    expect((await ben.meal(chili))!.people, 1);

    // Later syncs on Sam's phone leave the copy alone.
    await sam.sync.syncNow();
    expect(await sam.liveMeals(), hasLength(1));
  });

  test('offline: changes wait in the outbox and go up once online', () async {
    final plan = await gameNight();
    final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    server.offline = true;
    await ben.sync.syncNow();
    expect(ben.sync.status, SyncStatus.offline);
    expect(await ben.outboxCount(), 2);
    server.offline = false;
    await ben.sync.syncNow();
    expect(ben.sync.status, SyncStatus.upToDate);
    expect(await ben.outboxCount(), 0);
    expect(server.row('planned_meals', dish), isNotNull);
  });

  test(
    'a push the server refuses is dropped, and the rest still go up',
    () async {
      final plan = await gameNight();
      // A dish on a plan Sam isn't in (Sam's phone thinks otherwise) is
      // refused; one on Game night goes up in the same push.
      await server.as('u-ben').rpc('create_shared_plan', {
        'p_id': 'other',
        'p_name': 'Ben alone',
        'p_start_day': '2027-01-10',
        'p_end_day': '2027-01-10',
      });
      await sam.db
          .into(sam.db.sharedPlans)
          .insert(
            SharedPlansCompanion.insert(
              id: const Value('other'),
              name: 'Ben alone',
              startDay: Day(2027, 1, 10),
              endDay: Day(2027, 1, 10),
              ownerId: 'p-ben',
              inviteCode: 'XXXXXXXX',
            ),
          );
      final refused = await sam.sharedDish(
        'other',
        Day(2027, 1, 10),
        await sam.recipe('Soup'),
      );
      final fine = await sam.sharedDish(plan, sat9, await sam.recipe('Bread'));
      await sam.sync.syncNow();
      expect(server.row('planned_meals', refused), isNull);
      expect(server.row('planned_meals', fine), isNotNull);
      expect(await sam.outboxCount(), 0);
      expect(sam.sync.status, SyncStatus.upToDate);
    },
  );

  test(
    'the outbox keeps an entry queued again while it was being sent',
    () async {
      final plan = await gameNight();
      final dish = await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
      final before = await ben.db.select(ben.db.syncOutbox).get();
      await ben.plans.setNote(dish, 'again');
      final after = {
        for (final o in await ben.db.select(ben.db.syncOutbox).get())
          o.rowId: o.version,
      };
      expect(
        after[dish],
        greaterThan(before.firstWhere((o) => o.rowId == dish).version),
      );
      // Removing the entry as first read leaves the newer one.
      await (ben.db.delete(
        ben.db.syncOutbox,
      )..where((o) => o.rowId.equals(dish) & o.version.equals(1))).go();
      expect(await ben.outboxCount(), 2);
    },
  );
}
