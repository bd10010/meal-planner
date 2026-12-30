import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../domain/nutrition/estimate.dart';
import '../domain/nutrition/own_food.dart';
import '../domain/nutrition/receipt_prices.dart';
import '../domain/planner/planner.dart' show MealFormula;

import 'account/account_backend.dart';
import 'db/database.dart';
import 'import/recipe_importer.dart';
import 'photos/photo_store.dart';
import 'photos/remote_photos.dart';
import 'repositories/board_repository.dart';
import 'repositories/account_repository.dart';
import 'repositories/chosen_recipe_repository.dart';
import 'repositories/food_log_repository.dart';
import 'repositories/formula_repository.dart';
import 'repositories/leftover_repository.dart';
import 'repositories/meal_time_repository.dart';
import 'repositories/own_food_repository.dart';
import 'repositories/period_repository.dart';
import 'repositories/plan_repository.dart';
import 'repositories/pantry_repository.dart';
import 'repositories/price_repository.dart';
import 'repositories/receipt_repository.dart';
import 'repositories/recipe_repository.dart';
import 'repositories/shared_pantry_repository.dart';
import 'repositories/shared_plan_repository.dart';
import 'repositories/settings_repository.dart';
import 'repositories/shopping_repository.dart';
import 'repositories/social_repository.dart';
import 'repositories/tag_repository.dart';
import 'repositories/weight_repository.dart';
import 'sharing/recipe_files.dart';
import 'sync/sync_backend.dart';
import 'sync/sync_service.dart';

export 'account/account_backend.dart';
export 'db/database.dart';
export 'repositories/board_repository.dart';
export 'repositories/account_repository.dart';
export 'repositories/chosen_recipe_repository.dart';
export 'repositories/food_log_repository.dart';
export 'repositories/formula_repository.dart';
export 'repositories/leftover_repository.dart';
export 'repositories/meal_time_repository.dart';
export 'repositories/period_repository.dart';
export 'repositories/plan_repository.dart';
export 'repositories/pantry_repository.dart';
export 'repositories/price_repository.dart';
export 'repositories/receipt_repository.dart';
export 'repositories/recipe_repository.dart';
export 'repositories/settings_repository.dart';
export 'repositories/shared_pantry_repository.dart';
export 'repositories/shared_plan_repository.dart';
export 'repositories/shopping_repository.dart';
export 'repositories/social_repository.dart';
export 'repositories/weight_repository.dart';
export 'repositories/tag_repository.dart';
export 'sync/sync_backend.dart';
export 'sync/sync_service.dart';

/// The app's database. Tests override this with an in-memory one.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// The app's documents folder, resolved in `main()` before the app starts.
final documentsDirProvider = Provider<Directory>(
  (ref) => throw UnimplementedError('Overridden in main() and in tests'),
);

final photoStoreProvider = Provider<PhotoStore>(
  (ref) => PhotoStore(ref.watch(documentsDirProvider)),
);

/// For fetching recipe pages (1b). Tests override it with a `MockClient`.
final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final recipeImporterProvider = Provider<RecipeImporter>(
  (ref) => RecipeImporter(
    client: ref.watch(httpClientProvider),
    photos: ref.watch(photoStoreProvider),
  ),
);

final recipeRepositoryProvider = Provider<RecipeRepository>(
  (ref) => RecipeRepository(ref.watch(databaseProvider)),
);

final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => TagRepository(ref.watch(databaseProvider)),
);

/// Recipes sent and received as files (5a, D-275).
final recipeFilesProvider = Provider<RecipeFiles>(
  (ref) => RecipeFiles(
    ref.watch(databaseProvider),
    ref.watch(recipeRepositoryProvider),
    ref.watch(photoStoreProvider),
  ),
);

/// What time it is. Widget tests override it, so "today" is a known day.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final planRepositoryProvider = Provider<PlanRepository>(
  (ref) => PlanRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final periodRepositoryProvider = Provider<PeriodRepository>(
  (ref) => PeriodRepository(
    ref.watch(databaseProvider),
    ref.watch(planRepositoryProvider),
  ),
);

final shoppingRepositoryProvider = Provider<ShoppingRepository>(
  (ref) => ShoppingRepository(ref.watch(databaseProvider)),
);

/// Recipes to shop for without planning them (1d2, D-300).
final chosenRecipeRepositoryProvider = Provider<ChosenRecipeRepository>(
  (ref) => ChosenRecipeRepository(ref.watch(databaseProvider)),
);

final pantryRepositoryProvider = Provider<PantryRepository>(
  (ref) => PantryRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

/// Cooked dishes that are left over (3a, D-350).
final leftoverRepositoryProvider = Provider<LeftoverRepository>(
  (ref) => LeftoverRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

/// Scanned receipts (2b, D-067).
final receiptRepositoryProvider = Provider<ReceiptRepository>(
  (ref) => ReceiptRepository(
    ref.watch(databaseProvider),
    ref.watch(pantryRepositoryProvider),
    now: ref.watch(clockProvider),
  ),
);

/// Meal times and what reminders need (D-091).
final mealTimeRepositoryProvider = Provider<MealTimeRepository>(
  (ref) => MealTimeRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

/// The food log (3b, D-090).
final foodLogRepositoryProvider = Provider<FoodLogRepository>(
  (ref) => FoodLogRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

/// The owner's own ingredients (D-104).
final ownFoodRepositoryProvider = Provider<OwnFoodRepository>(
  (ref) => OwnFoodRepository(ref.watch(databaseProvider)),
);

/// What food costs now, from receipts (D-410).
final priceRepositoryProvider = Provider<PriceRepository>(
  (ref) => PriceRepository(
    ref.watch(databaseProvider),
    ref.watch(ownFoodRepositoryProvider),
    now: ref.watch(clockProvider),
  ),
);

/// The foods whose price isn't the built-in one, by the food table's id.
/// `app.dart` listens and makes every estimate use them.
final pricesNowProvider = StreamProvider<Map<String, PriceNow>>(
  (ref) => ref.watch(priceRepositoryProvider).watch(),
);

/// Whether the owner's prices go to everyone's average.
final sharePricesProvider = StreamProvider<bool>(
  (ref) => ref.watch(priceRepositoryProvider).watchSharing(),
);

/// Whether the app's first start adds the common single items to My
/// ingredients (D-130). Widget tests turn it off (`pumpApp`), so each one
/// starts with only what it saves.
final starterItemsAtStartProvider = Provider<bool>((ref) => true);

final ownFoodsProvider = StreamProvider<List<OwnFood>>(
  (ref) => ref.watch(ownFoodRepositoryProvider).watchAll(),
);

/// The own food each single item's one-line recipe stands for, by the
/// recipe's id (D-260).
final itemFoodsProvider = StreamProvider<Map<String, OwnFood>>(
  (ref) => ref.watch(ownFoodRepositoryProvider).watchItemFoods(),
);

/// Restaurant and store food with their recipes' ids, by place (D-180).
final boughtItemsProvider = StreamProvider<List<BoughtItem>>(
  (ref) => ref.watch(ownFoodRepositoryProvider).watchBought(),
);

/// The ingredient names in the owner's recipes, most used first: the
/// "+ Add ingredient" pop-up's suggestions (D-104).
final ingredientNamesProvider = FutureProvider.autoDispose<List<String>>(
  (ref) => ref.watch(recipeRepositoryProvider).ingredientNames(),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);

final weightRepositoryProvider = Provider<WeightRepository>(
  (ref) => WeightRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final tagsProvider = StreamProvider<List<Tag>>(
  (ref) => ref.watch(tagRepositoryProvider).watchTags(),
);

/// The library's search and filter chips.
final libraryFilterProvider =
    NotifierProvider<LibraryFilterNotifier, LibraryFilter>(
      LibraryFilterNotifier.new,
    );

class LibraryFilterNotifier extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => const LibraryFilter();

  void set(LibraryFilter filter) => state = filter;
  void clear() => state = const LibraryFilter();
}

final libraryProvider = StreamProvider<List<RecipeCard>>(
  (ref) => ref
      .watch(recipeRepositoryProvider)
      .watchLibrary(ref.watch(libraryFilterProvider)),
);

final recipeCountProvider = StreamProvider<int>(
  (ref) => ref.watch(recipeRepositoryProvider).watchCount(),
);

final recipeProvider = StreamProvider.autoDispose.family<RecipeDetail?, String>(
  (ref, id) => ref.watch(recipeRepositoryProvider).watchRecipe(id),
);

/// The versions of a recipe's dish, A first (D-230); empty when it has no
/// other version.
final recipeVersionsProvider = StreamProvider.autoDispose
    .family<List<RecipeVersion>, String>(
      (ref, id) => ref.watch(recipeRepositoryProvider).watchVersions(id),
    );

/// A version just saved from a recipe page's "Add a version" (D-230):
/// that page ([AddedVersion.from]) switches to it once the editor closes.
final addedVersionProvider =
    NotifierProvider<AddedVersionNotifier, AddedVersion?>(
      AddedVersionNotifier.new,
    );

typedef AddedVersion = ({String from, String id});

class AddedVersionNotifier extends Notifier<AddedVersion?> {
  @override
  AddedVersion? build() => null;

  void added(String from, String id) => state = (from: from, id: id);
}

/// What the "Goes with" sheet offers (D-115).
final sideChoicesProvider = StreamProvider.autoDispose<SideChoices>(
  (ref) => ref.watch(recipeRepositoryProvider).watchSideChoices(),
);

/// What a meal's "Drinks" can name (D-210): drink single items and
/// recipes tagged Drink.
final drinkChoicesProvider =
    StreamProvider.autoDispose<List<({String id, String title})>>(
      (ref) => ref.watch(recipeRepositoryProvider).watchDrinkChoices(),
    );

/// Meal formulas (D-105, D-415).
final formulaRepositoryProvider = Provider<FormulaRepository>(
  (ref) => FormulaRepository(
    ref.watch(databaseProvider),
    now: ref.watch(clockProvider),
  ),
);

final formulasProvider = StreamProvider.autoDispose<List<MealFormula>>(
  (ref) => ref.watch(formulaRepositoryProvider).watchAll(),
);

/// What a formula's parts can pick from, with their names (D-415).
final formulaChoicesProvider = StreamProvider.autoDispose<FormulaChoices>(
  (ref) => ref.watch(formulaRepositoryProvider).watchChoices(),
);

/// A recipe's nutrition and cost per serving, estimated from its
/// ingredients (1h, D-080, D-082): worked out when shown, never stored
/// (D-083). Null while the recipe loads, or when it's gone.
final recipeEstimateProvider = Provider.autoDispose
    .family<RecipeEstimate?, String>((ref, id) {
      final d = ref.watch(recipeProvider(id)).value;
      if (d == null) return null;
      return estimateRecipe(d.ingredientDrafts, d.recipe.servings);
    });

/// Signing in and the server (5b, D-271, D-272). `main()` puts in the real
/// one; tests and a failed start get [NoAccountBackend].
final accountBackendProvider = Provider<AccountBackend>(
  (ref) => const NoAccountBackend(),
);

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(
    ref.watch(databaseProvider),
    ref.watch(accountBackendProvider),
  ),
);

/// Who's signed in (null: nobody).
final accountUserProvider = StreamProvider<AccountUser?>(
  (ref) => ref.watch(accountRepositoryProvider).watchUser(),
);

/// The phone's own profile (`isMe`).
final meProfileProvider = StreamProvider<Profile>(
  (ref) => ref.watch(accountRepositoryProvider).watchMe(),
);

/// The server shared plans sync with (5c-1, D-271). `main()` puts in the
/// real one; tests a fake server, or nothing (every call offline).
final syncBackendProvider = Provider<SyncBackend>(
  (ref) => const NoSyncBackend(),
);

/// The sync service, running while someone is signed in and the phone's
/// profile is linked to that account (null otherwise). Nothing but the
/// repositories and the app's start-up use it.
final syncServiceProvider = Provider<SyncService?>((ref) {
  final user = ref.watch(accountUserProvider.select((u) => u.value?.id));
  final linked = ref.watch(meProfileProvider.select((p) => p.value?.userId));
  if (user == null || linked != user) return null;
  final sync = SyncService(
    ref.watch(databaseProvider),
    ref.watch(syncBackendProvider),
    ref.watch(recipeRepositoryProvider),
    ref.watch(recipeFilesProvider),
  )..start();
  ref.onDispose(() => unawaited(sync.stop()));
  return sync;
});

/// Shared plans: null while signed out.
final sharedPlanRepositoryProvider = Provider<SharedPlanRepository?>((ref) {
  final sync = ref.watch(syncServiceProvider);
  if (sync == null) return null;
  return SharedPlanRepository(
    ref.watch(databaseProvider),
    ref.watch(syncBackendProvider),
    sync,
  );
});

/// Making, joining and leaving shared pantries (5c-3): null while signed
/// out. What's in them is [pantryRepositoryProvider]'s.
final sharedPantryRepositoryProvider = Provider<SharedPantryRepository?>((ref) {
  final sync = ref.watch(syncServiceProvider);
  if (sync == null) return null;
  return SharedPantryRepository(
    ref.watch(databaseProvider),
    ref.watch(syncBackendProvider),
    sync,
    ref.watch(pantryRepositoryProvider),
  );
});

/// Friends and other people's recipes (5d): null while signed out.
final socialRepositoryProvider = Provider<SocialRepository?>((ref) {
  final sync = ref.watch(syncServiceProvider);
  if (sync == null) return null;
  return SocialRepository(
    ref.watch(databaseProvider),
    ref.watch(syncBackendProvider),
    sync,
    now: ref.watch(clockProvider),
  );
});

/// Discussion boards (5f): null while signed out.
final boardRepositoryProvider = Provider<BoardRepository?>((ref) {
  if (ref.watch(syncServiceProvider) == null) return null;
  final db = ref.watch(databaseProvider);
  return BoardRepository(
    ref.watch(syncBackendProvider),
    userId: () async => (await (db.select(
      db.profiles,
    )..where((p) => p.isMe.equals(true))).getSingleOrNull())?.userId,
  );
});

/// Other people's photos, for the tiles (5d).
final remotePhotosProvider = Provider<RemotePhotos>(
  (ref) => RemotePhotos(
    ref.watch(photoStoreProvider),
    ref.watch(syncBackendProvider),
  ),
);

/// What the people strip says about syncing.
final syncStatusProvider = StreamProvider<SyncStatus>((ref) {
  final sync = ref.watch(syncServiceProvider);
  return sync == null ? Stream.value(SyncStatus.idle) : sync.watchStatus();
});
