import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meal_planner/app/app.dart';
import 'package:meal_planner/app/share_receiver.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

import '../data/recipe_importer_test.dart' show htmlResponse, jpeg, recipePage;
import '../helpers.dart';

const chiliLink = 'https://site.example/chili';

/// A fake web: the chili page and its photo, or [status] for every page.
MockClient fakeWeb({int status = 200}) => MockClient(
  (req) async => req.url.path == '/photo.jpg'
      ? http.Response.bytes(jpeg, 200)
      : status == 200
      ? htmlResponse(recipePage())
      : htmlResponse('<title>Access Denied</title>', status: status),
);

/// Pretends the clipboard holds [text] (and records nothing else).
void fakeClipboard(WidgetTester tester, String text) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => call.method == 'Clipboard.getData' ? {'text': text} : null,
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
}

/// Pretends Android holds a shared text (and subject) until the app asks
/// for it.
void Function(String text, {String? subject}) fakeShares(WidgetTester tester) {
  Map<String, String?>? waiting;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    ShareReceiver.channel,
    (call) async {
      if (call.method != 'takeShared') return null;
      final shared = waiting;
      waiting = null;
      return shared;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShareReceiver.channel,
      null,
    ),
  );
  return (text, {subject}) => waiting = {'text': text, 'subject': subject};
}

/// A recipe as Chrome shares selected text: in quotes, with a link to the
/// highlighted passage.
const sharedCard = '''
"Weeknight Tacos
Servings 2 servings
Prep 10 minutes mins
Save Recipe
Ingredients
▢ 1 lb ground beef (\$4.00)
▢ 8 taco shells
Instructions
Brown the beef in a large pan over medium heat for about 8 minutes.
Spoon the beef into the warmed shells and top them as you like.
Cuisine Mexican"
https://tacos.example/weeknight-tacos/#:~:text=Weeknight%20Tacos
''';

/// Android telling the running app a share is waiting (onNewIntent).
Future<void> sendShareWaiting(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    ShareReceiver.channel.name,
    const StandardMethodCodec().encodeMethodCall(
      const MethodCall('shareWaiting'),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// Library → "+" → From a link → (link from the clipboard) → Get recipe.
Future<void> importThroughPlusSheet(WidgetTester tester) async {
  await openLibrary(tester);
  await tester.tap(find.byTooltip('Add a recipe'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'From a link'));
  await tester.pumpAndSettle();
  expect(find.text('Recipe link'), findsOneWidget);
  await tester.tap(find.text('Get recipe'));
  await tester.pumpAndSettle();
}

/// The files in the app's photo folder.
List<FileSystemEntity> photoFiles(WidgetTester tester) {
  final docs = ProviderScope.containerOf(
    tester.element(find.byType(MealPlannerApp)),
  ).read(documentsDirProvider);
  final dir = Directory('${docs.path}/photos');
  return dir.existsSync() ? dir.listSync() : [];
}

String fieldText(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

void main() {
  testWidgets('"From a link" takes the copied link and fills in the recipe '
      'for review; Save keeps it with its photo and tags', (tester) async {
    fakeClipboard(tester, 'Look at this: $chiliLink');
    final db = await pumpApp(
      tester,
      overrides: [httpClientProvider.overrideWithValue(fakeWeb())],
    );
    await openLibrary(tester);
    await tester.tap(find.byTooltip('Add a recipe'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'From a link'));
    await tester.pumpAndSettle();
    // The link from the clipboard is already filled in.
    expect(fieldText(tester, find.byType(TextField)), chiliLink);
    await tester.tap(find.text('Get recipe'));
    await tester.pumpAndSettle();

    // The editor, filled in, with where it came from.
    expect(find.text('New recipe'), findsOneWidget);
    expect(
      find.text('From site.example. Check it over, then Save.'),
      findsOneWidget,
    );
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Chili');
    expect(photoFiles(tester), hasLength(1));
    expect(
      fieldText(tester, await ingredientBox(tester)),
      contains('1 lb ground beef'),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // The recipe page.
    expect(find.text('Weeknight Chili'), findsWidgets);
    await scrollTo(tester, find.text('Simmer 30 minutes.'));

    final saved = await db.select(db.recipes).getSingle();
    expect(saved.sourceType, RecipeSource.url);
    expect(saved.sourceUrl, chiliLink);
    expect(saved.coverPhoto, isNotNull);
    final links = await db.select(db.recipeTags).get();
    final names = {
      for (final t in await db.select(db.tags).get()) t.id: t.name,
    };
    expect(links.map((l) => names[l.tagId]).toSet(), {'Mexican', 'Dinner'});
    expect(photoFiles(tester), hasLength(1));
  });

  testWidgets('back from an imported recipe asks first, and Discard '
      'deletes its photo', (tester) async {
    fakeClipboard(tester, chiliLink);
    final db = await pumpApp(
      tester,
      overrides: [httpClientProvider.overrideWithValue(fakeWeb())],
    );
    await importThroughPlusSheet(tester);
    expect(photoFiles(tester), hasLength(1));

    await pressBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(find.textContaining('From site.example'), findsNothing);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(photoFiles(tester), isEmpty);
    expect(await db.select(db.recipes).get(), isEmpty);
  });

  testWidgets('a site that refuses apps: the reason, then "Type it in '
      'instead" keeps the link', (tester) async {
    fakeClipboard(tester, chiliLink);
    await pumpApp(
      tester,
      overrides: [httpClientProvider.overrideWithValue(fakeWeb(status: 403))],
    );
    await importThroughPlusSheet(tester);

    expect(
      find.textContaining("site.example doesn't let apps read its pages"),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Type it in instead'));
    await tester.pumpAndSettle();

    expect(find.text('New recipe'), findsOneWidget);
    expect(fieldText(tester, fieldLabelled('Recipe name')), isEmpty);
    await scrollTo(tester, fieldLabelled('Source link'));
    expect(fieldText(tester, fieldLabelled('Source link')), chiliLink);

    // Nothing typed yet, so back just closes.
    await pressBack(tester);
    expect(find.text('Discard changes?'), findsNothing);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('a link shared from Chrome opens the import, whether the '
      'share starts the app or arrives while it runs', (tester) async {
    final share = fakeShares(tester);
    // Shared while the app was closed: Android starts it with the link.
    share('Weeknight Chili $chiliLink');
    await pumpApp(
      tester,
      overrides: [httpClientProvider.overrideWithValue(fakeWeb())],
    );
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Chili');

    await pressBack(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);

    // Shared while the app runs.
    share(chiliLink);
    await sendShareWaiting(tester);
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Chili');
  });

  testWidgets("a recipe's shared text opens the editor, sorted; Save keeps "
      'it with the link and the matching tag', (tester) async {
    final share = fakeShares(tester);
    final db = await pumpApp(tester);
    share(sharedCard);
    await sendShareWaiting(tester);

    expect(find.text('New recipe'), findsOneWidget);
    expect(
      find.text(
        "Filled in from the recipe's text on tacos.example. Check the "
        'ingredients and steps, then Save.',
      ),
      findsOneWidget,
    );
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Tacos');
    expect(
      fieldText(tester, await ingredientBox(tester)),
      '1 lb ground beef\n8 taco shells',
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = await db.select(db.recipes).getSingle();
    expect(saved.title, 'Weeknight Tacos');
    expect(saved.servings, 2);
    expect(saved.prepMinutes, 10);
    expect(saved.sourceType, RecipeSource.url);
    expect(saved.sourceUrl, 'https://tacos.example/weeknight-tacos/');
    expect(await db.select(db.recipeSteps).get(), hasLength(2));
    final links = await db.select(db.recipeTags).get();
    final names = {
      for (final t in await db.select(db.tags).get()) t.id: t.name,
    };
    expect(links.map((l) => names[l.tagId]).toSet(), {'Mexican'});
  });

  testWidgets('an import whose name is taken says so at once (D-027): '
      'first as an offer to be its version B (D-230)', (tester) async {
    final share = fakeShares(tester);
    final db = await pumpApp(tester);
    await addRecipe(db, 'weeknight tacos');
    share(sharedCard);
    await sendShareWaiting(tester);
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Tacos');
    expect(
      find.text('You already have weeknight tacos. Add this as its version B?'),
      findsOneWidget,
    );
    // Kept apart, it needs another name.
    await tester.tap(find.text('Keep separate'));
    await tester.pumpAndSettle();
    expect(
      find.text('You already have a recipe with this name'),
      findsOneWidget,
    );
  });

  testWidgets('"Paste a recipe" reads copied text; with nothing copied it '
      'says what to do', (tester) async {
    fakeClipboard(tester, '');
    await pumpApp(tester);
    Future<void> paste() async {
      await openLibrary(tester);
      await tester.tap(find.byTooltip('Add a recipe'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Paste a recipe'));
      await tester.pumpAndSettle();
    }

    await paste();
    expect(
      find.text(
        "Nothing's copied. Copy the recipe's text, or its link, first.",
      ),
      findsOneWidget,
    );
    expect(visibleTitle('Recipes'), findsOneWidget);

    fakeClipboard(tester, 'Pancakes');
    await paste();
    expect(
      find.text(
        "The copied text isn't a recipe. Copy its ingredients and steps, "
        'or its link.',
      ),
      findsOneWidget,
    );

    fakeClipboard(
      tester,
      'Pancakes\n2 eggs\n1 cup milk\n1 cup flour\n'
      'Whisk everything together and fry in a hot pan.',
    );
    await paste();
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Pancakes');
    expect(
      find.textContaining("Filled in from the recipe's text. Check"),
      findsOneWidget,
    );
  });

  testWidgets('text that is no recipe lands in Notes, and back asks before '
      'dropping it', (tester) async {
    final share = fakeShares(tester);
    final db = await pumpApp(tester);
    share("Grandma's stew\nAsk her about it\nSunday lunch");
    await sendShareWaiting(tester);

    expect(
      find.textContaining("Couldn't tell the ingredients"),
      findsOneWidget,
    );
    await scrollTo(tester, fieldLabelled('Notes'));
    expect(
      fieldText(tester, fieldLabelled('Notes')),
      "Grandma's stew\nAsk her about it\nSunday lunch",
    );
    await pressBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(await db.select(db.recipes).get(), isEmpty);
  });

  testWidgets('sharing one line without a link says what to share', (
    tester,
  ) async {
    final share = fakeShares(tester);
    await pumpApp(tester);
    share('2 cups flour');
    await sendShareWaiting(tester);
    expect(
      find.text("Share a recipe's link, or select its text first"),
      findsOneWidget,
    );
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}
