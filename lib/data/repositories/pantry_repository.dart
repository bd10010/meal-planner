import 'package:drift/drift.dart';

import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/nutrition/grams.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/shopping/shopping_key.dart';
import '../db/database.dart';
import 'shopping_repository.dart';

/// The pantry (2a, D-065): what's at home, added by the owner, and what
/// marking a meal Made takes from it.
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
  );

  SimpleSelectStatement<$PantryItemsTable, PantryItemRow> _live() =>
      _db.select(_db.pantryItems)
        ..where((p) => p.deletedAt.isNull() & p.goneAt.isNull())
        // Added in the same millisecond: the order they were added (L-092).
        ..orderBy([
          (p) => OrderingTerm.asc(p.createdAt),
          (p) => OrderingTerm.asc(p.rowId),
        ]);

  /// What's at home now: not used up, thrown out or deleted.
  Stream<List<PantryItem>> watchItems() =>
      _live().watch().map((rows) => [for (final r in rows) itemOf(r)]);

  Future<List<PantryItem>> items() async => [
    for (final r in await _live().get()) itemOf(r),
  ];

  // ---------------------------------------------------------------------
  // Adding.

  /// Adds one line the owner typed ("2 lb chicken thighs", "milk", "a
  /// dozen eggs"). Returns its id, or null for a blank line.
  Future<String?> add(String text) async {
    final t = typedItem(text);
    if (t == null) return null;
    return addItem(t.name, quantity: t.quantity, unit: t.unit);
  }

  /// Adds [name] with an amount: from a typed line, a shopping list item
  /// (D-065) or a receipt (D-067). Its place and date come from the
  /// storage rules, unless [place] is given (the list said to freeze it).
  /// [addedOn] is the day it was bought (a receipt's day), else today.
  Future<String> addItem(
    String name, {
    double? quantity,
    String? unit,
    PantryPlace? place,
    Day? addedOn,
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
          ),
        );
    return id;
  }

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
    if (meal.sharedPlanId != null) {
      final me = await (_db.select(
        _db.profiles,
      )..where((p) => p.isMe.equals(true))).getSingle();
      if (meal.claimedBy != me.id) return;
    }
    final recipe = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(recipeId))).getSingleOrNull();
    if (recipe == null) return;
    final lines =
        await (_db.select(_db.recipeIngredients)
              ..where((i) => i.recipeId.equals(recipeId))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get();
    final items = await this.items();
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

  /// Puts back what [takeFor] took for [mealId] (the meal is no longer
  /// made). An item it used up comes back, unless it was thrown out since.
  Future<void> putBackFor(String mealId) async {
    final uses = await (_db.select(
      _db.pantryUses,
    )..where((u) => u.mealId.equals(mealId) & u.deletedAt.isNull())).get();
    final now = _now();
    for (final u in uses) {
      final r = await _row(u.itemId);
      if (r == null) continue;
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
