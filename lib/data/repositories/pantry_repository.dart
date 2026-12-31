import 'package:drift/drift.dart';

import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/nutrition/grams.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_choice.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/shopping/shopping_key.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import 'settings_repository.dart';
import 'shopping_repository.dart';

/// What [PantryRepository.move] did, so Undo can take it back: each old
/// item's id and its copy's.
typedef PantryMove = List<({String from, String to})>;

/// Something to put in the pantry ([PantryRepository.addItems]): what
/// [PantryRepository.addItem] takes.
typedef NewPantryItem = ({
  String name,
  double? quantity,
  String? unit,
  PantryPlace? place,
  Day? addedOn,
});

/// Food you put in a pantry, when, and whether it's [gone] since (used up
/// or thrown out).
typedef PutAway = ({PantryItem item, DateTime at, bool gone});

/// The pantry (2a, D-065): what's at home, added by the owner, and what
/// marking a meal Made takes from it. Several since 5c-3 (D-291): My
/// pantry, and each shared one you're in. Changes to a shared one's food
/// are written here like any other; the outbox takes them up.
class PantryRepository {
  /// [now] is the app's clock (`clockProvider`): the day an item is added
  /// decides its date.
  PantryRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  Day get _today => Day.of(_now());

  static PantryItem itemOf(PantryItemRow r) => PantryItem(
    id: r.id,
    name: r.name,
    key: r.itemKey,
    quantity: r.quantity,
    unit: r.unit,
    left: r.shareLeft,
    place: r.place,
    addedOn: r.addedOn,
    expiresOn: r.expiresOn,
    pantryId: r.sharedPantryId,
    addedBy: r.addedBy,
  );

  SimpleSelectStatement<$PantryItemsTable, PantryItemRow> _live() =>
      _db.select(_db.pantryItems)
        ..where(
          (p) =>
              p.deletedAt.isNull() &
              p.goneAt.isNull() &
              (p.sharedPantryId.isNull() |
                  p.sharedPantryId.isInQuery(myPantriesQuery(_db))),
        )
        // Added in the same millisecond: the order they were added (L-092).
        ..orderBy([
          (p) => OrderingTerm.asc(p.createdAt),
          (p) => OrderingTerm.asc(p.rowId),
        ]);

  /// What's there now, in every pantry you have: not used up, thrown out
  /// or deleted. [PantryChoice.has] picks one pantry's.
  Stream<List<PantryItem>> watchItems() =>
      _live().watch().map((rows) => [for (final r in rows) itemOf(r)]);

  /// Everything you've put in any pantry, gone or not, but not what was
  /// deleted as a mistake: so the shopping list doesn't offer what you
  /// ticked twice (D-460).
  Stream<List<PutAway>> watchPutAway() {
    final p = _db.pantryItems;
    final me = _db.selectOnly(_db.profiles)
      ..addColumns([_db.profiles.id])
      ..where(_db.profiles.isMe.equals(true));
    return (_db.select(p)..where(
          (p) =>
              p.deletedAt.isNull() &
              (p.addedBy.isNull() | p.addedBy.isInQuery(me)),
        ))
        .watch()
        .map(
          (rows) => [
            for (final r in rows)
              (item: itemOf(r), at: r.createdAt, gone: r.goneAt != null),
          ],
        );
  }

  Future<List<PantryItem>> items() async => [
    for (final r in await _live().get()) itemOf(r),
  ];

  // ---------------------------------------------------------------------
  // Which pantry (5c-3, D-290, D-291).

  /// The shared pantries you're in, by name. From the phone's own copy, so
  /// they're there offline too.
  Stream<List<SharedPantryRow>> watchShared() =>
      (_db.select(_db.sharedPantries)
            ..where((p) => p.id.isInQuery(myPantriesQuery(_db)))
            ..orderBy([
              (p) => OrderingTerm.asc(p.name.lower()),
              (p) => OrderingTerm.asc(p.id),
            ]))
          .watch();

  /// The pantries picked on this phone, for your own meals and for each
  /// shared plan.
  Stream<PantryChoices> watchChoices() => _db
      .customSelect(_choicesSql, readsFrom: _choiceTables)
      .watch()
      .map(_choicesOf);

  Future<PantryChoices> choices() async =>
      _choicesOf(await _db.customSelect(_choicesSql).get());

  /// Both halves in one query, so a pick and the pantries it may name
  /// always belong together.
  static const _choicesSql =
      "SELECT 'pick' AS kind, name AS a, value AS b FROM app_settings "
      "WHERE name = '${SettingsRepository.pantryOwn}' "
      "OR name LIKE '${SettingsRepository.pantryPlanPrefix}%' "
      "UNION ALL SELECT 'live', p.id, '' FROM shared_pantries p "
      'JOIN pantry_members m ON m.pantry_id = p.id '
      'JOIN profiles me ON me.id = m.profile_id AND me.is_me = 1 '
      'WHERE p.deleted_at IS NULL AND m.deleted_at IS NULL';

  Set<ResultSetImplementation> get _choiceTables => {
    _db.appSettings,
    _db.sharedPantries,
    _db.pantryMembers,
    _db.profiles,
  };

  static PantryChoices _choicesOf(List<QueryRow> rows) {
    PantryChoice? own;
    final plans = <String, PantryChoice>{};
    final live = <String>{};
    for (final r in rows) {
      final a = r.read<String>('a');
      if (r.read<String>('kind') == 'live') {
        live.add(a);
        continue;
      }
      final pick = PantryChoice.parse(r.read<String>('b'));
      if (pick == null) continue;
      if (a == SettingsRepository.pantryOwn) {
        own = pick;
      } else {
        plans[a.substring(SettingsRepository.pantryPlanPrefix.length)] = pick;
      }
    }
    return PantryChoices(own: own, plans: plans, live: live);
  }

  /// Picks the pantry the shared plan [sharedPlanId] uses on this phone, or
  /// your own meals (null). [choice] null: no pick, so a shared plan uses
  /// the same as your own meals.
  Future<void> pick(String? sharedPlanId, PantryChoice? choice) async {
    final name = SettingsRepository.pantryKey(sharedPlanId);
    if (choice == null) {
      await (_db.delete(
        _db.appSettings,
      )..where((s) => s.name.equals(name))).go();
      return;
    }
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            name: name,
            value: choice.value,
            updatedAt: Value(_now()),
          ),
        );
  }

  /// Moves the items [ids] to My pantry ([toPantryId] null) or a shared
  /// one, as copies: an item's pantry never changes once it's shared, or
  /// the people in the old one would never hear it left (D-291). What
  /// meals took goes with it, so un-marking Made still puts it back.
  Future<PantryMove> move(Iterable<String> ids, String? toPantryId) =>
      _db.transaction(() async {
        final rows =
            await (_db.select(_db.pantryItems)..where(
                  (p) =>
                      p.id.isIn(ids) &
                      p.deletedAt.isNull() &
                      p.goneAt.isNull() &
                      // Not there already. (`= …` is unknown, not false,
                      // for My pantry's null.)
                      (toPantryId == null
                          ? p.sharedPantryId.isNotNull()
                          : p.sharedPantryId.isNull() |
                                p.sharedPantryId.equals(toPantryId).not()),
                ))
                .get();
        final moved = await copyInto(rows, toPantryId);
        final now = _now();
        await (_db.update(
          _db.pantryItems,
        )..where((p) => p.id.isIn([for (final m in moved) m.from]))).write(
          PantryItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
        return moved;
      });

  Future<void> undoMove(PantryMove moved) => _db.transaction(() async {
    final now = _now();
    for (final m in moved) {
      await _write(m.to, PantryItemsCompanion(deletedAt: Value(now)));
      await _write(m.from, const PantryItemsCompanion(deletedAt: Value(null)));
      await _useFrom(m.to, m.from);
    }
  });

  /// Copies [rows] into My pantry (null) or a shared one, with new ids;
  /// what meals took from each now counts for its copy.
  Future<PantryMove> copyInto(
    List<PantryItemRow> rows,
    String? toPantryId,
  ) async {
    final me = toPantryId == null ? null : await _meId();
    final now = _now();
    final out = <({String from, String to})>[];
    for (final r in rows) {
      final id = newId();
      await _db
          .into(_db.pantryItems)
          .insert(
            r
                .toCompanion(false)
                .copyWith(
                  id: Value(id),
                  sharedPantryId: Value(toPantryId),
                  addedBy: Value(me),
                  updatedAt: Value(now),
                  deletedAt: const Value(null),
                ),
          );
      await _useFrom(r.id, id);
      out.add((from: r.id, to: id));
    }
    return out;
  }

  Future<void> _useFrom(String oldId, String newId) =>
      (_db.update(_db.pantryUses)
            ..where((u) => u.itemId.equals(oldId) & u.deletedAt.isNull()))
          .write(PantryUsesCompanion(itemId: Value(newId)));

  /// Everything in My pantry goes into the shared pantry [pantryId], as
  /// the same items. Returns how many.
  Future<int> bringMine(String pantryId) async =>
      (_db.update(_db.pantryItems)..where(
            (p) =>
                p.sharedPantryId.isNull() &
                p.deletedAt.isNull() &
                p.goneAt.isNull(),
          ))
          .write(
            PantryItemsCompanion(
              sharedPantryId: Value(pantryId),
              addedBy: Value(await _meId()),
              updatedAt: Value(_now()),
            ),
          );

  Future<String> _meId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).id;

  // ---------------------------------------------------------------------
  // Adding.

  /// Adds one line the owner typed ("2 lb chicken thighs", "milk", "a
  /// dozen eggs"). Returns its id, or null for a blank line.
  Future<String?> add(String text, {String? pantryId}) async {
    final t = typedItem(text);
    if (t == null) return null;
    return addItem(
      t.name,
      quantity: t.quantity,
      unit: t.unit,
      pantryId: pantryId,
    );
  }

  /// Adds [name] with an amount: from a typed line, a shopping list item
  /// (D-065) or a receipt (D-067). Its place and date come from the
  /// storage rules, unless [place] is given (the list said to freeze it).
  /// [addedOn] is the day it was bought (a receipt's day), else today.
  /// [pantryId]: the shared pantry it goes in; null: My pantry.
  Future<String> addItem(
    String name, {
    double? quantity,
    String? unit,
    PantryPlace? place,
    Day? addedOn,
    String? pantryId,
  }) async {
    final key = keyOf(name);
    place ??= placeFor(key, unit: unit, name: name);
    final today = addedOn ?? _today;
    final id = newId();
    await _db
        .into(_db.pantryItems)
        .insert(
          PantryItemsCompanion.insert(
            id: Value(id),
            name: name,
            itemKey: key,
            quantity: Value(quantity != null && quantity > 0 ? quantity : null),
            unit: Value(quantity != null && quantity > 0 ? unit : null),
            place: place,
            addedOn: today,
            expiresOn: Value(
              keepsUntil(key, place, today, unit: unit, name: name),
            ),
            sharedPantryId: Value(pantryId),
            addedBy: Value(pantryId == null ? null : await _meId()),
          ),
        );
    return id;
  }

  /// Adds [items] together, to My pantry or the shared one [pantryId];
  /// returns their ids, for Undo ([deleteAll]).
  Future<List<String>> addItems(
    List<NewPantryItem> items, {
    String? pantryId,
  }) => _db.transaction(
    () async => [
      for (final i in items)
        await addItem(
          i.name,
          quantity: i.quantity,
          unit: i.unit,
          place: i.place,
          addedOn: i.addedOn,
          pantryId: pantryId,
        ),
    ],
  );

  /// The shopping key an item is stored and found by.
  static String keyOf(String name) {
    final keys = shoppingKeys(name);
    return keys.isNotEmpty ? keys.first : name.trim().toLowerCase();
  }

  // ---------------------------------------------------------------------
  // Changing and removing.

  /// How much is left, as a share (the sheet's chips).
  Future<void> setLeft(String id, double left) =>
      _write(id, PantryItemsCompanion(shareLeft: Value(left.clamp(0, 1))));

  /// Moves an item (D-065): into the freezer its date goes; out of it, it
  /// gets a fresh one from today.
  Future<void> setPlace(String id, PantryPlace place) =>
      _db.transaction(() async {
        final r = await _row(id);
        if (r == null || r.place == place) return;
        final Day? until;
        if (place == PantryPlace.freezer) {
          until = null;
        } else if (r.place == PantryPlace.freezer) {
          until = keepsUntil(
            r.itemKey,
            place,
            _today,
            unit: r.unit,
            name: r.name,
          );
        } else {
          until = r.expiresOn;
        }
        await _write(
          id,
          PantryItemsCompanion(place: Value(place), expiresOn: Value(until)),
        );
      });

  /// The last day it's good on; null: no date.
  Future<void> setExpiry(String id, Day? day) =>
      _write(id, PantryItemsCompanion(expiresOn: Value(day)));

  /// Puts back how much was left, the place and the date [before] had
  /// (Undo after the item's sheet).
  Future<void> revert(PantryItem before) => _write(
    before.id,
    PantryItemsCompanion(
      shareLeft: Value(before.left),
      place: Value(before.place),
      expiresOn: Value(before.expiresOn),
    ),
  );

  /// Used up or thrown out (the swipes, D-065). [restoreGone] undoes it.
  Future<void> markGone(Iterable<String> ids, PantryGone reason) async {
    final now = _now();
    await (_db.update(_db.pantryItems)..where((p) => p.id.isIn(ids))).write(
      PantryItemsCompanion(
        goneAt: Value(now),
        goneReason: Value(reason),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> restoreGone(Iterable<String> ids) async {
    await (_db.update(_db.pantryItems)..where((p) => p.id.isIn(ids))).write(
      PantryItemsCompanion(
        goneAt: const Value(null),
        goneReason: const Value(null),
        updatedAt: Value(_now()),
      ),
    );
  }

  /// Added by mistake: soft delete; [restore] undoes it.
  Future<void> delete(String id) =>
      _write(id, PantryItemsCompanion(deletedAt: Value(_now())));

  Future<void> deleteAll(Iterable<String> ids) => _db.transaction(() async {
    for (final id in ids) {
      await delete(id);
    }
  });

  Future<void> restore(String id) =>
      _write(id, const PantryItemsCompanion(deletedAt: Value(null)));

  Future<PantryItemRow?> _row(String id) => (_db.select(
    _db.pantryItems,
  )..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<void> _write(String id, PantryItemsCompanion c) => (_db.update(
    _db.pantryItems,
  )..where((p) => p.id.equals(id))).write(c.copyWith(updatedAt: Value(_now())));

  // ---------------------------------------------------------------------
  // Meals (D-065).

  /// Takes what the cooked meal [mealId] used off the pantry, and records
  /// it for [putBackFor]. Nothing for a meal that isn't cooked from a
  /// recipe. `PlanRepository.setStatus` calls it, in its transaction.
  Future<void> takeFor(String mealId) async {
    final meal = await (_db.select(
      _db.plannedMeals,
    )..where((m) => m.id.equals(mealId))).getSingleOrNull();
    final recipeId = meal?.recipeId;
    if (meal == null || meal.mode != MealMode.cook || recipeId == null) {
      return;
    }
    // A shared dish's food comes from the pantry of whoever makes it.
    if (meal.sharedPlanId != null && meal.claimedBy != await _meId()) return;
    // The pantry its plan uses on this phone (D-279, D-290).
    final pantry = (await choices()).forPlan(meal.sharedPlanId);
    if (pantry.isNone) return;
    final recipe = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(recipeId))).getSingleOrNull();
    if (recipe == null) return;
    final lines =
        await (_db.select(_db.recipeIngredients)
              ..where((i) => i.recipeId.equals(recipeId))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    final items = [
      for (final i in await this.items())
        if (pantry.has(i)) i,
    ];
    final byId = {for (final i in items) i.id: i};
    final takes = takesFor([
      for (final l in lines) ShoppingRepository.sourceOf(meal, recipe, l),
    ], items);
    final now = _now();
    for (final t in takes) {
      final before = byId[t.itemId]!.left;
      await _write(
        t.itemId,
        PantryItemsCompanion(
          shareLeft: Value(t.finished ? 0 : (before - t.taken).clamp(0, 1)),
          goneAt: t.finished ? Value(now) : const Value.absent(),
          goneReason: t.finished
              ? const Value(PantryGone.used)
              : const Value.absent(),
        ),
      );
      await _db
          .into(_db.pantryUses)
          .insert(
            PantryUsesCompanion.insert(
              mealId: mealId,
              itemId: t.itemId,
              taken: t.taken,
              finished: Value(t.finished),
            ),
          );
    }
  }

  /// The meal [mealId] took its food already and is now for more or fewer:
  /// takes what it uses now instead (D-455). One that took nothing (none
  /// was at home then) still takes nothing.
  Future<void> takeAgainFor(String mealId) async {
    if (!await tookFor(mealId)) return;
    await putBackFor(mealId);
    await takeFor(mealId);
  }

  /// The made meal [mealId] was deleted and is back: takes its food again if
  /// deleting it had put that back. One that never took any still doesn't,
  /// whatever was bought since (D-455).
  Future<void> restoredFor(String mealId) async {
    if (await tookFor(mealId)) return;
    final before =
        await (_db.select(_db.pantryUses)
              ..where((u) => u.mealId.equals(mealId))
              ..limit(1))
            .get();
    if (before.isNotEmpty) await takeFor(mealId);
  }

  /// Whether what [mealId] used is off the pantry.
  Future<bool> tookFor(String mealId) async =>
      (await (_db.select(_db.pantryUses)
                ..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())
                ..limit(1))
              .get())
          .isNotEmpty;

  /// Puts back what [takeFor] took for [mealId] (the meal is no longer
  /// made). An item it used up comes back, unless it was thrown out since.
  Future<void> putBackFor(String mealId) async {
    final uses = await (_db.select(
      _db.pantryUses,
    )..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).get();
    final now = _now();
    final live = (await choices()).live;
    for (final u in uses) {
      final r = await _row(u.itemId);
      if (r == null) continue;
      // A pantry you've left: its food isn't yours to change any more.
      final shared = r.sharedPantryId;
      if (shared != null && !live.contains(shared)) continue;
      final back = u.finished && r.goneReason == PantryGone.used;
      await _write(
        u.itemId,
        PantryItemsCompanion(
          shareLeft: Value((r.shareLeft + u.taken).clamp(0, 1)),
          goneAt: back ? const Value(null) : const Value.absent(),
          goneReason: back ? const Value(null) : const Value.absent(),
        ),
      );
    }
    if (uses.isEmpty) return;
    await (_db.update(
      _db.pantryUses,
    )..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).write(
      PantryUsesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }
}

/// A line typed as the owner would say it ("2 lb chicken thighs", "milk",
/// "a dozen eggs") read as a name and an amount; null for a blank line.
({String name, double? quantity, String? unit})? typedItem(String text) {
  final t = typedAmount(text.trim());
  if (t.isEmpty) return null;
  final parsed = parseIngredientLine(t);
  if (parsed is IngredientLine && parsed.name.trim().isNotEmpty) {
    var (name, unit) = (parsed.name.trim(), parsed.unit);
    if (unit == null && parsed.quantity != null) {
      // "1 large bunch thyme": the unit the parser left in the name.
      final split = splitUnitFromName(name);
      if (split?.unit case final u?) {
        (name, unit) = (split!.name, u);
      }
    }
    return (name: name, quantity: parsed.quantity, unit: unit);
  }
  return (name: t, quantity: null, unit: null);
}

/// A typed line with its amount in words made a number: "a dozen eggs" →
/// "12 eggs", "2 dozen eggs" → "24 eggs", "an onion" → "1 onion" (but "a
/// little milk" stays as it is).
String typedAmount(String text) {
  final dozen = RegExp(
    r'^(?:(\d+(?:\.\d+)?)\s+|an?\s+)?dozen\s+(?:of\s+)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (dozen != null) {
    final n = double.parse(dozen[1] ?? '1') * 12;
    final count = n == n.roundToDouble() ? '${n.round()}' : '$n';
    return '$count ${text.substring(dozen.end)}';
  }
  final article = RegExp(
    r'^an?\s+(?!(?:little|few|bit|lot|couple|some)\b)',
    caseSensitive: false,
  ).firstMatch(text);
  if (article != null) return '1 ${text.substring(article.end)}';
  return text;
}
