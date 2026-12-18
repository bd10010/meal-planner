import 'package:drift/drift.dart';

import '../../domain/planner/day.dart';
import '../db/database.dart';

/// The phone's settings (`app_settings`, D-065), by name.
class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  /// The day "Count meals as made" was turned on (D-065); absent: off.
  static const autoMadeSince = 'auto_made_since';

  /// When "Count meals as made" was turned on, or null while it's off.
  Stream<Day?> watchAutoMadeSince() =>
      (_db.select(_db.appSettings)..where((s) => s.name.equals(autoMadeSince)))
          .watchSingleOrNull()
          .map((r) => r == null ? null : Day.parse(r.value));

  Future<Day?> autoMadeSinceDay() async {
    final r = await (_db.select(
      _db.appSettings,
    )..where((s) => s.name.equals(autoMadeSince))).getSingleOrNull();
    return r == null ? null : Day.parse(r.value);
  }

  /// Turns "Count meals as made" on from [day], or off (null).
  Future<void> setAutoMadeSince(Day? day) async {
    if (day == null) {
      await (_db.delete(
        _db.appSettings,
      )..where((s) => s.name.equals(autoMadeSince))).go();
      return;
    }
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            name: autoMadeSince,
            value: day.iso,
            updatedAt: Value(DateTime.now()),
          ),
        );
  }
}
