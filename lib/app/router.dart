import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/boards/boards_screen.dart';
import '../features/boards/board_post_screen.dart';
import '../features/boards/write_post_screen.dart';
import '../features/calendar/meal_times_screen.dart';
import '../features/import/import_screen.dart';
import '../features/import/photo_recipe_screen.dart';
import '../features/import/received_recipe_screen.dart';
import '../features/library/activity_screen.dart';
import '../features/library/for_you_screen.dart';
import '../features/library/library_screen.dart';
import '../features/library/people_screen.dart';
import '../features/library/person_screen.dart';
import '../features/library/post_screen.dart';
import '../features/more/more_screen.dart';
import '../features/plan/plan_result_screen.dart';
import '../features/plan/plan_screen.dart';
import '../features/plan/plan_settings_screen.dart';
import '../features/plan/plan_week.dart';
import '../features/receipts/receipt_screen.dart';
import '../features/recipe/cook_mode_screen.dart';
import '../features/recipe/recipe_screen.dart';
import '../features/recipe_edit/recipe_editor_screen.dart';
import '../features/shopping/shopping_tabs.dart';
import '../features/timers/timers_screen.dart';
import '../features/weight/weight_screen.dart';
import '../features/ingredients/bought_foods_screen.dart';
import '../features/ingredients/own_foods_screen.dart';
import '../importers/recipe_parser.dart';
import 'home_shell.dart';

/// The app's paths. The five tabs are in bottom-nav order.
abstract final class Paths {
  static const plan = '/plan';
  static const library = '/library';
  static const shopping = '/shopping';

  /// Discussion boards (5f), in the Pantry's old place (D-321).
  static const boards = '/boards';
  static const more = '/more';

  /// The proposed plan; push with the `NewPlan` as `extra`.
  static const planWeek = '/plan-week';

  /// The plan wizard; push with `PlanSettingsArgs` as `extra`.
  static const planSettings = '/plan-settings';

  /// Every timer (1f). Pushed from the timer bar, the More tab, a step's
  /// running timer and a timer's notification.
  static const timers = '/timers';

  /// The usual meal times and the reminders coming up (D-091).
  static const mealTimes = '/meal-times';

  /// Weight and graphs (3c, D-102), from More and a weigh-in reminder.
  static const weight = '/weight';

  /// More → My ingredients (D-104).
  static const ownFoods = '/my-ingredients';

  /// More → Restaurant & store food (D-180).
  static const boughtFoods = '/bought-food';

  /// More → Account: Continue with Google (5b, D-272).
  static const account = '/account';

  /// A scanned receipt's review (2b); push with the photos taken (a
  /// `List<String>` of file paths) as `extra`.
  static const receipt = '/receipt';

  static const newRecipe = '/recipe/new';

  /// A new recipe saved as another version of [of]'s dish (D-230).
  static String newVersion(String of) =>
      Uri(path: newRecipe, queryParameters: {'versionOf': of}).toString();

  /// [versionOf]: saved as another version of that recipe's dish (D-230).
  static String importRecipe(String url, {String? versionOf}) => Uri(
    path: '/recipe/import',
    queryParameters: {'url': url, 'versionOf': ?versionOf},
  ).toString();

  /// Push with the `ImportedRecipe` as `extra`.
  static const pasteRecipe = '/recipe/paste';

  /// Photos of a recipe to read (D-355); push with their paths as `extra`.
  static String photoRecipe({String? versionOf}) => Uri(
    path: '/recipe/photo',
    queryParameters: versionOf == null ? null : {'versionOf': versionOf},
  ).toString();

  /// A recipe file from another phone (D-275); push with a `ReceivedFile`
  /// as `extra`.
  static const receivedRecipe = '/recipe/received';
  static String pasteVersion(String of) =>
      Uri(path: pasteRecipe, queryParameters: {'versionOf': of}).toString();
  static String recipe(String id) => '/recipe/$id';

  /// Someone else's recipe, fetched first (5d).
  static String browse(String id) => '/browse/$id';

  /// The Library's bell: comments, likes, friend requests (5e).
  static const activity = '/activity';

  /// An "I made this" post with its comments (5e).
  static String post(String id) => '/post/$id';

  /// Home's rows in full: recipes for you, and people you may know (5e).
  static const forYou = '/for-you';
  static const peopleYouMayKnow = '/people-you-may-know';

  /// Someone's page with their recipes, by profile id (5d).
  static String person(String id) => '/person/$id';

  /// A post on a board with its replies (5f).
  static String boardPost(String id) => '/board-post/$id';
  static String editBoardPost(String id) => '/board-post/$id/edit';

  /// A new post; [recipe] goes with it.
  static String newBoardPost({String? recipe}) => Uri(
    path: '/board-post/new',
    queryParameters: recipe == null ? null : {'recipe': recipe},
  ).toString();
  static String editRecipe(String id) => '/recipe/$id/edit';
  static String cook(String id, {String? variantId, int? servings}) => Uri(
    path: '/recipe/$id/cook',
    queryParameters: {
      'variant': ?variantId,
      if (servings != null) 'servings': '$servings',
    },
  ).toString();
}

/// One router per app instance (see `MealPlannerApp`). Each tab is a branch
/// with its own navigator, so a tab keeps its pages when you switch away.
///
/// The recipe pages are top-level routes, so they open on the root
/// navigator: they cover the bottom tabs, and any tab (Library now, Plan
/// from 1c) can open them. Back pops them and returns to the tab.
GoRouter buildRouter() => GoRouter(
  initialLocation: Paths.plan,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => HomeShell(shell: shell),
      branches: [
        _branch(Paths.plan, const PlanScreen()),
        _branch(Paths.library, const LibraryScreen()),
        _branch(Paths.shopping, const ShoppingTabScreen()),
        _branch(Paths.boards, const BoardsScreen()),
        _branch(Paths.more, const MoreScreen()),
      ],
    ),
    GoRoute(
      path: Paths.planWeek,
      builder: (context, state) =>
          PlanResultScreen(plan: state.extra as NewPlan?),
    ),
    GoRoute(
      path: Paths.planSettings,
      builder: (context, state) =>
          PlanSettingsScreen(args: state.extra as PlanSettingsArgs?),
    ),
    GoRoute(
      path: Paths.timers,
      builder: (context, state) => const TimersScreen(),
    ),
    GoRoute(
      path: Paths.mealTimes,
      builder: (context, state) => const MealTimesScreen(),
    ),
    GoRoute(
      path: Paths.weight,
      builder: (context, state) => const WeightScreen(),
    ),
    GoRoute(
      path: Paths.ownFoods,
      builder: (context, state) => const OwnFoodsScreen(),
    ),
    GoRoute(
      path: Paths.boughtFoods,
      builder: (context, state) => const BoughtFoodsScreen(),
    ),
    GoRoute(
      path: Paths.account,
      builder: (context, state) => const AccountScreen(),
    ),
    GoRoute(
      path: Paths.receipt,
      builder: (context, state) =>
          ReceiptScreen(photos: state.extra as List<String>? ?? const []),
    ),
    GoRoute(
      path: '/browse/:id',
      builder: (context, state) =>
          BrowsedRecipeScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: Paths.activity,
      builder: (context, state) => const ActivityScreen(),
    ),
    GoRoute(
      path: '/post/:id',
      builder: (context, state) => PostScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: Paths.forYou,
      builder: (context, state) => const ForYouScreen(),
    ),
    GoRoute(
      path: Paths.peopleYouMayKnow,
      builder: (context, state) => const PeopleScreen(),
    ),
    GoRoute(
      path: '/person/:id',
      builder: (context, state) =>
          PersonScreen(id: state.pathParameters['id']!),
    ),
    // Before '/board-post/:id', or "new" would be taken for an id.
    GoRoute(
      path: '/board-post/new',
      builder: (context, state) =>
          WritePostScreen(recipeId: state.uri.queryParameters['recipe']),
    ),
    GoRoute(
      path: '/board-post/:id',
      builder: (context, state) =>
          BoardPostScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/board-post/:id/edit',
      builder: (context, state) =>
          WritePostScreen(postId: state.pathParameters['id']),
    ),
    // Before '/recipe/:id', or "new", "import" and "paste" would be taken
    // for ids.
    GoRoute(
      path: Paths.newRecipe,
      builder: (context, state) =>
          RecipeEditorScreen(versionOf: state.uri.queryParameters['versionOf']),
    ),
    GoRoute(
      path: '/recipe/import',
      builder: (context, state) => ImportScreen(
        url: state.uri.queryParameters['url'] ?? '',
        versionOf: state.uri.queryParameters['versionOf'],
      ),
    ),
    GoRoute(
      path: Paths.receivedRecipe,
      builder: (context, state) =>
          ReceivedRecipeScreen(file: state.extra as ReceivedFile?),
    ),
    GoRoute(
      path: Paths.pasteRecipe,
      builder: (context, state) => PastedRecipeScreen(
        recipe: state.extra as ImportedRecipe?,
        versionOf: state.uri.queryParameters['versionOf'],
      ),
    ),
    GoRoute(
      path: '/recipe/photo',
      builder: (context, state) => PhotoRecipeScreen(
        photos: state.extra as List<String>? ?? const [],
        versionOf: state.uri.queryParameters['versionOf'],
      ),
    ),
    GoRoute(
      path: '/recipe/:id',
      builder: (context, state) =>
          RecipeScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/recipe/:id/edit',
      builder: (context, state) =>
          RecipeEditorScreen(recipeId: state.pathParameters['id']),
    ),
    GoRoute(
      path: '/recipe/:id/cook',
      builder: (context, state) => CookModeScreen(
        id: state.pathParameters['id']!,
        variantId: state.uri.queryParameters['variant'],
        servings: int.tryParse(state.uri.queryParameters['servings'] ?? ''),
      ),
    ),
  ],
);

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (context, state) => screen)],
);
