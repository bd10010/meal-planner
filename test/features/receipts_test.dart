import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/features/receipts/receipt_providers.dart';
import 'package:meal_planner/services/receipt_scanner.dart';
import 'package:meal_planner/services/receipt_text_log.dart';

import '../helpers.dart';

/// Tuesday 15 December 2026, noon. The receipt is from Monday 14.
DateTime now() => DateTime(2026, 12, 15, 12);
final clock = clockProvider.overrideWithValue(now);
final monday = Day(2026, 12, 14);

/// A receipt's rows as printed: a description, and its price if any.
/// Written from what US receipts usually print, not from a real one (the
/// owner is collecting theirs, D-064).
const kroger = [
  ['KROGER'],
  ['KRO WHOLE MILK GAL', '3.49 B'],
  ['BANANAS'],
  ['2.31 lb @ 0.59 /lb', '1.36 B'],
  ['KRO LG EGGS 12CT', '2.99 B'],
  ['BOUNTY PAPER TOWELS', '8.99 T'],
  ['HNY BNCH OTS', '4.50 B'],
  ['SUBTOTAL', '21.33'],
  ['TAX', '0.66'],
  ['**** BALANCE', '21.99'],
  ['VISA', '21.99'],
  ['12/14/26 10:42am 512 03 1234 88'],
];

/// The page text recognition would give for [rows]: the descriptions as one
/// column and the prices as another, as it reads a receipt (D-066).
OcrPage pageOf(List<List<String>> rows) => OcrPage([
  for (final (i, r) in rows.indexed)
    OcrLine(r[0], left: 20, top: 40.0 * i, right: 420, bottom: 40.0 * i + 30),
  for (final (i, r) in rows.indexed)
    if (r.length > 1)
      OcrLine(
        r[1],
        left: 700,
        top: 40.0 * i + 2,
        right: 820,
        bottom: 40.0 * i + 32,
      ),
]);

/// Stands in for ML Kit: each scan "takes" the next of [receipts] (null:
/// the owner backed out of the scanner). Also records what the review keeps
/// for calibrating (D-068).
class FakeScanner implements ReceiptScanner, ReceiptTextLog {
  FakeScanner(this.receipts);

  final List<List<List<String>>?> receipts;
  Object? scanError;
  int scans = 0;
  final discarded = <String>[];
  final _pages = <String, OcrPage>{};

  /// When set, reading waits for it: "Reading the receipt…" stays.
  Completer<void>? hold;

  /// What was kept, and when.
  final kept = <(List<OcrPage>, DateTime)>[];

  @override
  Future<void> keep(List<OcrPage> pages, DateTime at) async =>
      kept.add((pages, at));

  @override
  Future<List<String>?> scan({int? pages}) async {
    if (scanError case final e?) throw e;
    final rows = receipts[scans.clamp(0, receipts.length - 1)];
    scans++;
    if (rows == null) return null;
    final photo = 'scan$scans.jpg';
    _pages[photo] = pageOf(rows);
    return [photo];
  }

  @override
  Future<OcrPage> read(String photo) async {
    await hold?.future;
    return _pages[photo]!;
  }

  @override
  Future<void> discard(List<String> photos) async => discarded.addAll(photos);
}

Future<(AppDatabase, FakeScanner)> pumpScanner(
  WidgetTester tester,
  List<List<List<String>>?> receipts,
) async {
  final scanner = FakeScanner(receipts);
  final db = await pumpApp(
    tester,
    overrides: [
      clock,
      receiptScannerProvider.overrideWithValue(scanner),
      receiptTextLogProvider.overrideWithValue(scanner),
    ],
  );
  return (db, scanner);
}

/// Pantry → + → Scan a receipt.
Future<void> scanFromPantry(WidgetTester tester) async {
  if (find.byTooltip('Add to the pantry').evaluate().isEmpty) {
    await tester.tap(navTab('Pantry'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byTooltip('Add to the pantry'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Scan a receipt'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

/// A line's tile on the review, by its title and what's under it.
Finder lineTile(String title, String? subtitle) => find.ancestor(
  of: find.text(subtitle ?? title),
  matching: find.ancestor(
    of: find.text(title),
    matching: find.byType(ListTile),
  ),
);

/// The review's section headings, top to bottom.
List<String> headings(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text))) ?t.data,
].where(RegExp(r"^(What's this\?|Food|Not food) \(\d+\)$").hasMatch).toList();

/// Says what a line is on its sheet: types [text], then "It's food".
Future<void> answer(WidgetTester tester, String line, String text) async {
  await tapText(tester, line);
  await tester.enterText(find.widgetWithText(TextField, 'What is it?'), text);
  // "It's food", or "Done" on a line that's food already.
  await tester.tap(
    find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(FilledButton),
    ),
  );
  await tester.pumpAndSettle();
}

Future<List<PantryItemRow>> liveItems(AppDatabase db) =>
    (db.select(db.pantryItems)..where((p) => p.deletedAt.isNull())).get();

void main() {
  testWidgets('a receipt scanned from the pantry\'s "+": what it is, line by '
      'line; saving adds the food, dated the day shopped, with Undo '
      '(D-067)', (tester) async {
    final (db, scanner) = await pumpScanner(tester, [kroger]);
    await scanFromPantry(tester);

    // The store and the day from the receipt; the lines and the total.
    expect(find.text('Receipt'), findsOneWidget);
    expect(lineTile('Kroger', 'Store'), findsOneWidget);
    expect(lineTile('Mon 14 Dec', 'Day shopped'), findsOneWidget);
    expect(find.text(r'5 lines · $21.33 · total $21.99'), findsOneWidget);
    // No warning: the lines add up to the subtotal.
    expect(find.textContaining('may not have been read'), findsNothing);
    // What it couldn't read first; then food; not food folded.
    expect(headings(tester), ["What's this? (1)", 'Food (3)', 'Not food (1)']);
    expect(lineTile('HNY BNCH OTS', 'Tap to say what it is'), findsOneWidget);
    expect(lineTile('Whole milk · 1 gallon', 'KRO WHOLE MILK GAL'), findsOne);
    expect(lineTile('Bananas · 2.31 lb', 'BANANAS'), findsOneWidget);
    expect(lineTile('Large eggs · 12', 'KRO LG EGGS 12CT'), findsOneWidget);
    expect(find.text('BOUNTY PAPER TOWELS'), findsNothing); // folded
    expect(find.text('Add 3 items to the pantry'), findsOneWidget);
    // Only the text is kept: the photo is gone once read, the text kept
    // for calibrating (D-068).
    expect(scanner.discarded, ['scan1.jpg']);
    expect(scanner.kept.length, 1);
    expect(scanner.kept.single.$2, now());
    expect(scanner.kept.single.$1.single.lines.first.text, 'KROGER');

    // The sheet starts with the app's reading, selected, so typing
    // replaces it.
    await tapText(tester, 'HNY BNCH OTS');
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'What is it?'),
    );
    expect(field.controller!.text, 'hny bnch ots');
    expect(
      field.controller!.selection.textInside(field.controller!.text),
      'hny bnch ots',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'What is it?'),
      'Honey bunches of oats',
    );
    await tester.tap(find.text("It's food"));
    await tester.pumpAndSettle();
    expect(headings(tester), ['Food (4)', 'Not food (1)']);
    expect(lineTile('Honey bunches of oats', 'HNY BNCH OTS'), findsOneWidget);

    await tapText(tester, 'Add 4 items to the pantry');
    expect(find.text('Receipt'), findsNothing);
    expect(find.text('Added 4 items to the pantry'), findsOneWidget);
    final items = await liveItems(db);
    expect(
      {for (final i in items) (i.name, i.quantity, i.unit, i.addedOn)},
      {
        ('whole milk', 1, 'gallon', monday),
        ('bananas', 2.31, 'lb', monday),
        ('large eggs', 12, null, monday),
        ('Honey bunches of oats', null, null, monday),
      },
    );
    // The Pantry tab shows them.
    expect(find.text('Whole milk'), findsOneWidget);
    // The receipt and every line are kept, the price history (D-067).
    final receipt = await db.select(db.receipts).getSingle();
    expect(
      (receipt.store, receipt.shoppedOn, receipt.totalCents),
      ('Kroger', monday, 2199),
    );
    expect((await db.select(db.receiptLines).get()).length, 5);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await liveItems(db), isEmpty);
    expect(find.text('Nothing here yet'), findsOneWidget);
  });

  testWidgets('the next receipt from the store reads the same text the way '
      'the owner said (D-004)', (tester) async {
    final (db, _) = await pumpScanner(tester, [kroger, kroger]);
    await scanFromPantry(tester);
    await answer(tester, 'HNY BNCH OTS', 'cereal');
    // Milk was something else, the owner says.
    await answer(tester, 'Whole milk · 1 gallon', '1 gallon 2% milk');
    await tapText(tester, 'Add 4 items to the pantry');

    await scanFromPantry(tester);
    expect(headings(tester), ['Food (4)', 'Not food (1)']);
    expect(lineTile('Cereal', 'HNY BNCH OTS'), findsOneWidget);
    expect(lineTile('2% milk · 1 gallon', 'KRO WHOLE MILK GAL'), findsOne);
    // Nothing changed yet, so back leaves at once.
    await pressBack(tester);
    expect(find.text('Receipt'), findsNothing);
    expect((await db.select(db.receipts).get()).length, 1);
  });

  testWidgets('a line can be food, not food or skipped; the shopping list\'s '
      'names are offered', (tester) async {
    final (db, _) = await pumpScanner(tester, [kroger]);
    final chili = await addRecipe(
      db,
      'Chili',
      ingredients: '1 lb ground beef\n1 onion',
    );
    final periods = PeriodRepository(db, PlanRepository(db));
    await periods.addPeriod(Day(2026, 12, 14), Day(2026, 12, 20));
    await PlanRepository(db, now: now).addMeal(
      day: Day(2026, 12, 17),
      slot: MealSlot.dinner,
      recipeId: chili,
      servings: 4,
      people: 1,
    );
    await scanFromPantry(tester);

    // The shopping list's names, one tap each.
    await tapText(tester, 'HNY BNCH OTS');
    expect(find.text('On the shopping list'), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, 'Ground beef'));
    await tester.pumpAndSettle();
    expect(lineTile('Ground beef', 'HNY BNCH OTS'), findsOneWidget);

    // Not food folds away; brought back, it's skipped unless answered.
    await tapText(tester, 'Large eggs · 12');
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Not food'));
    await tester.pumpAndSettle();
    expect(headings(tester), ['Food (3)', 'Not food (2)']);
    await tapText(tester, 'Not food (2)');
    await tapText(tester, 'BOUNTY PAPER TOWELS');
    // Already not food: no "Not food" button, Skip instead.
    expect(find.widgetWithText(TextButton, 'Not food'), findsNothing);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(headings(tester), ["What's this? (1)", 'Food (3)', 'Not food (1)']);

    // A weight from the scale stays as printed when the line is opened.
    await tapText(tester, 'Bananas · 2.31 lb');
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, 'What is it?'))
          .controller!
          .text,
      '2.31 lb bananas',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tapText(tester, 'Add 3 items to the pantry');
    expect(
      {for (final i in await liveItems(db)) (i.name, i.quantity, i.unit)},
      {
        ('whole milk', 1, 'gallon'),
        ('bananas', 2.31, 'lb'),
        ('ground beef', null, null),
      },
    );
    // Skipped lines aren't remembered; answered ones are.
    final answers = await ReceiptRepository(
      db,
      PantryRepository(db),
    ).answers('Kroger');
    expect(answers.keys, {
      'kro whole milk gal',
      'bananas',
      'kro lg eggs 12ct',
      'hny bnch ots',
    });
    expect(answers['kro lg eggs 12ct']!.name, isNull);
  });

  testWidgets('leaving after a change asks first; the store and the day can '
      'be changed', (tester) async {
    final (db, _) = await pumpScanner(tester, [kroger]);
    await scanFromPantry(tester);

    await tapText(tester, 'Kroger');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Publix'));
    await tester.pumpAndSettle();
    expect(lineTile('Publix', 'Store'), findsOneWidget);
    await tapText(tester, 'Publix');
    await tester.enterText(
      find.widgetWithText(TextField, 'Another store'),
      'Corner Market',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(lineTile('Corner Market', 'Store'), findsOneWidget);

    await pressBack(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep reviewing'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt'), findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt'), findsNothing);
    expect(await db.select(db.receipts).get(), isEmpty);
    expect(await liveItems(db), isEmpty);
  });

  testWidgets('a receipt with lines missing says so', (tester) async {
    final missing = [
      for (final r in kroger) r[0] == 'SUBTOTAL' ? ['SUBTOTAL', '30.00'] : r,
    ];
    await pumpScanner(tester, [missing]);
    await scanFromPantry(tester);
    expect(
      find.text(
        r'Some lines may not have been read: the subtotal is $30.00, the '
        r'lines come to $21.33.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('backing out of the scanner does nothing; a photo with no '
      'prices offers another scan; a scanner that fails says so', (
    tester,
  ) async {
    final (_, scanner) = await pumpScanner(tester, [
      null,
      [
        ['A BLURRY PHOTO'],
      ],
      kroger,
    ]);
    await scanFromPantry(tester);
    expect(scanner.scans, 1);
    expect(find.text('Receipt'), findsNothing);
    expect(find.text('Scan a receipt'), findsNothing); // the sheet closed

    await scanFromPantry(tester);
    expect(find.text('No prices found on this receipt.'), findsOneWidget);
    // What it read is kept anyway: those are the ones to calibrate on.
    expect(scanner.kept.single.$1.single.lines.single.text, 'A BLURRY PHOTO');
    await tester.tap(find.text('Scan again'));
    await tester.pumpAndSettle();
    expect(scanner.scans, 3);
    expect(headings(tester), ["What's this? (1)", 'Food (3)', 'Not food (1)']);
    // Back on the one review only.
    await pressBack(tester);
    expect(find.text('Receipt'), findsNothing);
    expect(find.text('Nothing here yet'), findsOneWidget);

    scanner.scanError = Exception('no Play services');
    await scanFromPantry(tester);
    expect(
      find.text(
        "The receipt scanner couldn't start (Exception: no Play services)",
      ),
      findsOneWidget,
    );
  });

  testWidgets('leaving while it reads: nothing breaks, and the text is '
      'still kept', (tester) async {
    final (db, scanner) = await pumpScanner(tester, [kroger]);
    scanner.hold = Completer();
    // No settling while the spinner turns: it never stops.
    Future<void> frames() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(navTab('Pantry'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to the pantry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan a receipt'));
    await frames();
    expect(find.text('Reading the receipt…'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await frames();
    expect(find.text('Reading the receipt…'), findsNothing);

    scanner.hold!.complete();
    await tester.pumpAndSettle();
    expect(scanner.kept.length, 1);
    expect(scanner.discarded, ['scan1.jpg']);
    expect(await db.select(db.receipts).get(), isEmpty);
  });
}
