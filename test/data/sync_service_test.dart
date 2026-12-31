import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';
import '../sync_phone.dart' as phone show gameNight;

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

  Future<String> gameNight({bool samJoins = true}) =>
      phone.gameNight(server, ben, sam, samJoins: samJoins);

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

  test('the owner leaves by handing the plan over: their dishes stay as '
      'copies, the other one owns it (D-435)', () async {
    final plan = await gameNight();
    await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
    await ben.sync.syncNow();
    await sam.sync.syncNow();

    await ben.shared.leave(plan, newOwner: 'p-sam');
    expect((await ben.liveMeals()).single.sharedPlanId, isNull);
    expect((await ben.plan(plan))!.deletedAt, isNotNull);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-sam');
    expect(server.row('shared_plans', plan)!['deleted_at'], isNull);

    await sam.sync.syncNow();
    expect((await sam.plan(plan))!.ownerId, 'p-sam');
    expect([for (final p in await sam.shared.people(plan)) p.name], ['Sam']);
    expect((await sam.liveMeals()).single.sharedPlanId, plan);
  });

  test('leaving again after the plan was handed over but the leaving '
      "didn't get through", () async {
    final plan = await gameNight();
    // The first half reached the server; this phone still says Ben's.
    await server.as('u-ben').rpc('make_plan_owner', {
      'p_plan': plan,
      'p_profile': 'p-sam',
    });
    expect((await ben.plan(plan))!.ownerId, 'p-ben');
    await ben.shared.leave(plan, newOwner: 'p-sam');
    expect((await ben.plan(plan))!.deletedAt, isNotNull);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-sam');
  });

  test('handing over to someone who left meanwhile, or offline: says so, '
      'and the owner is still in it', () async {
    final plan = await gameNight();
    Future<void> refused(String message) => expectLater(
      ben.shared.leave(plan, newOwner: 'p-sam'),
      throwsA(
        isA<SharedPlanException>().having((e) => e.message, 'message', message),
      ),
    );
    server.offline = true;
    await refused(offlineMessage);
    server.offline = false;
    await server.as('u-sam').rpc('leave_shared_plan', {'p_plan': plan});
    await refused("They aren't on that plan any more.");
    expect((await ben.plan(plan))!.deletedAt, isNull);
    expect(server.row('shared_plans', plan)!['owner_id'], 'p-ben');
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

  test('a recipe\'s photo goes up once, to its owner\'s folder, and comes '
      'down to the other phone under its own name', () async {
    final plan = await gameNight();
    final bytes = List<int>.generate(64, (i) => i);
    final cover = ben.files.photos.saveBytes(bytes, '.jpg');
    final chili = await ben.recipes.saveRecipe(
      RecipeDraft(title: 'Chili', servings: 2, coverPhoto: cover),
    );
    await ben.sharedDish(plan, sat9, chili);
    await ben.sync.syncNow();

    final remote = 'u-ben/${cover.split('/').last}';
    expect(server.photos[remote], bytes);
    final data = server.row('recipes', chili)!['data']! as Map;
    expect((data['recipe']! as Map)['coverPhoto'], remote);

    await sam.sync.syncNow();
    final onSam = await (sam.db.select(
      sam.db.recipes,
    )..where((r) => r.id.equals(chili))).getSingle();
    expect(onSam.coverPhoto, cover);
    expect(sam.files.photos.file(cover).readAsBytesSync(), bytes);

    // A change to the recipe sends it again, but not the photo. (Making it
    // a favorite sends nothing: that's Ben's alone, D-302.)
    await ben.recipes.setFavorite(chili, true);
    expect(await ben.outboxCount(), 0);
    await (ben.db.update(ben.db.recipes)..where((r) => r.id.equals(chili)))
        .write(const RecipesCompanion(notes: Value('More beans')));
    expect(await ben.outboxCount(), 1);
    await ben.sync.syncNow();
    expect(server.photoUploads, [('u-ben', remote)]);
    await sam.sync.syncNow();
    expect(sam.files.photos.file(cover).readAsBytesSync(), bytes);
  });

  test('a photo goes only into your own folder; someone else\'s data '
      'can\'t name a file outside the photos folder', () async {
    await expectLater(
      sam.backend.uploadPhoto(
        'u-ben/x.jpg',
        Uint8List(1),
        contentType: 'image/jpeg',
      ),
      throwsA(isA<SyncRejected>()),
    );
    final plan = await gameNight();
    final chili = await ben.recipe('Chili');
    await ben.sharedDish(plan, sat9, chili);
    await ben.sync.syncNow();
    // A doctored row: its photo points up out of the folder.
    final row = server.row('recipes', chili)!;
    (row['data']! as Map)['recipe'] = <String, Object?>{
      ...((row['data']! as Map)['recipe']! as Map),
      'coverPhoto': r'u-ben/..\..\evil.jpg',
    };
    server.photos[r'u-ben/..\..\evil.jpg'] = Uint8List(1);
    await sam.sync.syncNow();
    final onSam = await (sam.db.select(
      sam.db.recipes,
    )..where((r) => r.id.equals(chili))).getSingle();
    expect(onSam.title, 'Chili');
    expect(onSam.coverPhoto, isNull);
    expect(
      sam.docs.parent.listSync().whereType<File>().map((f) => f.path),
      isNot(contains(endsWith('evil.jpg'))),
    );
    expect(sam.sync.status, SyncStatus.upToDate);
  });

  test('a recipe this phone can\'t read gets a stand-in: its dish still '
      'arrives, and the pull goes on', () async {
    final plan = await gameNight();
    final chili = await ben.recipe('Chili');
    final dish = await ben.sharedDish(plan, sat9, chili);
    await ben.sync.syncNow();
    server.row('recipes', chili)!['data'] = <String, Object?>{'format': 99};
    await sam.sync.syncNow();
    expect(sam.sync.status, SyncStatus.upToDate);
    expect((await sam.meal(dish))!.recipeId, chili);
  });
}
