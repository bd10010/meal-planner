import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/features/receipts/receipt_providers.dart';
import 'package:meal_planner/services/receipt_scanner.dart';
import 'package:meal_planner/services/receipt_text_log.dart';

import '../helpers.dart';
import 'calendar_test.dart' as cal;
import 'import_test.dart' show fieldText;
import 'own_ingredients_test.dart' show ownField;

/// The owner's can of potatoes (D-200).
const potatoes = [
  'Nutrition Facts',
  'about 3.5 servings per container',
  'Serving size 1/2 cup (130g)',
  'Calories 60',
  'Total Fat 0g 0%',
  'Total Carbohydrate 13g 5%',
  'Protein 2g',
];

/// Stands in for ML Kit: each scan "takes" a photo of [rows] (null: the
/// owner backed out). Records the pages asked for and the text kept.
class FakeLabelScanner implements ReceiptScanner, ReceiptTextLog {
  FakeLabelScanner(this.rows);

  List<String>? rows;
  final asked = <int?>[];
  final kept = <List<OcrPage>>[];
  final discarded = <String>[];

  @override
  Future<List<String>?> scan({int? pages}) async {
    asked.add(pages);
    return rows == null ? null : ['label.jpg'];
  }

  @override
  Future<OcrPage> read(String photo) async => OcrPage([
    for (final (i, r) in rows!.indexed)
      OcrLine(r, left: 20, top: 40.0 * i, right: 500, bottom: 40.0 * i + 30),
  ]);

  @override
  Future<void> discard(List<String> photos) async => discarded.addAll(photos);

  @override
  Future<void> keep(List<OcrPage> pages, DateTime at) async => kept.add(pages);
}

List<Override> fakes(FakeLabelScanner s) => [
  receiptScannerProvider.overrideWithValue(s),
  labelTextLogProvider.overrideWithValue(s),
];

Future<void> tapScan(WidgetTester tester) async {
  final button = find.byKey(const Key('scan-label'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

String serving(WidgetTester tester) =>
    fieldText(tester, ownField('Serving size'));

void main() {
  testWidgets('My foods → + → Scan its label: the whole can, or one serving '
      '(D-200)', (tester) async {
    final scanner = FakeLabelScanner(potatoes);
    final db = await pumpApp(tester, overrides: fakes(scanner));
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My foods'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add an ingredient'));
    await tester.pumpAndSettle();

    await tapScan(tester);
    expect(scanner.asked, [1]);
    expect(scanner.kept, hasLength(1));
    expect(scanner.discarded, ['label.jpg']);
    expect(
      find.text('Filled in from the label. Check the numbers.'),
      findsOneWidget,
    );
    // The whole package, until the name says what it is.
    expect(serving(tester), '1 package (455 g)');
    expect(fieldText(tester, ownField('Calories')), '210');
    expect(fieldText(tester, ownField('Protein')), '7');
    expect(fieldText(tester, ownField('Fat')), '0');
    expect(fieldText(tester, ownField('Carbs')), '45.5');
    await tester.enterText(ownField('Name'), 'Canned potatoes');
    await tester.pumpAndSettle();
    expect(serving(tester), '1 can (455 g)');
    expect(find.text('Whole can'), findsOneWidget);

    // One serving, as printed; the price is then for the can.
    await tester.tap(find.text('1 serving'));
    await tester.pumpAndSettle();
    expect(serving(tester), '½ cup (130 g)');
    expect(fieldText(tester, ownField('Calories')), '60');
    expect(fieldText(tester, ownField('Package size')), '1 can (455 g)');

    await tester.tap(find.text('Whole can'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, ownField('Calories')), '210');
    expect(fieldText(tester, ownField('Package size')), '');

    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save').last);
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    final food = (await OwnFoodRepository(db).all()).single;
    expect(food.name, 'Canned potatoes');
    expect(food.per.text, '1 can (455 g)');
    expect((food.kcal, food.protein, food.fat, food.carbs), (210, 7, 0, 45.5));
  });

  testWidgets("a photo that isn't a label says so and fills nothing; backing "
      'out of the scanner changes nothing', (tester) async {
    final scanner = FakeLabelScanner(['WALMART', 'BANANAS 0.62']);
    await pumpApp(tester, overrides: fakes(scanner));
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My foods'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add an ingredient'));
    await tester.pumpAndSettle();

    await tapScan(tester);
    expect(find.textContaining('No nutrition label found'), findsOneWidget);
    expect(serving(tester), '');
    expect(find.text('Whole package'), findsNothing);

    scanner.rows = null;
    await tapScan(tester);
    expect(find.textContaining('No nutrition label found'), findsOneWidget);
    expect(fieldText(tester, ownField('Calories')), '');

    // Some read, some not: it says which.
    scanner.rows = ['Serving size 1 bar (40g)', 'Calories 190', 'Protein 10g'];
    await tapScan(tester);
    expect(find.text('Not read: fat, carbs. Type them in.'), findsOneWidget);
    expect(serving(tester), '1 bar (40 g)');
    expect(fieldText(tester, ownField('Protein')), '10');
  });

  testWidgets("Month → Lunch + → Scan label: saved to My foods and added to "
      "today's lunch in one go (D-200)", (tester) async {
    final scanner = FakeLabelScanner(potatoes);
    final (db, _) = await cal.pumpCalendar(tester, overrides: fakes(scanner));
    await cal.tapAdd(tester, MealSlot.lunch);
    await tester.tap(find.byKey(const Key('log-scan-label')));
    await tester.pumpAndSettle();
    // The scanner opened with the food's page.
    expect(scanner.asked, [1]);
    expect(fieldText(tester, ownField('Calories')), '210');
    await tester.enterText(ownField('Name'), 'Canned potatoes');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save').last);
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();

    expect(find.text("Added Canned potatoes to today's lunch"), findsOneWidget);
    expect(cal.inTotals('≈ 210 kcal'), findsOneWidget);
    expect((await OwnFoodRepository(db).all()).single.name, 'Canned potatoes');
    final entry = (await db.select(db.foodLog).get()).single;
    expect(entry.name, 'Canned potatoes');
    expect(entry.slot, MealSlot.lunch);
  });
}
