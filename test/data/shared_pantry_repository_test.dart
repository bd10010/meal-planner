import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/pantry/pantry_choice.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Shared pantries (5c-3, D-290, D-291) on two phones and the fake
/// server: Ben's and Sam's "Apartment".
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late Phone ben, sam;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'user-sam');
    await ben.signIn('Ben');
    await sam.signIn('Sam');
  });
  tearDown(() async {
    await ben.close();
    await sam.close();
  });

  Future<void> both() async {
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    await ben.sync.syncNow();
  }

  /// The names in a pantry (null: My pantry) on [phone].
  Future<List<String>> foodIn(Phone phone, String? pantry) async => [
    for (final i in await phone.pantry.items())
      if (i.pantryId == pantry) i.name,
  ];

  Future<PantryItem> item(Phone phone, String id) async =>
      (await phone.pantry.items()).firstWhere((i) => i.id == id);

  test('Ben makes Apartment and brings the food; Sam joins and sees it, who '
      'added it, and how long it keeps', () async {
    final milk = (await ben.pantry.add('1 gallon milk'))!;
    await ben.pantry.setLeft(milk, 0.5);
    final own = (await sam.pantry.add('yogurt'))!;
    final flat = await apartment(server, ben, sam, bringMine: true);

    expect(await foodIn(ben, null), isEmpty);
    expect(await foodIn(sam, flat), ['milk']);
    final here = await item(ben, milk), there = await item(sam, milk);
    expect(
      (there.quantity, there.unit, there.left, there.place, there.addedOn),
      (here.quantity, here.unit, 0.5, here.place, here.addedOn),
    );
    expect(here.expiresOn, isNotNull);
    expect(there.expiresOn, here.expiresOn);
    expect((there.key, there.addedBy), ('milk', 'p-ben'));
    // Sam's own stays Sam's, and never goes up.
    expect(await foodIn(sam, null), ['yogurt']);
    expect(server.row('pantry_items', own), isNull);
    expect(await sam.outboxCount(), 0);

    final people = await sam.pantries.watchPeople(flat).first;
    expect(
      [for (final p in people) (p.name, p.isMe)],
      [('Sam', true), ('Ben', false)],
    );
    expect((await sam.pantry.watchShared().first).single.name, 'Apartment');
  });

  test('what one uses up, throws out, deletes, dates or brings back changes '
      'on the other phone', () async {
    final flat = await apartment(server, ben, sam);
    final eggs = (await sam.pantry.add('12 eggs', pantryId: flat))!;
    final rice = (await sam.pantry.add('rice', pantryId: flat))!;
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect(await foodIn(ben, flat), ['eggs', 'rice']);
    expect((await item(ben, eggs)).addedBy, 'p-sam');

    await ben.pantry.setLeft(eggs, 0.25);
    await ben.pantry.setExpiry(rice, sat9);
    await both();
    expect((await item(sam, eggs)).quantityLeft, 3);
    expect((await item(sam, rice)).expiresOn, sat9);

    await ben.pantry.markGone([eggs], PantryGone.thrownOut);
    await ben.pantry.delete(rice);
    await both();
    expect(await foodIn(sam, flat), isEmpty);
    expect(server.row('pantry_items', eggs)!['gone_reason'], 'thrownOut');

    await ben.pantry.restoreGone([eggs]);
    await ben.pantry.restore(rice);
    await both();
    expect(await foodIn(sam, flat), ['eggs', 'rice']);
  });

  test('offline, changes wait on the phone and go up later; a waiting change '
      "isn't overwritten by a pull", () async {
    final flat = await apartment(server, ben, sam);
    final eggs = (await ben.pantry.add('12 eggs', pantryId: flat))!;
    await both();

    server.offline = true;
    await sam.pantry.setLeft(eggs, 0.5);
    await sam.sync.syncNow();
    expect((await item(sam, eggs)).left, 0.5);
    expect(await sam.outboxCount(), 1);
    await expectLater(
      sam.pantries.leave(flat),
      throwsA(isA<SharedPlanException>()),
    );
    expect(await foodIn(sam, flat), ['eggs'], reason: 'still in it');

    server.offline = false;
    await ben.pantry.setLeft(eggs, 0.75);
    await ben.sync.syncNow();
    await sam.sync.pullOnly();
    expect((await item(sam, eggs)).left, 0.5);
    await both();
    expect((await item(ben, eggs)).left, 0.5);
  });

  test('Ben, who made it, leaves: the food stays for Sam and goes from '
      "Ben's phone; joining again brings it back (D-290)", () async {
    await ben.pantry.add('milk');
    final flat = await apartment(server, ben, sam, bringMine: true);
    final cheese = (await ben.pantry.add('cheese'))!;
    await ben.pantry.pick(null, PantryChoice.shared(flat));
    // A change not sent yet goes up before Ben leaves.
    await ben.pantry.add('butter', pantryId: flat);

    await ben.pantries.leave(flat);
    expect(await foodIn(ben, flat), isEmpty);
    expect(await foodIn(ben, null), ['cheese']);
    expect((await ben.pantry.choices()).own, PantryChoice.mine);
    expect(await ben.outboxCount(), 0);
    await ben.sync.syncNow();
    await sam.sync.syncNow();
    expect(await foodIn(sam, flat), ['milk', 'butter']);
    expect((await sam.pantries.watchPeople(flat).first).single.name, 'Sam');

    // Ben hears nothing more of it, and can't change it.
    await sam.pantry.add('jam', pantryId: flat);
    await sam.sync.syncNow();
    await ben.sync.syncNow();
    expect(await foodIn(ben, flat), isEmpty);

    await ben.pantries.join(pantryCode(server, flat));
    expect(await foodIn(ben, flat), ['milk', 'butter', 'jam']);
    expect((await ben.pantry.choices()).own, PantryChoice.shared(flat));
    expect((await item(ben, cheese)).pantryId, isNull);
  });

  test('the last one in it can only stop sharing: the food moves to My '
      'pantry; Undo puts it back', () async {
    final flat = await apartment(server, ben, sam);
    final milk = (await ben.pantry.add('milk', pantryId: flat))!;
    final gone = (await ben.pantry.add('old fish', pantryId: flat))!;
    await ben.pantry.markGone([gone], PantryGone.thrownOut);
    await both();
    await expectLater(
      ben.pantries.stopSharing(flat),
      throwsA(
        isA<SharedPlanException>().having(
          (e) => e.message,
          'message',
          contains('Someone else is in it'),
        ),
      ),
    );
    expect(await foodIn(ben, flat), ['milk'], reason: 'nothing moved');
    expect(await foodIn(ben, null), isEmpty);

    await sam.pantries.leave(flat);
    await expectLater(
      ben.pantries.leave(flat),
      throwsA(isA<SharedPlanException>()),
    );
    final moved = await ben.pantries.stopSharing(flat);
    expect(await foodIn(ben, null), ['milk']);
    expect(await foodIn(ben, flat), isEmpty);
    expect(await ben.pantry.watchShared().first, isEmpty);
    await ben.sync.syncNow();
    expect(await foodIn(ben, null), ['milk'], reason: 'a sync changes nothing');
    await expectLater(
      sam.pantries.join(pantryCode(server, flat)),
      throwsA(isA<SharedPlanException>()),
      reason: 'its code is dead',
    );

    await ben.pantries.undoStopSharing(flat, moved);
    expect(await foodIn(ben, null), isEmpty);
    expect(await foodIn(ben, flat), ['milk']);
    expect((await item(ben, milk)).pantryId, flat);
    expect(server.row('pantry_items', milk)!['deleted_at'], isNull);
  });

  test('moving an item: it goes from the pantry on both phones and is in the '
      'other; Undo reverses it', () async {
    final flat = await apartment(server, ben, sam);
    final jam = (await ben.pantry.add('jam', pantryId: flat))!;
    await both();

    final out = await ben.pantry.move([jam], null);
    await both();
    expect(await foodIn(ben, null), ['jam']);
    expect(await foodIn(sam, flat), isEmpty);
    expect((await item(ben, out.single.to)).addedBy, isNull);

    await ben.pantry.undoMove(out);
    await both();
    expect(await foodIn(ben, null), isEmpty);
    expect(await foodIn(sam, flat), ['jam']);

    // To the pantry it's already in: nothing.
    expect(await ben.pantry.move([jam], flat), isEmpty);
    final oats = (await sam.pantry.add('oats'))!;
    await sam.pantry.move([oats], flat);
    await both();
    expect(await foodIn(ben, flat), ['jam', 'oats']);
    expect(await foodIn(sam, null), isEmpty);
  });

  test('renaming, by anyone in it', () async {
    final flat = await apartment(server, ben, sam);
    await sam.pantries.rename(flat, '  Flat 4 ');
    await ben.sync.syncNow();
    expect((await ben.pantry.watchShared().first).single.name, 'Flat 4');
  });

  group('which pantry a meal uses (D-279, D-290)', () {
    late String flat, chili;

    setUp(() async {
      flat = await apartment(server, ben, sam);
      chili = await ben.recipe('Chili', lines: ['2 onions']);
      // The parsed amounts the pantry works with.
      await ben.db.customStatement(
        "UPDATE recipe_ingredients SET name = 'onion', quantity = 2",
      );
      await ben.pantry.add('4 onions');
      await ben.pantry.add('4 onions', pantryId: flat);
    });

    Future<(double, double)> onions() async {
      final all = await ben.pantry.items();
      double left(String? p) =>
          all.where((i) => i.pantryId == p).single.quantityLeft!;
      return (left(null), left(flat));
    }

    Future<String> own() => ben.plans.addMeal(
      day: sat9,
      slot: MealSlot.lunch,
      recipeId: chili,
      servings: 2,
      people: 2,
    );

    test('your own meals take from My pantry, then from the one picked, then '
        'from none', () async {
      final meal = await own();
      await ben.plans.setStatus(meal, MealStatus.made);
      expect(await onions(), (2, 4));
      await ben.plans.setStatus(meal, MealStatus.planned);
      expect(await onions(), (4, 4));

      await ben.pantry.pick(null, PantryChoice.shared(flat));
      await ben.plans.setStatus(meal, MealStatus.made);
      expect(await onions(), (4, 2));
      // Picked another since: what was taken goes back where it came from.
      await ben.pantry.pick(null, PantryChoice.none);
      await ben.plans.setStatus(meal, MealStatus.planned);
      expect(await onions(), (4, 4));
      await ben.plans.setStatus(meal, MealStatus.made);
      expect(await onions(), (4, 4));
    });

    test('a shared plan uses its own pick, else the same as your own '
        "meals; the other person's phone has its own", () async {
      final plan = await gameNight(server, ben, sam);
      await both(); // Ben's phone hears Sam joined: 2 people.
      final dish = await ben.sharedDish(plan, sat9, chili);
      await ben.shared.claim([dish]);
      await ben.pantry.pick(plan, PantryChoice.shared(flat));
      await ben.plans.setStatus(dish, MealStatus.made);
      expect(await onions(), (4, 2));
      await ben.plans.setStatus(dish, MealStatus.planned);
      await ben.pantry.pick(plan, null);
      await ben.plans.setStatus(dish, MealStatus.made);
      expect(await onions(), (2, 4));

      await both();
      expect((await sam.pantry.choices()).picked(plan), isFalse);
    });

    test(
      "un-marking a meal after leaving doesn't touch the pantry's food",
      () async {
        await ben.pantry.pick(null, PantryChoice.shared(flat));
        final meal = await own();
        await ben.plans.setStatus(meal, MealStatus.made);
        await ben.pantries.leave(flat);
        await ben.plans.setStatus(meal, MealStatus.planned);
        expect(await ben.outboxCount(), 0);
        await sam.sync.syncNow();
        expect((await sam.pantry.items()).single.quantityLeft, 2);
      },
    );

    test('moved food still gets back what a meal took', () async {
      final meal = await own();
      await ben.plans.setStatus(meal, MealStatus.made);
      final mine = (await ben.pantry.items())
          .where((i) => i.pantryId == null)
          .single;
      final moved = await ben.pantry.move([mine.id], flat);
      await ben.plans.setStatus(meal, MealStatus.planned);
      expect((await item(ben, moved.single.to)).quantityLeft, 4);
    });
  });
}
