import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/repositories/own_food_repository.dart';
import 'package:meal_planner/data/seed/starter_items.dart';
import 'package:meal_planner/domain/nutrition/food_match.dart';
import 'package:meal_planner/domain/nutrition/own_food.dart';
import 'package:meal_planner/domain/nutrition/receipt_prices.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/receipts/receipt_match.dart';
import 'package:meal_planner/domain/receipts/receipt_parser.dart';
import 'package:meal_planner/domain/receipts/receipt_review.dart';

import '../fake_sync_server.dart';
import '../helpers.dart' show testDatabase;

/// One person's phone: receipts in, prices out.
class Shopper {
  Shopper(this.server, String name)
    : db = testDatabase(),
      userId = 'user-$name',
      backend = server.as('user-$name') {
    server.addProfile('p-$name', userId, name);
    foods = OwnFoodRepository(db);
    prices = PriceRepository(db, foods, now: () => now);
    receipts = ReceiptRepository(db, PantryRepository(db), now: () => now);
    addTearDown(db.close);
  }

  final FakeSyncServer server;
  final AppDatabase db;
  final String userId;
  final FakeSyncBackend backend;
  late final OwnFoodRepository foods;
  late final PriceRepository prices;
  late final ReceiptRepository receipts;
  DateTime now = DateTime(2027, 1, 5, 18);

  /// Scans a receipt with one kilogram of [food] for [cents].
  Future<SavedReceipt> buys(String food, int cents, {Day? day}) =>
      receipts.save(
        ReviewedReceipt(
          store: 'Kroger',
          day: day ?? Day.of(now),
          lines: [
            ReviewedLine(
              ReceiptItem(food.toUpperCase(), cents),
              kind: ReceiptKind.food,
              name: food,
              quantity: 1,
              unit: 'kg',
            ),
          ],
        ),
      );

  Future<void> exchange() => prices.exchange(backend, userId);

  Future<void> use() async => prices.apply(await prices.prices());

  Future<OwnFood> own(String name) async =>
      (await foods.all()).singleWhere((f) => f.name == name);
}

void main() {
  tearDown(() {
    usePrices(const {});
    useOwnFoods(const []);
  });

  group('on the phone', () {
    late Shopper me;
    setUp(() => me = Shopper(FakeSyncServer(), 'ben'));

    test('a receipt changes the price; Undo changes it back', () async {
      final seen = <Map<String, PriceNow>>[];
      final sub = me.prices.watch().listen(seen.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(seen, [isEmpty]);
      final builtIn = matchFood('almonds')!.centsPerKg;

      final saved = await me.buys('almonds', 1600);
      await pumpEventQueue();
      expect(seen.last, {'almonds': const PriceNow(1600, PriceSource.yours)});
      await me.use();
      expect(matchFood('almonds')!.centsPerKg, 1600);

      await me.receipts.undo(saved);
      await pumpEventQueue();
      expect(seen.last, isEmpty);
      expect(seen, hasLength(3));
      await me.use();
      expect(matchFood('almonds')!.centsPerKg, builtIn);
    });

    test('lines that are not food set nothing', () async {
      await me.receipts.save(
        ReviewedReceipt(
          day: Day(2027, 1, 5),
          lines: const [
            ReviewedLine(
              ReceiptItem('ALMONDS', 799),
              kind: ReceiptKind.unknown,
              name: 'almonds',
              quantity: 1,
              unit: 'lb',
            ),
          ],
        ),
      );
      expect(await me.prices.prices(), isEmpty);
    });

    test("the app's single items follow, one with a typed price doesn't, "
        'and neither changes for good', () async {
      await addStarterItems(me.foods);
      final banana = await me.own('Banana');
      final apple = await me.own('Apple');
      final pear = await me.own('Pear');
      await me.foods.save(
        OwnFood(
          id: apple.id,
          name: apple.name,
          per: apple.per,
          kcal: apple.kcal,
          priceCents: 150,
          meals: apple.meals,
        ),
      );
      final twice = matchTableFood('banana')!.centsPerKg * 2;
      final saved = await me.buys('banana', twice.round());
      await me.buys('apple', 500);
      await me.use();

      final cents = (await me.own('Banana')).priceCents!;
      expect(cents, closeTo(banana.priceCents! * 2, 1));
      expect(matchFood('banana')!.id, 'own:${banana.id}');
      expect(matchFood('banana')!.centsFor(118), closeTo(cents, 0.01));
      expect((await me.own('Apple')).priceCents, 150);
      expect((await me.own('Pear')).priceCents, pear.priceCents);

      // A new start of the app reads the same, and changes nothing.
      final again = PriceRepository(me.db, me.foods, now: () => me.now);
      await again.apply(await again.prices());
      expect((await me.own('Banana')).priceCents, cents);

      // Another price moves it again: it's still the app's.
      await me.buys('banana', (twice / 2 * 3).round());
      await me.use();
      expect(
        (await me.own('Banana')).priceCents,
        closeTo(banana.priceCents! * 2.5, 1),
      );

      await me.receipts.undo(saved);
      await me.use();
      expect(
        (await me.own('Banana')).priceCents,
        closeTo(banana.priceCents! * 3, 1),
      );
    });

    test('a price typed after a receipt set one is kept', () async {
      await addStarterItems(me.foods);
      await me.buys('banana', 250);
      await me.use();
      final banana = await me.own('Banana');
      await (me.db.update(me.db.ownFoods)..where((f) => f.id.equals(banana.id)))
          .write(const OwnFoodsCompanion(priceCents: Value(19)));
      await me.buys('banana', 200);
      await me.use();
      expect((await me.own('Banana')).priceCents, 19);
    });
  });

  group('with other people', () {
    late FakeSyncServer server;
    late Shopper ben, sam, jo;
    setUp(() {
      server = FakeSyncServer();
      ben = Shopper(server, 'ben');
      sam = Shopper(server, 'sam');
      jo = Shopper(server, 'jo');
    });

    test(
      'two others who bought it move the default; one is not told',
      () async {
        final builtIn = matchTableFood('almonds')!;
        await sam.buys('almonds', 1600);
        await sam.exchange();
        await jo.exchange();
        await ben.exchange();
        expect(await ben.prices.prices(), isEmpty);

        await jo.buys('almonds', 1600);
        await jo.exchange();
        // Asked for once in 20 hours.
        await ben.exchange();
        expect(await ben.prices.prices(), isEmpty);
        ben.now = ben.now.add(const Duration(hours: 21));
        await ben.exchange();
        final now = await ben.prices.prices();
        expect(now.keys, ['almonds']);
        expect(now['almonds']!.source, PriceSource.others);
        expect(
          now['almonds']!.centsPerKg,
          closeTo((builtIn.centsPerKg + 1600 * 2) / 3, 1),
        );
        // Sam and Jo each only know of one other: their own receipt counts.
        sam.now = sam.now.add(const Duration(hours: 21));
        await sam.exchange();
        expect(
          (await sam.prices.prices())['almonds'],
          const PriceNow(1600, PriceSource.yours),
        );

        // Half a year on, with nothing newer, the built-in price is back.
        ben.now = ben.now.add(const Duration(days: 184));
        expect(await ben.prices.prices(), isEmpty);
      },
    );

    test('sent once, again after a change, and gone after Undo', () async {
      int sends() => server.prices.calls['share_prices'] ?? 0;
      await ben.exchange();
      expect(sends(), 0);
      final saved = await ben.buys('almonds', 1600);
      await ben.exchange();
      await ben.exchange();
      expect(sends(), 1);
      expect(server.prices.reports['p-ben'], [
        {
          'food': 'almonds',
          'store': 'Kroger',
          'month': '2027-01-01',
          'cents': 1600.0,
        },
      ]);
      await ben.receipts.undo(saved);
      await ben.exchange();
      expect(sends(), 2);
      expect(server.prices.reports['p-ben'], isEmpty);
    });

    test('turned off: what was sent goes, and nothing more is', () async {
      await ben.buys('almonds', 1600);
      await ben.exchange();
      await ben.prices.setSharing(false);
      expect(await ben.prices.watchSharing().first, isFalse);
      await ben.exchange();
      expect(server.prices.reports['p-ben'], isEmpty);
      await ben.buys('banana', 150);
      await ben.exchange();
      expect(server.prices.calls['share_prices'], 2);
      await ben.prices.setSharing(true);
      await ben.exchange();
      expect(server.prices.reports['p-ben'], hasLength(2));
    });

    test("a second phone with no receipts doesn't wipe the first's", () async {
      await ben.buys('almonds', 1600);
      await ben.exchange();
      final second = Shopper(server, 'ben');
      await second.exchange();
      expect(server.prices.reports['p-ben'], hasLength(1));
    });

    test('offline, or a server without it: the prices stay, and it goes '
        'the next time', () async {
      await ben.buys('almonds', 1600);
      await ben.prices.exchange(const NoSyncBackend(), ben.userId);
      expect((await ben.prices.prices()).keys, ['almonds']);
      expect(server.prices.reports, isEmpty);
      final stranger = server.as('user-nobody');
      await ben.prices.exchange(stranger, 'user-nobody');
      expect(server.prices.reports, isEmpty);
      await ben.exchange();
      expect(server.prices.reports['p-ben'], hasLength(1));
    });
  });
}
