import 'package:drift/drift.dart';

import '../../domain/body/weight.dart';
import '../../domain/planner/day.dart';
import '../db/database.dart';

/// Weigh-ins (3c, D-102): one live row a day.
class WeightRepository {
  WeightRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  SimpleSelectStatement<$WeightLogTable, WeightRow> _live() =>
      _db.select(_db.weightLog)..where((w) => w.deletedAt.isNull());

  static WeighIn _of(WeightRow r) => WeighIn(r.day, r.grams);

  /// Every weigh-in, oldest first.
  Stream<List<WeighIn>> watchAll() =>
      (_live()..orderBy([
            (w) => OrderingTerm.asc(w.day),
            (w) => OrderingTerm.asc(w.createdAt),
          ]))
          .watch()
          .map((rows) => [for (final r in rows) _of(r)]);

  Future<List<WeighIn>> all() async => [
    for (final r
        in await (_live()..orderBy([(w) => OrderingTerm.asc(w.day)])).get())
      _of(r),
  ];

  Future<WeighIn?> on(Day day) async {
    final r = await (_live()..where((w) => w.day.equalsValue(day)))
        .getSingleOrNull();
    return r == null ? null : _of(r);
  }

  /// Saves [grams] as [day]'s weight, in place of any it had. Returns what
  /// [undoSet] needs: the new row and the one it replaced.
  Future<WeightChange> set(
    Day day,
    int grams, {
    WeightSource source = WeightSource.app,
  }) => _db.transaction(() async {
    final old = await _removeDay(day);
    final id = newId();
    await _db
        .into(_db.weightLog)
        .insert(
          WeightLogCompanion.insert(
            id: Value(id),
            day: day,
            grams: grams,
            source: Value(source),
          ),
        );
    return WeightChange(added: id, removed: old);
  });

  /// Deletes [day]'s weigh-in (soft).
  Future<WeightChange> delete(Day day) =>
      _db.transaction(() async => WeightChange(removed: await _removeDay(day)));

  /// Puts back what [set] or [delete] changed.
  Future<void> undo(WeightChange c) => _db.transaction(() async {
    final now = _now();
    if (c.added case final id?) {
      await (_db.update(_db.weightLog)..where((w) => w.id.equals(id))).write(
        WeightLogCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    }
    if (c.removed case final id?) {
      await (_db.update(_db.weightLog)..where((w) => w.id.equals(id))).write(
        WeightLogCompanion(deletedAt: const Value(null), updatedAt: Value(now)),
      );
    }
  });

  /// Soft-deletes [day]'s live row; its id, or null.
  Future<String?> _removeDay(Day day) async {
    final rows = await (_live()..where((w) => w.day.equalsValue(day))).get();
    final now = _now();
    for (final r in rows) {
      await (_db.update(_db.weightLog)..where((w) => w.id.equals(r.id))).write(
        WeightLogCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    }
    return rows.isEmpty ? null : rows.last.id;
  }
}

/// What a save or delete changed, for Undo.
class WeightChange {
  const WeightChange({this.added, this.removed});

  final String? added;
  final String? removed;
}
