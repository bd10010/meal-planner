import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/receipts/receipt_match.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/domain/receipts/receipt_parser.dart';
import 'package:meal_planner/domain/receipts/receipt_review.dart';

late AppDatabase db;
late PantryRepository pantry;
late ReceiptRepository receipts;

/// Today is Friday 18 December 2026; the receipt is from Wednesday 16.
final wed = Day(2026, 12, 16);

ReviewedLine line(
  String printed,
  int cents,
  ReceiptKind kind, {
  String name = '',
  double? quantity,
  String? unit,
}) => ReviewedLine(
  ReceiptItem(printed, cents),
  kind: kind,
  name: name,
  quantity: quantity,
  unit: unit,
);

ReviewedReceipt kroger(List<ReviewedLine> lines, {String? store = 'Kroger'}) =>
    ReviewedReceipt(
      store: store,
      day: wed,
      totalCents: 1234,
      lines: lines,
      pages: const [
        OcrPage([OcrLine('MILK', left: 0, top: 0, right: 10, bottom: 5)]),
      ],
    );

void main() {
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 12, 18, 12);
    pantry = PantryRepository(db, now: () => now);
    receipts = ReceiptRepository(db, pantry, now: () => now);
  });
  tearDown(() => db.close());

  test('saving adds the food to the pantry, dated the day shopped, and '
      'keeps every line with its price', () async {
    final saved = await receipts.save(
      kroger([
        line(
          'KRO WHOLE MILK GAL',
          349,
          ReceiptKind.food,
          name: 'whole milk',
          quantity: 1,
          unit: 'gallon',
        ),
        line('BOUNTY PAPER TOWELS', 899, ReceiptKind.notFood),
        line('HNY BNCH OTS', 450, ReceiptKind.unknown, name: 'hny bnch ots'),
        line(
          'BANANAS',
          136,
          ReceiptKind.food,
          name: 'bananas',
          quantity: 2.31,
          unit: 'lb',
        ),
      ]),
    );

    final items = await pantry.items();
    expect(
      [for (final i in items) (i.name, i.quantity, i.unit, i.addedOn)],
      [('whole milk', 1, 'gallon', wed), ('bananas', 2.31, 'lb', wed)],
    );
    // Milk keeps 7 days in the fridge, counted from the day it was bought.
    expect(items.first.place, PantryPlace.fridge);
    expect(items.first.expiresOn, wed.add(7));
    expect(saved.pantryItemIds, [for (final i in items) i.id]);

    final receipt = await db.select(db.receipts).getSingle();
    expect(
      (receipt.store, receipt.shoppedOn, receipt.totalCents),
      ('Kroger', wed, 1234),
    );
    expect(receipt.ocr, contains('MILK'));
    final lines = await (db.select(
      db.receiptLines,
    )..orderBy([(l) => OrderingTerm.asc(l.position)])).get();
    expect(
      [for (final l in lines) (l.printed, l.cents, l.kind, l.itemKey)],
      [
        ('KRO WHOLE MILK GAL', 349, ReceiptKind.food, 'whole milk'),
        ('BOUNTY PAPER TOWELS', 899, ReceiptKind.notFood, null),
        ('HNY BNCH OTS', 450, ReceiptKind.unknown, null),
        ('BANANAS', 136, ReceiptKind.food, 'banana'),
      ],
    );
    expect(lines.first.pantryItemId, items.first.id);
  });

  test('answers are remembered by store; unknown lines are not', () async {
    await receipts.save(
      kroger([
        line('KRO WHOLE MILK GAL', 349, ReceiptKind.food, name: 'whole milk'),
        line('BOUNTY PAPER TOWELS', 899, ReceiptKind.notFood),
        line('HNY BNCH OTS', 450, ReceiptKind.unknown, name: 'hny bnch ots'),
      ]),
    );
    final atKroger = await receipts.answers('Kroger');
    expect(
      atKroger.keys,
      unorderedEquals(['kro whole milk gal', 'bounty paper towels']),
    );
    expect(atKroger['kro whole milk gal']!.name, 'whole milk');
    expect(atKroger['bounty paper towels']!.name, isNull);

    // Another store's receipt with the same text: its own answer wins,
    // the other store's fills in what it hasn't had.
    await receipts.save(
      kroger(store: 'Publix', [
        line('KRO WHOLE MILK GAL', 429, ReceiptKind.food, name: 'milk'),
      ]),
    );
    expect(
      (await receipts.answers('Publix'))['kro whole milk gal']!.name,
      'milk',
    );
    expect(
      (await receipts.answers('Publix'))['bounty paper towels']!.name,
      isNull,
    );
    expect(
      (await receipts.answers('Kroger'))['kro whole milk gal']!.name,
      'whole milk',
    );

    // A changed answer replaces the old one: still one row for it.
    await receipts.save(
      kroger([
        line('KRO WHOLE MILK GAL', 349, ReceiptKind.food, name: '2% milk'),
      ]),
    );
    expect(
      (await receipts.answers('Kroger'))['kro whole milk gal']!.name,
      '2% milk',
    );
    final kept = await (db.select(
      db.receiptAliases,
    )..where((a) => a.store.equals('Kroger'))).get();
    expect(kept.length, 2);
  });

  test(
    'Undo takes back the receipt, its pantry items and its answers',
    () async {
      await receipts.save(
        kroger([
          line('KRO WHOLE MILK GAL', 349, ReceiptKind.food, name: 'whole milk'),
        ]),
      );
      final again = await receipts.save(
        kroger([
          line('KRO WHOLE MILK GAL', 349, ReceiptKind.food, name: '2% milk'),
          line(
            'KRO LG EGGS 12CT',
            299,
            ReceiptKind.food,
            name: 'eggs',
            quantity: 12,
          ),
        ]),
      );
      await receipts.undo(again);

      expect([for (final i in await pantry.items()) i.name], ['whole milk']);
      final answers = await receipts.answers('Kroger');
      // The changed answer is back as it was; the new one is gone.
      expect(answers['kro whole milk gal']!.name, 'whole milk');
      expect(answers.containsKey('kro lg eggs 12ct'), isFalse);
      final live = await (db.select(
        db.receipts,
      )..where((r) => r.deletedAt.isNull())).get();
      expect(live.length, 1);
      final liveLines = await (db.select(
        db.receiptLines,
      )..where((l) => l.deletedAt.isNull())).get();
      expect(liveLines.length, 1);
    },
  );

  test('food with no name is skipped like an unknown line', () async {
    await receipts.save(kroger([line('???', 100, ReceiptKind.food)]));
    expect(await pantry.items(), isEmpty);
    final l = await db.select(db.receiptLines).getSingle();
    expect(l.kind, ReceiptKind.unknown);
    expect(await receipts.answers('Kroger'), isEmpty);
  });

  test('a receipt with no store remembers its answers under none', () async {
    await receipts.save(
      kroger(store: null, [line('MLK', 349, ReceiptKind.food, name: 'milk')]),
    );
    expect((await receipts.answers(null))['mlk']!.name, 'milk');
    // Another store still finds it.
    expect((await receipts.answers('Aldi'))['mlk']!.name, 'milk');
  });

  test('names read from earlier receipts are read again once, with the '
      'better rules; a typed name is kept (D-088)', () async {
    await receipts.save(
      kroger([
        // What the first rules made of these (session 31's build).
        line('KROGER 2% RF MILK', 319, ReceiptKind.food, name: 'rf milk'),
        line(
          'SRGNTO MOZZ CHEESEPC',
          333,
          ReceiptKind.food,
          name: 'srgnto mozzarella cheesepc',
        ),
        // The owner typed this one.
        line('SMRTWY P0TATOES', 500, ReceiptKind.food, name: 'potatoes'),
        // Said to be food by the owner, with the brand in it.
        line('PRSL CREAMY HORSER', 359, ReceiptKind.food, name: 'prsl horser'),
        // Read no better by the new rules: kept.
        line('ZORBLAX CRNCH', 299, ReceiptKind.food, name: 'zorblax crnch'),
      ]),
    );

    expect(await receipts.rereadNames(), 3);
    expect(
      {for (final i in await pantry.items()) i.name},
      {
        '2% milk',
        'mozzarella cheese',
        'potatoes',
        'creamy horseradish',
        'zorblax crnch',
      },
    );
    final milk = (await pantry.items()).firstWhere((i) => i.name == '2% milk');
    expect(milk.key, PantryRepository.keyOf('2% milk'));
    final lines = await db.select(db.receiptLines).get();
    expect(
      lines.firstWhere((l) => l.printed == 'KROGER 2% RF MILK').name,
      '2% milk',
    );
    // The next Kroger receipt remembers the new name.
    final answers = await receipts.answers('Kroger');
    expect(answers[receiptTextKey('KROGER 2% RF MILK')]?.name, '2% milk');
    expect(answers[receiptTextKey('SMRTWY P0TATOES')]?.name, 'potatoes');

    // Once per version of the rules.
    await pantry.addItem('rf milk');
    expect(await receipts.rereadNames(), 0);
  });

  test('shorthand is a word the rules do not know', () {
    expect(hasReceiptShorthand('rf milk'), isTrue);
    expect(hasReceiptShorthand('onion ylw colossal'), isTrue);
    expect(hasReceiptShorthand('2% milk'), isFalse);
    expect(hasReceiptShorthand('boneless skinless chicken breast'), isFalse);
    expect(hasReceiptShorthand('80/20 beef patties'), isFalse);
  });
}
