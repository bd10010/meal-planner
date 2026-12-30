import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/app.dart';
import 'package:meal_planner/app/share_receiver.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_file.dart';
import 'package:meal_planner/features/recipe_edit/recipe_editor_screen.dart';

import '../helpers.dart';

/// Android's side of the share channel: what `takeShared` hands over
/// next ([waiting]), and the files the app sent ([sent]).
class FakeAndroid {
  FakeAndroid(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ShareReceiver.channel, (call) async {
      switch (call.method) {
        case 'takeShared':
          final w = waiting;
          waiting = null;
          return w;
        case 'shareFile':
          final args = call.arguments as Map;
          sent.add((
            name: args['name'] as String,
            bytes: args['bytes'] as Uint8List,
            subject: args['subject'] as String?,
          ));
          return true;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ShareReceiver.channel, null),
    );
  }

  Map<String, Object?>? waiting;
  final sent = <({String name, Uint8List bytes, String? subject})>[];

  /// A tap on a `.mealplan` file in Messages, read by Android.
  void openFile(Uint8List bytes) => waiting = {'file': bytes};
}

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MealPlannerApp)));

/// A file as another phone writes it: Tacos, with a cover and a step
/// photo, a tag this phone has (Mexican) and one it doesn't (Street
/// food), and a side, Mexican rice.
Uint8List tacosFile() => writeRecipeFile(
  SentRecipe(
    draft: const RecipeDraft(
      title: 'Weeknight Tacos',
      coverPhoto: 'photos/1.jpg',
      servings: 2,
      ingredients: [
        IngredientDraft(
          id: 'i1',
          rawText: '1 lb ground beef',
          name: 'ground beef',
          quantity: 1,
          unit: 'lb',
        ),
      ],
      steps: [
        StepDraft(id: 's1', text: 'Brown the beef.', photo: 'photos/2.jpg'),
      ],
      sideCount: 1,
    ),
    sides: const [SentSide.recipe('Mexican rice')],
    tags: const [
      (name: 'Mexican', kind: TagKind.cuisine),
      (name: 'Street food', kind: TagKind.custom),
    ],
    photos: {
      'photos/1.jpg': Uint8List.fromList([1, 2, 3]),
      'photos/2.jpg': Uint8List.fromList([4, 5]),
    },
  ),
);

/// Photo files in the app's photos folder.
int photoCount(WidgetTester tester) {
  final root = container(tester).read(photoStoreProvider).root;
  final dir = Directory('${root.path}/photos');
  return dir.existsSync() ? dir.listSync().length : 0;
}

Future<void> openRecipe(WidgetTester tester, String title) async {
  await openLibrary(tester);
  await tester.tap(
    find.descendant(of: find.byType(GridView), matching: find.text(title)),
  );
  await tester.pumpAndSettle();
}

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

void main() {
  testWidgets('⋮ → Send shares the recipe as a .mealplan file', (tester) async {
    final android = FakeAndroid(tester);
    final db = await pumpApp(tester);
    await addRecipe(
      db,
      'Mac & Cheese',
      ingredients: '2 cups macaroni\n1 cup cheddar',
      steps: ['Boil the pasta.'],
    );
    await openRecipe(tester, 'Mac & Cheese');
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();

    final sent = android.sent.single;
    expect(sent.name, 'Mac & Cheese.mealplan');
    expect(sent.subject, 'Mac & Cheese');
    final back = readRecipeFile(sent.bytes);
    expect(back.draft.title, 'Mac & Cheese');
    expect(
      [for (final i in back.draft.ingredients) i.rawText],
      ['2 cups macaroni', '1 cup cheddar'],
    );
    expect(back.draft.steps.single.text, 'Boil the pasta.');
    // Still on the recipe page.
    expect(find.text('Boil the pasta.'), findsOneWidget);
  });

  testWidgets('a file opened from Messages lands on the editor, filled in; '
      'Save adds it', (tester) async {
    final android = FakeAndroid(tester);
    // The tap started the app.
    android.openFile(tacosFile());
    final db = testDatabase();
    final rice = await addRecipe(db, 'Mexican Rice');
    await pumpApp(tester, db: db);

    expect(find.text('New recipe'), findsOneWidget);
    expect(
      find.text(
        'Sent from Meal Planner. Check it over, then Save. Not added, as '
        "you don't have them: the tag Street food.",
      ),
      findsOneWidget,
    );
    final name = tester.widget<TextField>(fieldLabelled('Recipe name'));
    expect(name.controller!.text, 'Weeknight Tacos');
    // Nothing's saved yet.
    expect((await db.select(db.recipes).get()).map((r) => r.title), [
      'Mexican Rice',
    ]);
    expect(photoCount(tester), 2);

    // Its side is this phone's Mexican Rice, by name.
    await tester.scrollUntilVisible(
      find.text('Mexican Rice'),
      300,
      scrollable: find
          .descendant(
            of: find.byType(RecipeEditorScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Mexican Rice'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Weeknight Tacos'))).get()).single;
    expect(saved.title, 'Weeknight Tacos');
    expect(saved.servings, 2);
    expect(saved.coverPhoto, isNotNull);
    final detail = await RecipeRepository(db).loadRecipe(saved.id);
    expect(detail!.tags.map((t) => t.name), ['Mexican']);
    expect(detail.steps.single.body, 'Brown the beef.');
    expect(detail.steps.single.photo, isNotNull);
    expect(detail.goesWith.single.recipeId, rice);
    // The recipe page, in place of the editor (its steps are further down).
    expect(find.text('Weeknight Tacos'), findsOneWidget);
    expect(find.byTooltip('Show menu'), findsOneWidget);
    expect(find.text('New recipe'), findsNothing);
  });

  testWidgets('a file opened while the app runs; discarding it leaves '
      'nothing behind', (tester) async {
    final android = FakeAndroid(tester);
    final db = await pumpApp(tester);
    android.openFile(tacosFile());
    await sendShareWaiting(tester);
    expect(find.text('New recipe'), findsOneWidget);
    expect(photoCount(tester), 2);

    await pressBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(await db.select(db.recipes).get(), isEmpty);
    expect(photoCount(tester), 0);
  });

  testWidgets("a file that isn't a recipe says so; OK goes back", (
    tester,
  ) async {
    final android = FakeAndroid(tester);
    android.openFile(Uint8List.fromList('a zip of holiday photos'.codeUnits));
    await pumpApp(tester);
    expect(
      find.text("This file isn't a recipe from Meal Planner."),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets("a file Android couldn't read says why", (tester) async {
    final android = FakeAndroid(tester);
    android.waiting = {'fileError': 'This file is too big to be a recipe.'};
    await pumpApp(tester);
    expect(find.text('This file is too big to be a recipe.'), findsOneWidget);
  });
}
