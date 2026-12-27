import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/db/database.dart';
import 'package:meal_planner/data/repositories/settings_repository.dart';
import 'package:meal_planner/data/repositories/weight_repository.dart';
import 'package:meal_planner/domain/body/targets.dart';
import 'package:meal_planner/domain/body/weight.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/services/weigh_in_alerts.dart';
import 'package:meal_planner/services/weigh_in_buttons.dart';

import '../helpers.dart';

/// Records what the weigh-in service was asked to do.
class FakeWeighInAlerts implements WeighInAlerts {
  final synced = <(List<DateTime>, WeightUnit)>[];
  final asked = <String>[];
  final saved = <(String, String?)>[];
  final replaced = <int?>[];

  @override
  Future<void> sync(List<DateTime> times, WeightUnit unit) async =>
      synced.add((times, unit));

  @override
  Future<void> askAgain(String typed, WeightUnit unit, {int? id}) async {
    asked.add(typed);
    replaced.add(id);
  }

  @override
  Future<void> showSaved(String weight, String? change, {int? id}) async {
    saved.add((weight, change));
    replaced.add(id);
  }
}

void main() {
  late AppDatabase db;
  late WeightRepository repo;
  final day = Day(2026, 12, 20);
  setUp(() {
    db = testDatabase();
    repo = WeightRepository(db);
  });
  tearDown(() => db.close());

  test(
    'one weigh-in a day: another replaces it, Undo brings it back',
    () async {
      await repo.set(day.add(-1), 80000);
      await repo.set(day, 79800);
      final change = await repo.set(day, 79500);
      expect(await repo.all(), [
        WeighIn(day.add(-1), 80000),
        WeighIn(day, 79500),
      ]);
      expect(await repo.on(day), WeighIn(day, 79500));

      await repo.undo(change);
      expect(await repo.on(day), WeighIn(day, 79800));
      expect(await repo.all(), hasLength(2));
    },
  );

  test('delete, and Undo; the stream follows', () async {
    await repo.set(day, 79800);
    final seen = <List<WeighIn>>[];
    final sub = repo.watchAll().listen(seen.add);
    await pumpEventQueue();
    final change = await repo.delete(day);
    await pumpEventQueue();
    expect(await repo.on(day), isNull);
    await repo.undo(change);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.first, [WeighIn(day, 79800)]);
    expect(seen.any((s) => s.isEmpty), isTrue);
    expect(seen.last, [WeighIn(day, 79800)]);
    // Deleting a day with nothing changes nothing.
    expect((await repo.delete(day.add(-5))).removed, isNull);
  });

  test('settings: unit, the reminder time, the profile', () async {
    final s = SettingsRepository(db);
    expect(await s.unit(), WeightUnit.lb);
    expect(await s.weighInMinutes(), defaultWeighInMinutes);
    expect(await s.profile(), isNull);
    await s.setWeightUnit(WeightUnit.kg);
    await s.setWeighInMinutes(null);
    const p = BodyProfile(heightCm: 170, sex: Sex.female, ownKcal: 1900);
    await s.setBodyProfile(p);
    expect(await s.unit(), WeightUnit.kg);
    expect(await s.weighInMinutes(), isNull);
    expect(await s.profile(), p);
    await s.setWeighInMinutes(420);
    expect(await s.watchWeighInMinutes().first, 420);
  });

  group('a weight typed into the reminder (D-102)', () {
    test('saved for today, said so, and the next reminders set', () async {
      final alerts = FakeWeighInAlerts();
      final now = DateTime(2026, 12, 20, 7, 31);
      // Two weeks of weigh-ins before: the change a week shows.
      for (var i = 1; i <= 14; i++) {
        await repo.set(day.add(-i), 80000 + 100 * i);
      }
      await saveTypedWeight(
        typed: '79.9 kg',
        answered: 7,
        now: now,
        settings: SettingsRepository(db),
        weights: repo,
        alerts: alerts,
      );
      expect(await repo.on(day), WeighIn(day, 79900));
      final row =
          await (db.select(db.weightLog)
                ..where((w) => w.deletedAt.isNull() & w.grams.equals(79900)))
              .getSingle();
      expect(row.source, WeightSource.notification);
      expect(alerts.saved.single.$1, '176.1 lb');
      expect(alerts.saved.single.$2, startsWith('−1.'));
      final (times, unit) = alerts.synced.single;
      expect(unit, WeightUnit.lb);
      expect(times.first, DateTime(2026, 12, 21, 7, 30));
      expect(alerts.asked, isEmpty);
      // "Saved" takes the answered notification's place.
      expect(alerts.replaced, [7]);
    });

    test("answered before today's reminder time: today's is dropped", () async {
      final alerts = FakeWeighInAlerts();
      final s = SettingsRepository(db);
      await s.setWeighInMinutes(9 * 60);
      // At 8:00, typed into yesterday's reminder.
      await saveTypedWeight(
        typed: '172',
        now: DateTime(2026, 12, 20, 8),
        settings: s,
        weights: repo,
        alerts: alerts,
      );
      expect(alerts.synced.single.$1.first, DateTime(2026, 12, 21, 9));
    });

    test('not a weight: asked again, nothing saved', () async {
      final alerts = FakeWeighInAlerts();
      await saveTypedWeight(
        typed: 'oops',
        answered: 9,
        now: DateTime(2026, 12, 20, 7, 31),
        settings: SettingsRepository(db),
        weights: repo,
        alerts: alerts,
      );
      expect(alerts.asked, ['oops']);
      expect(alerts.replaced, [9]);
      expect(await repo.all(), isEmpty);
      expect(alerts.synced, isEmpty);
      expect(alerts.saved, isEmpty);
    });

    test('with the reminder turned off since: none set', () async {
      final alerts = FakeWeighInAlerts();
      final s = SettingsRepository(db);
      await s.setWeighInMinutes(null);
      await saveTypedWeight(
        typed: '172',
        now: DateTime(2026, 12, 20, 9),
        settings: s,
        weights: repo,
        alerts: alerts,
      );
      expect(alerts.synced.single.$1, isEmpty);
      expect(alerts.saved.single, ('172.0 lb', null));
    });
  });
}
