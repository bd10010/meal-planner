import 'dart:io';

import 'package:drift/drift.dart';
import 'package:meal_planner/data/photos/photo_store.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/sharing/recipe_files.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';

import 'fake_sync_server.dart';
import 'helpers.dart' show testDatabase;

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
    social = SocialRepository(db, backend, sync);
    pantry = PantryRepository(db);
    pantries = SharedPantryRepository(db, backend, sync, pantry);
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
  late final SocialRepository social;
  late final PantryRepository pantry;
  late final SharedPantryRepository pantries;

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

  /// A dinner of [recipeId] on the shared plan [plan].
  Future<String> sharedDish(String plan, Day day, String recipeId) =>
      shared.addDish(
        planId: plan,
        day: day,
        slot: MealSlot.dinner,
        recipeId: recipeId,
      );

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

/// Ben makes the pantry "Apartment"; Sam joins with its code, unless
/// [samJoins] is false.
Future<String> apartment(
  FakeSyncServer server,
  Phone ben,
  Phone sam, {
  bool samJoins = true,
  bool bringMine = false,
}) async {
  final id = await ben.pantries.create(name: 'Apartment', bringMine: bringMine);
  await ben.sync.syncNow();
  if (samJoins) await sam.pantries.join(pantryCode(server, id));
  return id;
}

String pantryCode(FakeSyncServer server, String id) =>
    server.row('shared_pantries', id)!['invite_code']! as String;

/// Sat 9 Jan 2027, Game night's day.
final sat9 = Day(2027, 1, 9);

/// Ben makes "Game night" on [sat9]; Sam joins with its code (typed with
/// a dash), unless [samJoins] is false.
Future<String> gameNight(
  FakeSyncServer server,
  Phone ben,
  Phone sam, {
  bool samJoins = true,
}) async {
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
