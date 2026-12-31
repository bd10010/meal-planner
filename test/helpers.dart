import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/app.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart'
    show useOwnFoods, usePrices;
import 'package:meal_planner/domain/recipes/ingredient_text.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/features/plan/plan_screen.dart'
    show PlanViewSwitch;
import 'package:meal_planner/features/shopping/shopping_tab_bar.dart';

/// An in-memory database. Its query streams close at once when nobody
/// listens, instead of on a timer, so widget tests don't end with "A Timer
/// is still pending".
AppDatabase testDatabase() => AppDatabase(
  DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true),
);

/// Pumps the real app on the owner's phone screen: 1080×2340 px at
/// devicePixelRatio 2.8125 = 384×832 dp, with a status bar and the 48 dp
/// 3-button navigation bar (L-012). Wallpaper colors off (L-006).
///
/// [overrides] replace more providers, e.g. `httpClientProvider` with a
/// `MockClient` for link imports. [starterItems]: the first start adds
/// the common single items, as on the phone (D-130); off, so each test
/// starts with only what it saves.
Future<AppDatabase> pumpApp(
  WidgetTester tester, {
  AppDatabase? db,
  List<Override> overrides = const [],
  bool starterItems = false,
}) async {
  const dpr = 2.8125;
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = dpr;
  const insets = FakeViewPadding(top: 24 * dpr, bottom: 48 * dpr);
  tester.view.padding = insets;
  tester.view.viewPadding = insets;
  addTearDown(tester.view.reset);

  final database = db ?? testDatabase();
  // The matcher keeps the owner's own foods globally (D-104).
  addTearDown(() => useOwnFoods(const []));
  // And what receipts say food costs (D-410).
  addTearDown(() => usePrices(const {}));
  addTearDown(() async {
    // When a test fails, flutter_test leaves the app mounted, still reading
    // the database. Closing it under the app then stalled `flutter test` for
    // minutes (L-021), so unmount the app first.
    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
  final docs = Directory.systemTemp.createTempSync('meal_planner_test_');
  addTearDown(() => docs.deleteSync(recursive: true));

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        documentsDirProvider.overrideWithValue(docs),
        starterItemsAtStartProvider.overrideWithValue(starterItems),
        ...overrides,
      ],
      child: const MealPlannerApp(dynamicColor: false),
    ),
  );
  await tester.pumpAndSettle();
  return database;
}

/// Saves a recipe straight through the repository.
Future<String> addRecipe(
  AppDatabase db,
  String title, {
  String ingredients = '',
  List<String> steps = const [],
  int servings = 4,
  int? minutes,
  int? leadMinutes,
  Set<String> tagIds = const {},
}) => RecipeRepository(db).saveRecipe(
  RecipeDraft(
    title: title,
    servings: servings,
    totalMinutes: minutes,
    leadTimeMinutes: leadMinutes,
    tagIds: tagIds,
    ingredients: ingredientDraftsFromText(ingredients, newId: newId),
    steps: [for (final s in steps) StepDraft(id: newId(), text: s)],
  ),
);

/// A starter tag's id, by name ("Breakfast").
Future<String> tagId(AppDatabase db, String name) async => (await (db.select(
  db.tags,
)..where((t) => t.name.equals(name))).getSingle()).id;

/// Opens the Library tab.
Future<void> openLibrary(WidgetTester tester) async {
  await tester.tap(navTab('Recipes'));
  await tester.pumpAndSettle();
}

/// Scrolls the page's main list until [finder] is built and on screen.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

/// The editor's ingredient box (D-104): the list's "Type or paste
/// several" opens it. Scrolls by [delta] to find the button (negative:
/// up).
Future<Finder> ingredientBox(WidgetTester tester, {double delta = 200}) async {
  final open = find.text('Type or paste several');
  await tester.scrollUntilVisible(
    open,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(open);
  await tester.pumpAndSettle();
  return fieldWithHint('One per line');
}

/// Text anywhere, including inside a `Text.rich` ("2 cups flour").
Finder richText(String text) => find.text(text, findRichText: true);

Finder navTab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// One half of the Plan tab's List | Month switch: icons, so found by the
/// name it says when held (D-450).
Finder planView(String name) => find.descendant(
  of: find.byType(PlanViewSwitch),
  matching: find.byTooltip(name),
);

/// The Plan tab's List | Month switch, on Month (D-101).
Future<void> openMonth(WidgetTester tester) async {
  await tester.tap(planView('Month'));
  await tester.pumpAndSettle();
}

/// Shopping → Pantry (D-321).
Future<void> openPantry(WidgetTester tester) async {
  await tester.tap(navTab('Shopping'));
  await tester.pumpAndSettle();
  await tester.tap(shoppingTab('Pantry'));
  await tester.pumpAndSettle();
}

/// Shopping → List (D-321), from wherever the app is.
Future<void> openShoppingList(WidgetTester tester) async {
  await tester.tap(navTab('Shopping'));
  await tester.pumpAndSettle();
  await tester.tap(shoppingTab('List'));
  await tester.pumpAndSettle();
}

/// List or Pantry, under the Shopping tab's title.
Finder shoppingTab(String label) => find
    .descendant(of: find.byType(ShoppingTabBar), matching: find.text(label))
    .hitTestable();

/// The visible tab's app bar title, not a tab's label under it. Tabs left
/// in the background stay in the tree (IndexedStack) but aren't
/// hit-testable.
Finder visibleTitle(String title) => find.byElementPredicate((e) {
  final w = e.widget;
  return w is Text &&
      w.data == title &&
      e.findAncestorWidgetOfExactType<AppBar>() != null &&
      e.findAncestorWidgetOfExactType<TabBar>() == null;
}, description: 'app bar title "$title"').hitTestable();

/// A text box by its hint.
Finder fieldWithHint(String hintStart) => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      (w.decoration?.hintText?.startsWith(hintStart) ?? false),
);

/// A text box by its label.
Finder fieldLabelled(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

/// Records what the app tells Android about handling back (L-014). Call
/// before [pumpApp].
List<bool> recordBackHandling(WidgetTester tester) {
  final reported = <bool>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
        reported.add(call.arguments as bool);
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
  // The app only reports this once it knows it's running.
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  return reported;
}

/// Presses Android's back button.
Future<void> pressBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Lets the sync service run: its half-second wait, then the server.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }
}
