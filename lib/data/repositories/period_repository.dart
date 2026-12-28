import 'package:drift/drift.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../db/database.dart';
import 'plan_repository.dart';
import 'shopping_repository.dart';

/// A period would share days with [other]: periods never overlap (D-040).
class PeriodOverlap implements Exception {
  PeriodOverlap(this.other);

  final ShoppingPeriod other;

  @override
  String toString() => 'PeriodOverlap($other)';
}

/// What a change to a period did, so Undo ([PeriodRepository.undo]) can
/// put it back: the period as it was ([before]), and the meals deleted
/// with the change ([mealIds]).
class PeriodEdit {
  const PeriodEdit(this.before, this.mealIds);

  final ShoppingPeriod before;
  final List<String> mealIds;
}

/// Shopping periods (1c2, D-040): spans of days the owner makes, each
/// shopped for on its first. A meal belongs to the period its day is in;
/// the shopping list's ticks and hand-added items belong to the period
/// ending on their `tripEnd`.
class PeriodRepository {
  PeriodRepository(this._db, this._plans);

  final AppDatabase _db;
  final PlanRepository _plans;

  /// Every period, by start.
  Stream<List<ShoppingPeriod>> watchPeriods() => _query().watch().map(_toAll);

  /// The same, once (for screens that await it, L-028).
  Future<List<ShoppingPeriod>> periods() => _query().get().then(_toAll);

  SimpleSelectStatement<$ShoppingPeriodsTable, ShoppingPeriodRow> _query() =>
      _db.select(_db.shoppingPeriods)
        ..where((p) => p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm.asc(p.startDay)]);

  static List<ShoppingPeriod> _toAll(List<ShoppingPeriodRow> rows) => [
    for (final r in rows) ShoppingPeriod(r.id, r.startDay, r.endDay),
  ];

  /// Adds the period [start]…[end]. Throws [PeriodOverlap] if another
  /// period has any of its days.
  Future<ShoppingPeriod> addPeriod(Day start, Day end) =>
      _db.transaction(() async {
        await _check(start, end);
        final row = await _db
            .into(_db.shoppingPeriods)
            .insertReturning(
              ShoppingPeriodsCompanion.insert(startDay: start, endDay: end),
            );
        await ShoppingRepository(_db).takeOverShared(PlanPeriod(start, end));
        return ShoppingPeriod(row.id, row.startDay, row.endDay);
      });

  /// Gives the period [id] new dates. Meals on days it no longer covers
  /// are deleted (with the leftovers made from them), and the shopping
  /// list's ticks and items move with its last day. Throws
  /// [PeriodOverlap] if another period has any of the new days.
  Future<PeriodEdit> changeDates(String id, Day start, Day end) =>
      _db.transaction(() async {
        final before = await _period(id);
        await _check(start, end, exceptId: id);
        final outside = [
          for (final m in await _meals(before.start, before.end))
            if (m.day.isBefore(start) || m.day.isAfter(end)) m.id,
        ];
        final deleted = await _plans.deleteMeals(outside);
        await _write(
          id,
          ShoppingPeriodsCompanion(startDay: Value(start), endDay: Value(end)),
        );
        await _moveItems(before.end, end);
        await ShoppingRepository(_db).takeOverShared(PlanPeriod(start, end));
        return PeriodEdit(before, deleted);
      });

  /// Deletes the period [id] and every meal in it. The shopping list's
  /// unticked hand-added items carry over to the next period, as they do
  /// from any period that's over.
  Future<PeriodEdit> deletePeriod(String id) => _db.transaction(() async {
    final before = await _period(id);
    final deleted = await _plans.deleteMeals([
      for (final m in await _meals(before.start, before.end)) m.id,
    ]);
    await _write(
      id,
      ShoppingPeriodsCompanion(deletedAt: Value(DateTime.now())),
    );
    return PeriodEdit(before, deleted);
  });

  /// Undoes [changeDates] or [deletePeriod]: the period gets its old dates
  /// back (and comes back if deleted), and so do its meals. Throws
  /// [PeriodOverlap] if another period has taken some of its days since.
  Future<void> undo(PeriodEdit edit) => _db.transaction(() async {
    final b = edit.before;
    final now = await (_db.select(
      _db.shoppingPeriods,
    )..where((p) => p.id.equals(b.id))).getSingle();
    await _check(b.start, b.end, exceptId: b.id);
    await _write(
      b.id,
      ShoppingPeriodsCompanion(
        startDay: Value(b.start),
        endDay: Value(b.end),
        deletedAt: const Value(null),
      ),
    );
    await _moveItems(now.endDay, b.end);
    await _plans.restoreMeals(edit.mealIds);
  });

  Future<void> _check(Day start, Day end, {String? exceptId}) async {
    if (end.isBefore(start) || end.difference(start) >= maxPeriodDays) {
      throw ArgumentError('A period is 1 to $maxPeriodDays days long');
    }
    final other = overlapping(await periods(), start, end, exceptId: exceptId);
    if (other != null) throw PeriodOverlap(other);
  }

  Future<ShoppingPeriod> _period(String id) async {
    final r = await (_db.select(
      _db.shoppingPeriods,
    )..where((p) => p.id.equals(id))).getSingle();
    return ShoppingPeriod(r.id, r.startDay, r.endDay);
  }

  /// The days of [period]'s meals (one per meal), so Change dates can say
  /// how many it would delete.
  Future<List<Day>> mealDays(ShoppingPeriod period) async => [
    for (final m in await _meals(period.start, period.end)) m.day,
  ];

  /// Your own dishes: changing or clearing a period never touches a
  /// shared plan's (PLAN_5c1).
  Future<List<PlannedMeal>> _meals(Day from, Day to) =>
      (_db.select(_db.plannedMeals)..where(
            (m) =>
                m.deletedAt.isNull() &
                m.day.isBetweenValues(from.iso, to.iso) &
                m.sharedPlanId.isNull(),
          ))
          .get();

  /// Ticks and hand-added items belong to the period ending on their
  /// `tripEnd`, so they follow its last day.
  Future<void> _moveItems(Day from, Day to) async {
    if (from == to) return;
    await (_db.update(
      _db.shoppingItems,
    )..where((t) => t.tripEnd.equals(from.iso))).write(
      ShoppingItemsCompanion(
        tripEnd: Value(to),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> _write(String id, ShoppingPeriodsCompanion c) =>
      (_db.update(_db.shoppingPeriods)..where((p) => p.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );
}
