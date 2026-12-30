import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/receipts/receipt_match.dart';
import 'package:meal_planner/domain/receipts/receipt_parser.dart';
import 'package:meal_planner/domain/receipts/receipt_review.dart';

import 'package:meal_planner/features/common/money.dart';
import 'package:meal_planner/features/receipts/receipt_providers.dart';

import '../helpers.dart';
import '../social_app.dart';
import 'receipts_test.dart' show FakeScanner, kroger, scanFromPantry;

/// Prices from receipts (D-410), through the real app.
Future<SavedReceipt> buyPepper(
  AppDatabase db,
  DateTime now, {
  int cents = 129,
}) => ReceiptRepository(db, PantryRepository(db), now: () => now).save(
  ReviewedReceipt(
    store: 'Kroger',
    day: Day.of(now),
    lines: [
      ReviewedLine(
        ReceiptItem('BELL PEPPER', cents),
        kind: ReceiptKind.food,
        name: 'bell pepper',
        quantity: 1,
      ),
    ],
  ),
);

Future<void> openFoods(WidgetTester tester) async {
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Foods'));
  await tester.pumpAndSettle();
}

void main() {
  final now = DateTime(2027, 1, 5, 18);
  final clock = clockProvider.overrideWithValue(() => now);

  testWidgets('a receipt with a pepper for \$1.29 changes what a recipe '
      'costs, and Foods says where the price is from', (tester) async {
    final db = testDatabase();
    // Four peppers for four servings.
    await addRecipe(db, 'Stuffed peppers', ingredients: '4 bell peppers');
    await pumpApp(tester, db: db, overrides: [clock]);
    await openLibrary(tester);
    await tester.tap(find.text('Stuffed peppers'));
    await tester.pumpAndSettle();
    expect(find.text(approxMoney(57)), findsOneWidget);

    // With the recipe open.
    final saved = await tester.runAsync(() => buyPepper(db, now));
    await tester.pumpAndSettle();
    expect(matchFood('bell pepper')!.centsFor(119), closeTo(129, 0.01));
    expect(find.text(approxMoney(129)), findsOneWidget);
    expect(find.text(approxMoney(57)), findsNothing);
    await pressBack(tester);

    await openFoods(tester);
    await tester.enterText(find.byKey(const Key('own-foods-search')), 'bell');
    await tester.pumpAndSettle();
    expect(find.textContaining('from your receipts'), findsOneWidget);

    // Undo puts the built-in price back, there too.
    await tester.runAsync(
      () => ReceiptRepository(db, PantryRepository(db)).undo(saved!),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('from your receipts'), findsNothing);
    expect(matchFood('bell pepper')!.centsFor(119), closeTo(57, 2));
  });

  testWidgets('signed in: the price goes to the server, the switch on '
      'Account takes it back', (tester) async {
    final app = await SocialApp.pump(tester, overrides: [clock]);
    final reports = app.server.prices.reports;
    expect(reports, isEmpty);
    await tester.runAsync(() => buyPepper(app.db, now));
    await settle(tester);
    expect(reports['p-sam'], hasLength(1));
    expect(reports['p-sam']!.single.keys, ['food', 'store', 'month', 'cents']);

    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await settle(tester);
    final sharing = find.widgetWithText(SwitchListTile, 'Share my food prices');
    expect(tester.widget<SwitchListTile>(sharing).value, isTrue);
    await tester.tap(sharing);
    await settle(tester);
    expect(tester.widget<SwitchListTile>(sharing).value, isFalse);
    expect(reports['p-sam'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets("two other people's prices move the default", (tester) async {
    final app = await SocialApp.pump(
      tester,
      overrides: [clock],
      before: (ben, jo) async {
        for (final p in [ben, jo]) {
          await buyPepper(p.db, now);
          await PriceRepository(
            p.db,
            OwnFoodRepository(p.db),
            now: () => now,
          ).exchange(p.backend, p.userId);
        }
      },
    );
    expect(app.server.prices.reports, hasLength(2));
    // Halfway: the built-in price counts as two people.
    expect(matchFood('bell pepper')!.centsFor(119), closeTo(93, 1));
    await openFoods(tester);
    await tester.enterText(find.byKey(const Key('own-foods-search')), 'bell');
    await tester.pumpAndSettle();
    expect(find.textContaining('from people’s receipts'), findsOneWidget);
  });

  testWidgets("a receipt's review says its prices are shared, only while "
      'they are', (tester) async {
    final note = find.textContaining('Food prices are shared without');
    final scanner = FakeScanner([kroger, kroger]);
    final app = await SocialApp.pump(
      tester,
      overrides: [
        clock,
        receiptScannerProvider.overrideWithValue(scanner),
        receiptTextLogProvider.overrideWithValue(scanner),
      ],
    );
    await scanFromPantry(tester);
    expect(note, findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () =>
          PriceRepository(app.db, OwnFoodRepository(app.db)).setSharing(false),
    );
    await settle(tester);
    await scanFromPantry(tester);
    expect(find.text('Receipt'), findsOneWidget);
    expect(note, findsNothing);
  });
}
