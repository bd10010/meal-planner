import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/receipts/receipt_providers.dart';
import 'package:meal_planner/services/receipt_scanner.dart';
import 'package:meal_planner/services/receipt_text_log.dart';

import '../helpers.dart';
import 'import_test.dart' show fieldText;

const pancakes = [
  'Ingredients',
  '1 cup flour',
  '2 eggs',
  'Method',
  '1. Whisk it all together.',
  '2. Fry in a hot pan.',
];

/// Stands in for ML Kit: each scan "takes" a photo of [rows] (null: the
/// owner backed out).
class FakeRecipeScanner implements ReceiptScanner, ReceiptTextLog {
  FakeRecipeScanner(this.rows);

  List<String>? rows;
  Object? startError, readError;
  final kept = <List<OcrPage>>[];
  final discarded = <String>[];

  @override
  Future<List<String>?> scan({int? pages}) async {
    if (startError case final e?) throw e;
    return rows == null ? null : ['page.jpg'];
  }

  @override
  Future<OcrPage> read(String photo) async {
    if (readError case final e?) throw e;
    return OcrPage([
      for (final (i, r) in rows!.indexed)
        OcrLine(
          r,
          left: 20,
          top: 40.0 * i,
          right: 20 + r.length * 12,
          bottom: 40.0 * i + 24,
        ),
    ]);
  }

  @override
  Future<void> discard(List<String> photos) async => discarded.addAll(photos);

  @override
  Future<void> keep(List<OcrPage> pages, DateTime at) async => kept.add(pages);
}

List<Override> fakes(FakeRecipeScanner s) => [
  receiptScannerProvider.overrideWithValue(s),
  recipeTextLogProvider.overrideWithValue(s),
];

Future<void> fromPhoto(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Add a recipe'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, 'From a photo'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('"From a photo" fills in the editor; Save keeps it as a photo '
      'recipe, and the photo is deleted (D-355)', (tester) async {
    final scanner = FakeRecipeScanner(pancakes);
    final db = await pumpApp(tester, overrides: fakes(scanner));
    await openLibrary(tester);
    await fromPhoto(tester);

    expect(
      find.text(
        'Filled in from the photo. Check the amounts and the steps against '
        'it, then Save.',
      ),
      findsOneWidget,
    );
    await tester.enterText(fieldLabelled('Recipe name'), 'Pancakes');
    expect(
      fieldText(tester, await ingredientBox(tester)),
      '1 cup flour\n2 eggs',
    );
    expect(scanner.discarded, ['page.jpg']);
    expect(scanner.kept, hasLength(1));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final row = await db.select(db.recipes).getSingle();
    expect((row.title, row.sourceType), ('Pancakes', RecipeSource.photo));
    expect(row.sourceUrl, isNull);
  });

  testWidgets('amounts that were hard to read are named, three at most '
      '(D-356)', (tester) async {
    final scanner = FakeRecipeScanner([...pancakes]..insert(2, '4 tsp salt'));
    await pumpApp(tester, overrides: fakes(scanner));
    await openLibrary(tester);
    await fromPhoto(tester);
    expect(
      find.textContaining('These were hard to read: “4 tsp salt”.'),
      findsOneWidget,
    );
    await pressBack(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    scanner.rows = [
      'Ingredients',
      for (final f in ['salt', 'cumin', 'thyme', 'sage']) '4 tsp $f',
      ...pancakes.skip(3),
    ];
    await fromPhoto(tester);
    expect(
      find.textContaining(
        '“4 tsp salt”, “4 tsp cumin”, “4 tsp thyme” and more.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('backing out of the scanner does nothing; one that cannot '
      'start says so', (tester) async {
    final scanner = FakeRecipeScanner(null);
    await pumpApp(tester, overrides: fakes(scanner));
    await openLibrary(tester);
    await fromPhoto(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    scanner.startError = PlatformException(code: 'x', message: 'no Play');
    await fromPhoto(tester);
    expect(find.textContaining("The scanner couldn't start"), findsOneWidget);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('no text on the photo: Scan again reads the next one', (
    tester,
  ) async {
    final scanner = FakeRecipeScanner(const ['~']);
    await pumpApp(tester, overrides: fakes(scanner));
    await openLibrary(tester);
    await fromPhoto(tester);
    expect(find.text('No recipe found in the photo.'), findsOneWidget);

    scanner.rows = pancakes;
    await tester.tap(find.text('Scan again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Filled in from the photo.'), findsOneWidget);
    // One photo page at a time: leaving the editor is the Library again.
    await pressBack(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets("a photo that can't be read: type it in instead", (tester) async {
    final scanner = FakeRecipeScanner(pancakes)..readError = 'broken';
    await pumpApp(tester, overrides: fakes(scanner));
    await openLibrary(tester);
    await fromPhoto(tester);
    expect(find.text("The photo couldn't be read (broken)."), findsOneWidget);
    expect(scanner.discarded, ['page.jpg']);
    await tester.tap(find.text('Type it in instead'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, fieldLabelled('Recipe name')), '');
    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('Add a version → From a photo makes version B', (tester) async {
    final scanner = FakeRecipeScanner(pancakes);
    final db = await pumpApp(tester, overrides: fakes(scanner));
    await addRecipe(db, 'Pancakes');
    await openLibrary(tester);
    await tester.tap(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a version'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('From a photo'));
    await tester.pumpAndSettle();
    expect(find.text('Version B of Pancakes'), findsOneWidget);
    expect(find.textContaining('Filled in from the photo.'), findsOneWidget);
  });
}
