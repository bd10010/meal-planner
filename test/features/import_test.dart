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

/// Pretends Android holds a shared text until the app asks for it.
void Function(String) fakeShares(WidgetTester tester) {
  String? waiting;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    ShareReceiver.channel,
    (call) async {
      if (call.method != 'takeSharedText') return null;
      final text = waiting;
      waiting = null;
      return text;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShareReceiver.channel,
      null,
    ),
  );
  return (text) => waiting = text;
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
    await scrollTo(tester, fieldWithHint('One per line'));
    expect(
      fieldText(tester, fieldWithHint('One per line')),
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

  testWidgets('sharing text without a link says so', (tester) async {
    final share = fakeShares(tester);
    await pumpApp(tester);
    share('2 cups flour');
    await sendShareWaiting(tester);
    expect(find.text('Share a link to a recipe page'), findsOneWidget);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}
