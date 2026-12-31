import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/receipts/receipt_match.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';
import 'package:meal_planner/domain/receipts/receipt_parser.dart';
import 'package:meal_planner/domain/receipts/receipt_review.dart';
import 'package:meal_planner/domain/receipts/receipt_rows.dart';
import 'package:meal_planner/domain/shopping/aisles.dart';

/// A row typed out: its pieces, far apart.
ReceiptRow row(String a, [String? b]) => ReceiptRow.of([a, ?b]);

final today = Day(2026, 12, 17);

ReceiptDraft parse(List<ReceiptRow> rows) =>
    const RuleReceiptParser().parse(rows, today: today);

/// The items as "text cents" (plus " -saved", " ×count", " weight unit").
List<String> itemsOf(ReceiptDraft d) => [
  for (final i in d.items)
    [
      i.text,
      '${i.cents}',
      if (i.saved > 0) '-${i.saved}',
      if (i.count != null) '×${i.count}',
      if (i.weight != null) '${i.weight} ${i.weightUnit}',
    ].join(' '),
];

/// Written from what US receipts usually print, not from a real one (the
/// owner is collecting theirs, D-064): Kroger-like.
final krogerLike = [
  row('KROGER'),
  row('123 MAIN ST'),
  row('ATLANTA GA 30303'),
  row('(404) 555-0100'),
  row('KRO WHOLE MILK GAL', '3.49 B'),
  row('BANANAS'),
  row('2.31 lb @ 0.59 /lb', '1.36 B'),
  row('KRO LG EGGS 12CT', '2.99 B'),
  row('KRO GRND BF 80/20 1LB', '5.49 B'),
  row('SC KROGER SAVINGS', '1.00-'),
  row('BOUNTY PAPER TOWELS', '8.99 T'),
  row('2 @ 1.25'),
  row('KRO BLK BEANS', '2.50 B'),
  row('BAGELS', '3.49 B'),
  row('BAG FEE', '0.10 T'),
  row('BOTTLE DEPOSIT', '0.10 T'),
  row('SUBTOTAL', '27.51'),
  row('TAX', '0.66'),
  row('**** BALANCE', '28.17'),
  row('VISA', '28.17'),
  row('CHANGE', '0.00'),
  row('TOTAL SAVINGS', '1.00'),
  row('12/16/26 10:42am 512 03 1234 88'),
  row('THANK YOU FOR SHOPPING KROGER'),
];

/// Publix-like, also written from what receipts usually print.
final publixLike = [
  row('Publix.'),
  row('Peachtree Plaza'),
  row('WHOLE MILK GAL', '4.29 F'),
  row('BANANAS', '1.45 F'),
  row('2.10 lb @ 0.69/ lb'),
  row('PUBLIX CHKN BRST BNLS', '9.87 F'),
  row('You Saved', '2.00'),
  row('GREENWISE SPINACH', '3.99 F'),
  row('CAT FOOD SALMON', '1.29'),
  row('Order Total', '20.89'),
  row('Sales Tax', '0.09'),
  row('Grand Total', '20.98'),
  row('Credit Payment', '20.98'),
  row('12/17/2026 18:31 S0123 R02'),
];

void main() {
  calibrationTests();
  group('rows from text recognition (D-066)', () {
    OcrLine line(String t, double x, double y, {double w = 200}) =>
        OcrLine(t, left: x, top: y, right: x + w, bottom: y + 30);

    test('names and prices read as two columns are put back into rows', () {
      final page = OcrPage([
        // The recogniser's left block, then its right block.
        line('WHOLE MILK GAL', 20, 100),
        line('BANANAS', 20, 140),
        line('EGGS 12CT', 20, 180),
        line('3.49 B', 700, 103),
        line('1.36 B', 700, 137),
        line('2.99 B', 700, 182),
      ]);
      expect(
        [for (final r in rowsOf(page)) r.text],
        ['WHOLE MILK GAL  3.49 B', 'BANANAS  1.36 B', 'EGGS 12CT  2.99 B'],
      );
    });

    test('a crooked photo: rows that slope still come out whole', () {
      // Each row goes down 0.06 px per px to the right: at x = 700 the
      // price sits 42 px lower than its name, more than a row's gap.
      OcrLine sloped(String t, double x, double y) => OcrLine(
        t,
        left: x,
        top: y + x * 0.06,
        right: x + 200,
        bottom: y + x * 0.06 + 30,
        slope: 0.06,
      );
      final page = OcrPage([
        sloped('MILK', 20, 100),
        sloped('BREAD', 20, 140),
        sloped('3.49', 700, 100),
        sloped('2.99', 700, 140),
      ]);
      expect(
        [for (final r in rowsOf(page)) r.text],
        ['MILK  3.49', 'BREAD  2.99'],
      );
    });

    test('two pieces in the same place across the page are two rows', () {
      final page = OcrPage([
        line('ONE', 20, 100),
        line('TWO', 30, 110), // overlaps ONE across and nearly down
      ]);
      expect(rowsOf(page).length, 2);
    });

    test('photos that overlap keep the shared rows once', () {
      OcrPage page(List<String> rows) => OcrPage([
        for (final (i, t) in rows.indexed) line(t, 20, 100.0 + i * 40),
      ]);
      final rows = rowsOfPages([
        page(['MILK 3.49', 'EGGS 2.99', 'BREAD 1.99']),
        page(['EGGS 2.99', 'BREAD 1.99', 'BUTTER 4.49']),
      ]);
      expect(
        [for (final r in rows) r.text],
        ['MILK 3.49', 'EGGS 2.99', 'BREAD 1.99', 'BUTTER 4.49'],
      );
      // One row alike isn't an overlap: two of the same item.
      final twice = rowsOfPages([
        page(['MILK 3.49', 'EGGS 2.99']),
        page(['EGGS 2.99', 'BREAD 1.99']),
      ]);
      expect(twice.length, 4);
    });

    test('OCR lines keep their text and place through JSON', () {
      const l = OcrLine(
        'MILK',
        left: 1,
        top: 2.5,
        right: 3,
        bottom: 4,
        slope: 0.01,
      );
      final back = OcrPage.fromJson(OcrPage(const [l]).toJson()).lines.single;
      expect(
        [back.text, back.left, back.top, back.right, back.bottom, back.slope],
        ['MILK', 1, 2.5, 3, 4, 0.01],
      );
    });
  });

  group('reading the rows (D-066)', () {
    test('a Kroger-like receipt: items, weights, counts, savings', () {
      final d = parse(krogerLike);
      expect(itemsOf(d), [
        'KRO WHOLE MILK GAL 349',
        'BANANAS 136 2.31 lb',
        'KRO LG EGGS 12CT 299',
        'KRO GRND BF 80/20 1LB 449 -100',
        'BOUNTY PAPER TOWELS 899',
        'KRO BLK BEANS 250 ×2.0',
        'BAGELS 349',
      ]);
      expect(d.store, 'Kroger');
      expect(d.date, Day(2026, 12, 16));
      expect(d.subtotalCents, 2751);
      expect(d.totalCents, 2817);
    });

    test('a Publix-like receipt: a weight under its item, "You Saved"', () {
      final d = parse(publixLike);
      expect(itemsOf(d), [
        'WHOLE MILK GAL 429',
        'BANANAS 145 2.1 lb',
        // "You Saved 2.00" under a price already paid is for information.
        'PUBLIX CHKN BRST BNLS 987',
        'GREENWISE SPINACH 399',
        'CAT FOOD SALMON 129',
      ]);
      expect(d.store, 'Publix');
      expect(d.date, today);
      // The Grand Total, not the Order Total before tax.
      expect(d.totalCents, 2098);
    });

    test('a weight printed above its item goes with it by the arithmetic', () {
      final d = parse([
        row('BREAD', '2.99'),
        row('2.10 lb @ 0.69/lb'),
        row('BANANAS', '1.45'),
        row('TOTAL', '4.44'),
      ]);
      expect(itemsOf(d), ['BREAD 299', 'BANANAS 145 2.1 lb']);
    });

    test('a weight that fits neither goes with the item above', () {
      final d = parse([
        row('APPLES', '3.00'),
        row('2 lb @ 1.99/lb'),
        row('BREAD', '2.99'),
      ]);
      expect(itemsOf(d), ['APPLES 300 2.0 lb', 'BREAD 299']);
    });

    test('prices as receipts and OCR write them', () {
      final d = parse([
        row(r'MILK $3.49'),
        row('EGGS', '2,99'), // a misread point
        row('BREAD 1.99 F'),
        row('BUTTER', '4.49 TF'),
        row('COUPON', '-0.50'),
        row('0001234567890 RICE', '2.00'), // an item code first
      ]);
      expect(itemsOf(d), [
        'MILK 349',
        'EGGS 299',
        'BREAD 199',
        'BUTTER 399 -50',
        'RICE 200',
      ]);
    });

    test('a count row with a deal: "3 @ 2/5.00"', () {
      final d = parse([row('AVOCADOS', '7.50'), row('3 @ 2/5.00')]);
      expect(itemsOf(d), ['AVOCADOS 750 ×3.0']);
    });

    test(
      'rows that look like totals, fees or payments but are food (L-029)',
      () {
        final d = parse([
          row('TOTAL CEREAL', '4.99'),
          row('BAG SALAD', '2.99'),
          row('BAGELS', '3.49'),
          row('CASHEWS', '6.99'),
          row('BEEF TIP', '8.99'),
          row('CARDAMOM', '5.49'),
          row('CHANGE MAKER CANDY', '1.00'),
          row('2 PAPER BAGS', '0.20'),
          row('SUBTOTAL', '33.94'),
        ]);
        expect(itemsOf(d), [
          'TOTAL CEREAL 499',
          'BAG SALAD 299',
          'BAGELS 349',
          'CASHEWS 699',
          'BEEF TIP 899',
          'CARDAMOM 549',
          'CHANGE MAKER CANDY 100',
        ]);
      },
    );

    test('no total read: items stop at the first payment row', () {
      final d = parse([
        row('MILK', '3.49'),
        row('VISA', '3.49'),
        row('KROGER SAVINGS', '1.00'),
        row('FUEL POINTS', '3'),
      ]);
      expect(itemsOf(d), ['MILK 349']);
      expect(d.totalCents, isNull);
    });

    test('the store and the date', () {
      expect(storeIn(['WAL*MART SUPERCENTER']), 'Walmart');
      expect(storeIn(["TRADER JOE'S #123"]), "Trader Joe's");
      expect(storeIn(['THE BEAN SPROUTS CAFE']), isNull);
      expect(dateIn(['12/17/2026'], today: today), today);
      expect(dateIn(['1-5-26'], today: today), Day(2026, 1, 5));
      // Not after today, not a day that doesn't exist, not years back.
      expect(
        dateIn(['12/18/2026', '02/31/26', '3/4/2020'], today: today),
        isNull,
      );
    });
  });

  group('what each line is (D-064, D-066)', () {
    ReceiptGuess guess(
      String text, {
      int cents = 100,
      double? count,
      double? weight,
      ReceiptAnswer? answer,
      List<String> wanted = const [],
    }) => guessItem(
      ReceiptItem(text, cents, count: count, weight: weight, weightUnit: 'lb'),
      answer: answer,
      wanted: wanted,
    );

    test('receipt shorthand is spelled out; sizes become amounts', () {
      final milk = guess('KRO WHOLE MILK GAL');
      expect(
        (milk.kind, milk.name, milk.quantity, milk.unit),
        (ReceiptKind.food, 'whole milk', 1, 'gallon'),
      );
      final eggs = guess('KRO LG EGGS 12CT');
      expect(
        (eggs.kind, eggs.name, eggs.quantity, eggs.unit),
        (ReceiptKind.food, 'large eggs', 12, null),
      );
      final cheese = guess('KRO SHRD MOZZ CHS 8OZ');
      expect(
        (cheese.name, cheese.quantity, cheese.unit),
        ('shredded mozzarella cheese', 8, 'oz'),
      );
      final half = guess('PBX 2% MILK 1/2 GAL');
      expect((half.name, half.quantity, half.unit), ('2% milk', 0.5, 'gallon'));
      final chicken = guess('PUBLIX CHKN BRST BNLS');
      expect(chicken.name, 'chicken breast boneless');
      expect(chicken.kind, ReceiptKind.food);
    });

    test('a weighed item takes the weight; a count, the count', () {
      final bananas = guess('BANANAS', weight: 2.31);
      expect(
        (bananas.name, bananas.quantity, bananas.unit),
        ('bananas', 2.31, 'lb'),
      );
      final beans = guess('KRO BLK BEANS', count: 2);
      expect(
        (beans.name, beans.quantity, beans.unit),
        ('black beans', 2, null),
      );
      // Two packs of a dozen.
      final eggs = guess('EGGS DZ', count: 2);
      expect((eggs.quantity, eggs.unit), (24, null));
    });

    test('a name on the shopping list wins: it is what the owner calls it', () {
      final beef = guess(
        'KRO GRND BF 80/20 1LB',
        wanted: ['Onion', 'Ground beef', 'Beef broth'],
      );
      expect(
        (beef.kind, beef.name, beef.quantity, beef.unit),
        (ReceiptKind.food, 'ground beef', 1, 'lb'),
      );
    });

    test('not food goes to Ignored, even with a food word in it', () {
      expect(guess('BOUNTY PAPER TOWELS').kind, ReceiptKind.notFood);
      expect(guess('CAT FOOD SALMON').kind, ReceiptKind.notFood);
      expect(guess('TIDE LAUNDRY DETERGENT').kind, ReceiptKind.notFood);
      // Near misses (L-029): food that shares a word with non-food.
      expect(guess('FRUIT CUPS').kind, isNot(ReceiptKind.notFood));
      expect(guess('VITAMIN D MILK').kind, ReceiptKind.food);
      expect(guess('FENNEL BULBS').kind, isNot(ReceiptKind.notFood));
    });

    test('what it can\'t read is "What\'s this?", with its best reading', () {
      final odd = guess('HNY BNCH OTS');
      expect((odd.kind, odd.name), (ReceiptKind.unknown, 'hny bnch ots'));
      expect(guess('1234 56').kind, ReceiptKind.unknown);
      expect(guess('1234 56').name, '');
    });

    test('an answer from an earlier receipt comes first', () {
      final oats = guess(
        'HNY BNCH OTS',
        answer: const ReceiptAnswer('honey bunches of oats'),
      );
      expect(
        (oats.kind, oats.name, oats.remembered),
        (ReceiptKind.food, 'honey bunches of oats', true),
      );
      final towels = guess(
        'KRO WHOLE MILK GAL',
        answer: const ReceiptAnswer(null), // the owner said "not food"
      );
      expect((towels.kind, towels.remembered), (ReceiptKind.notFood, true));
      // The amount still comes from this receipt.
      final milk = guess(
        'MLK GAL',
        count: 2,
        answer: const ReceiptAnswer('milk'),
      );
      expect((milk.quantity, milk.unit), (2, 'gallon'));
    });

    test(
      'frozen food says so in its name (the pantry puts it in the freezer)',
      () {
        expect(guess('KRO FRZ PEAS 12OZ').name, 'frozen peas');
      },
    );

    test('answers are remembered by the text\'s letters and digits', () {
      expect(receiptTextKey(' KRO  Whole-Milk GAL* '), 'kro whole milk gal');
    });
  });

  group('the review (D-067)', () {
    ReviewedReceipt receipt(List<int> cents, {int? subtotal}) =>
        ReviewedReceipt(
          day: today,
          subtotalCents: subtotal,
          lines: [
            for (final c in cents)
              ReviewedLine(ReceiptItem('X', c), kind: ReceiptKind.food),
          ],
        );

    test('lines missing are said only when it is more than a bag fee', () {
      // \$21.33 of lines.
      final lines = [349, 136, 299, 899, 450];
      expect(receipt(lines).unreadCents, isNull); // no subtotal
      expect(receipt(lines, subtotal: 2133).unreadCents, isNull);
      // A bag fee and a deposit (left out on purpose) are under \$1.
      expect(receipt(lines, subtotal: 2153).unreadCents, isNull);
      // Over \$1, but under 5% of a big receipt.
      expect(
        receipt([...lines, 10000], subtotal: 12133 + 150).unreadCents,
        isNull,
      );
      // A line not read.
      expect(receipt(lines, subtotal: 3000).unreadCents, 867);
      expect(receipt(lines, subtotal: 2000).unreadCents, -133);
    });

    test('an answer gives the line its kind, name and amount', () {
      final guessed = ReviewedLine(
        const ReceiptItem('KRO WHOLE MILK GAL', 349),
        kind: ReceiptKind.food,
        name: 'whole milk',
        quantity: 1,
        unit: 'gallon',
        remembered: true,
      );
      // Said to be something else, with no amount: the receipt's goes too.
      final oat = guessed.answered(ReceiptKind.food, name: 'oat milk');
      expect(
        (oat.kind, oat.name, oat.quantity, oat.unit, oat.remembered),
        (ReceiptKind.food, 'oat milk', null, null, false),
      );
      // Not food keeps what it was called, for when it's brought back.
      final not = guessed.answered(ReceiptKind.notFood);
      expect(
        (not.kind, not.name, not.quantity),
        (ReceiptKind.notFood, 'whole milk', 1),
      );
      expect(guessed.printedKey, 'kro whole milk gal');
    });
  });

  // Each found untested by session 30's mutation check (L-044).
  group('more rules (D-066)', () {
    test('the store is read from rows that are not items', () {
      final d = parse([
        row('KROGER BRAND PASTA', '1.29'),
        row('SUBTOTAL', '1.29'),
        row('THANK YOU FOR SHOPPING PUBLIX'),
      ]);
      expect(d.store, 'Publix');
    });

    test('"3 @ 2/5.00" costs 7.50, so it belongs to the item that does', () {
      final d = parse([
        row('KRO BREAD', '2.00 B'),
        row('3 @ 2/5.00'),
        row('KRO YOGURT', '7.50 B'),
      ]);
      expect(itemsOf(d), ['KRO BREAD 200', 'KRO YOGURT 750 ×3.0']);
    });

    test('a weight in a name is not a price', () {
      final d = parse([
        row('ROMA TOMATOES 1.52 lb'),
        row('1.52 lb @ 1.49 /lb', '2.26 B'),
      ]);
      expect(itemsOf(d), ['ROMA TOMATOES 1.52 lb 226 1.52 lb']);
    });

    test('a stray mark above a weight row is not its name', () {
      final d = parse([row('--'), row('2.31 lb @ 0.59 /lb', '1.36 B')]);
      expect(itemsOf(d), [' 136 2.31 lb']);
    });
  });

  group('more of what each line is (D-066)', () {
    ReceiptGuess guess(String text, {List<String> wanted = const []}) =>
        guessItem(ReceiptItem(text, 100), wanted: wanted);

    test('the longest shopping list name wins', () {
      expect(
        guess('KRO GRND BF 80/20 1LB', wanted: ['Beef', 'Ground beef']).name,
        'ground beef',
      );
    });

    test('a food bought by the piece is one of it', () {
      final avocado = guess('AVOCADOS');
      expect(
        (avocado.kind, avocado.name, avocado.quantity, avocado.unit),
        (ReceiptKind.food, 'avocados', 1, null),
      );
    });

    test('a food the aisles know, not in the food table, is food', () {
      expect(guess('KRO FROZEN PIZZA').kind, ReceiptKind.food);
    });

    test('store brands of several words are dropped', () {
      expect(guess('GREAT VALUE WHOLE MILK GAL').name, 'whole milk');
      expect(guess('SIMPLE TRUTH ORGANIC LARGE EGGS').name, 'large eggs');
    });
  });
}

/// The owner's first real Kroger receipt (2026-12-18), as text recognition
/// read it, rows as `rowsOfPages` made them (D-068, D-088). The address,
/// phone, member and card numbers and the survey's ids are left out.
final ownersKroger = [
  row('KRO FRIES', '3.29 8'), // the tax letter B read as 8
  row('KROGER PLUS CUSTOMER'),
  row('KROGER FROZEN VEG PC', '1.50 B'),
  row('SC KROGER SAVINGS', '0.09'),
  row('KROGER FROZEN VEG PC', '1.50 8'),
  row('SC KROGER SAVINGS', '0.09'),
  row('1@ 2/7.00'),
  row('SARGENTO0 0TB CHSE PC', '3.34 8'),
  row('SC KROGER SAVINGS', '0.16'),
  row('1@ 2/7.,00'),
  row('SRGNTO MOZZ CHEESEPC', '3.33 B'),
  row('SC KROGER SAVINGS', '0.17'),
  row('KRO CREAM CHEESE', '1.79 B'),
  row('KROGER SAVINGS', '0.20'),
  row('PRSL CREAMY HORSER', '3.59 B'),
  row('KRO SQZ HORSERAD IS', '2.69'),
  row('KRO BUTTER', '3.29'),
  row('KRO BF PTTY 80/20', '6.19'),
  row('KROGER 2% RF MILK', '3. 19'),
  row('KRO SPRDEL BTR', '3.99'),
  row('0.56 (0.57) lb @ 0.99 /1b'),
  row('ONION YLW COLOSSAL', '0.55 B'),
  row('STO CHIVES', '1.00 B'),
  row('0.97 (0.98) lb @ 4.99 /Tb'),
  row('ASPARAĞUŠ', '4.84 B'),
  row('KROGER EGGS PO', '1.50 B'),
  row('SC KROGER SAVINGS', '0.49'),
  row('SMRTWY P0TATOES', '5.00 B'),
  row('KRO WHITE HAM BN 8', '1.99 B'),
  row('TAX', '1.05'),
  row('**** BALANCE', '53.62'),
  row('VISA CRED!T Purchase'),
  row('VISA', '53.62'),
  row('CHANGE', '0.00'),
  row('TOTAL NUMBER OF ITEMS SOLD =', '18'),
  row('SIR CPN & KROGER SAVINGS', '1.20'),
  row('TöTAL SAVINGS (2 pct.)', '1.20'),
  row('12/18/26 11:55an'),
];

void calibrationTests() {
  group("the owner's Kroger receipt (D-088)", () {
    test('all 18 items, and they add up to the total before tax', () {
      final d = const RuleReceiptParser().parse(
        ownersKroger,
        today: Day(2026, 12, 20),
      );
      expect(d.items, hasLength(18));
      // The prices are after savings: 52.57 + 1.05 tax = 53.62.
      expect(d.itemsCents + 105, 5362);
      expect(d.totalCents, 5362);
      expect(d.store, 'Kroger');
      expect(d.date, Day(2026, 12, 18));
      final weighed = {
        for (final i in d.items)
          if (i.weight != null) i.text: '${i.weight} ${i.weightUnit}',
      };
      expect(weighed, {
        'ONION YLW COLOSSAL': '0.56 lb',
        'ASPARAĞUŠ': '0.97 lb',
      });
    });

    test('each line reads as what it is, with no brand or shorthand', () {
      final d = const RuleReceiptParser().parse(
        ownersKroger,
        today: Day(2026, 12, 20),
      );
      expect(
        [for (final i in d.items) guessItem(i, store: d.store).name],
        [
          'fries',
          'frozen vegetables',
          'frozen vegetables',
          'shredded cheese',
          'mozzarella cheese',
          'cream cheese',
          'creamy horseradish',
          'squeeze horseradish',
          'butter',
          '80/20 beef patties',
          '2% milk',
          'spreadable butter',
          'yellow onion',
          'chives',
          'asparagus',
          'eggs',
          'potatoes',
          'white hamburger buns',
        ],
      );
    });

    test('horseradish and fries are food (they were asked about)', () {
      final d = const RuleReceiptParser().parse(
        ownersKroger,
        today: Day(2026, 12, 20),
      );
      expect([
        for (final i in d.items)
          if (guessItem(i, store: d.store).kind != ReceiptKind.food) i.text,
      ], isEmpty);
      expect(aisleFor('fry'), Aisle.frozen);
      expect(aisleFor('horseradish'), Aisle.pantry);
      // Not a stir fry's sauce.
      expect(aisleFor('stir fry sauce'), Aisle.pantry);
    });

    test('a brand nobody listed goes, when the rest is a food', () {
      ReceiptGuess guess(String text) => guessItem(ReceiptItem(text, 100));
      expect(guess('FAIRLIFE 2% MILK').name, '2% milk');
      expect(
        guess('TYSON BNLS SKNLS CHKN BRST').name,
        'boneless skinless chicken breast',
      );
      expect(guess('BARILLA SPAGHETTI 16 OZ').name, 'spaghetti');
      expect(guess('MCCORMICK GRND CUMIN').name, 'ground cumin');
      expect(guess('KRO 93% LEAN GRND BF').name, '93% lean ground beef');
      // Not when what's left isn't a food the app knows.
      expect(guess('HNY BNCH OTS').name, isNot(isEmpty));
      expect(guess('ZORBLAX CRUNCH').name, 'zorblax crunch');
      // A percentage says the fat; "reduced fat" or "low fat" go.
      expect(guess('DEANS 1% LOWFAT MILK HG').name, '1% milk');
      expect(guess('KRO FAT FREE MILK').name, 'fat free milk');
      // "red" stays a colour.
      expect(guess('RED PEPPER').name, 'red pepper');
    });

    test("what someone typed that isn't food (D-460)", () {
      for (final t in ['Paper towels', 'Dish soap', 'Light bulbs', 'Foil']) {
        expect(typedNotFood(t), isTrue, reason: t);
      }
      for (final t in ['Lemons', 'Paprika', 'Sponge cake', 'Soy sauce']) {
        expect(typedNotFood(t), isFalse, reason: t);
      }
    });

    test("a hardware store's lines are not food, unless answered", () {
      final flashing = ReceiptItem('20IN X 10FT ROLL ALUM FLA', 1587);
      expect(guessItem(flashing).kind, ReceiptKind.notFood); // aluminum
      final paint = ReceiptItem('12-0Z KRYLON METALLIC SIL', 1068);
      expect(guessItem(paint, store: "Lowe's").kind, ReceiptKind.notFood);
      expect(guessItem(paint).kind, ReceiptKind.unknown);
      expect(
        guessItem(
          ReceiptItem('SNICKERS', 150),
          store: "Lowe's",
          answer: const ReceiptAnswer('snickers'),
        ).kind,
        ReceiptKind.food,
      );
      expect(storeIn(["LoWE'S"]), "Lowe's");
    });
  });
}
