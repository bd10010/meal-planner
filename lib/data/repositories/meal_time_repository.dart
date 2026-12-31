import 'package:drift/drift.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../../domain/storage/shelf_life.dart';
import '../db/database.dart';
import 'plan_repository.dart';

/// Meal times (D-091): the usual ones (in `app_settings`), a meal's own
/// time on one day (`meal_times`), and what the reminders need of the
/// cooked meals to come.
class MealTimeRepository {
  MealTimeRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _plan = PlanRepository(_db, now: now);

  final AppDatabase _db;
  final DateTime Function() _now;
  final PlanRepository _plan;

  static String _key(MealSlot s) => 'meal_time_${s.name}';

  /// The usual time of each meal, in minutes from midnight: the owner's,
  /// else [defaultMealMinutes].
  Stream<Map<MealSlot, int>> watchUsual() =>
      (_db.select(_db.appSettings)..where(
            (s) => s.name.isIn([for (final m in MealSlot.values) _key(m)]),
          ))
          .watch()
          .map(_usualOf);

  static Map<MealSlot, int> _usualOf(List<AppSettingRow> rows) {
    final set = {for (final r in rows) r.name: int.tryParse(r.value)};
    return {
      for (final m in MealSlot.values)
        m: set[_key(m)] ?? defaultMealMinutes[m]!,
    };
  }

  /// Whether [slot] on [day] is over ([mealIsOver]): what's added to it now
  /// was eaten already (D-455).
  Future<bool> isOver(Day day, MealSlot slot) async {
    final usual = _usualOf(
      await (_db.select(
        _db.appSettings,
      )..where((s) => s.name.equals(_key(slot)))).get(),
    );
    final own =
        await (_db.select(_db.mealTimes)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    t.day.equals(day.iso) &
                    t.slot.equalsValue(slot),
              )
              ..orderBy([
                (t) => OrderingTerm.asc(t.updatedAt),
                (t) => OrderingTerm.asc(t.rowId),
              ]))
            .get();
    return mealIsOver(
      _now(),
      day,
      mealTimeOf(usual, {for (final r in own) (r.day, r.slot): r}, day, slot),
    );
  }

  Future<void> setUsual(MealSlot slot, int minutes) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(
          name: _key(slot),
          value: '$minutes',
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// The meals of [from]…[to] with a time of their own.
  Stream<Map<(Day, MealSlot), MealTimeRow>> watchTimes(Day from, Day to) =>
      (_db.select(_db.mealTimes)
            ..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.day.isBetweenValues(from.iso, to.iso),
            )
            ..orderBy([
              (t) => OrderingTerm.asc(t.updatedAt),
              (t) => OrderingTerm.asc(t.rowId),
            ]))
          .watch()
          .map((rows) => {for (final r in rows) (r.day, r.slot): r});

  /// Gives [slot] on [day] a time of its own (or changes it).
  Future<void> setTime(
    Day day,
    MealSlot slot, {
    required MealTimeKind kind,
    required int minutes,
    bool remind = true,
  }) => _db.transaction(() async {
    final now = DateTime.now();
    final c = MealTimesCompanion(
      kind: Value(kind),
      minutes: Value(minutes),
      remind: Value(remind),
      updatedAt: Value(now),
    );
    final n =
        await (_db.update(_db.mealTimes)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  t.day.equals(day.iso) &
                  t.slot.equalsValue(slot),
            ))
            .write(c);
    if (n == 0) {
      await _db
          .into(_db.mealTimes)
          .insert(
            c.copyWith(
              day: Value(day),
              slot: Value(slot),
              createdAt: Value(now),
            ),
          );
    }
  });

  /// Back to the usual time, with reminders.
  Future<void> clearTime(Day day, MealSlot slot) =>
      (_db.update(_db.mealTimes)..where(
            (t) =>
                t.deletedAt.isNull() &
                t.day.equals(day.iso) &
                t.slot.equalsValue(slot),
          ))
          .write(
            MealTimesCompanion(
              deletedAt: Value(DateTime.now()),
              updatedAt: Value(DateTime.now()),
            ),
          );

  /// The cooked meals of [from]…[to] still planned, with what their
  /// reminders need: the recipe's times (its way's, when the meal has
  /// one), lead time and note, its preheat sentence, and the fresh food
  /// kept frozen for it (D-048, D-050).
  Stream<List<ReminderDish>> watchDishes(Day from, Day to) =>
      _plan.watchDays(from, to).asyncMap(_dishes);

  Future<List<ReminderDish>> _dishes(List<MealView> views) async {
    final cooked = [
      for (final v in views)
        // Single items and restaurant food aren't cooked (D-108, D-180):
        // no "Start …" reminder, and no 30 minutes on the meal's.
        if (v.recipe != null &&
            v.recipe!.ownFoodId == null &&
            v.meal.mode == MealMode.cook &&
            v.meal.status == MealStatus.planned)
          v,
    ];
    if (cooked.isEmpty) return const [];
    final ids = {for (final v in cooked) v.recipe!.id};

    final steps = <String, List<String>>{};
    for (final s
        in await (_db.select(_db.recipeSteps)
              ..where((s) => s.recipeId.isIn(ids))
              ..orderBy([(s) => OrderingTerm.asc(s.position)]))
            .get()) {
      steps.putIfAbsent(s.recipeId, () => []).add(s.body);
    }
    final lines = <String, List<StorageLine>>{};
    for (final i
        in await (_db.select(_db.recipeIngredients)
              ..where((i) => i.recipeId.isIn(ids))
              ..orderBy([(i) => OrderingTerm.asc(i.position)]))
            .get()) {
      lines.putIfAbsent(i.recipeId, () => []).add((
        name: i.name,
        unit: i.unit,
        optional: i.optional,
      ));
    }
    final variantIds = {for (final v in cooked) ?v.meal.variantId};
    final variants = {
      for (final w
          in variantIds.isEmpty
              ? const <RecipeVariant>[]
              : await (_db.select(
                  _db.recipeVariants,
                )..where((w) => w.id.isIn(variantIds))).get())
        w.id: w,
    };
    final periods = await (_db.select(
      _db.shoppingPeriods,
    )..where((p) => p.deletedAt.isNull())).get();

    return [
      for (final v in cooked)
        () {
          final r = v.recipe!, m = v.meal;
          final w = variants[m.variantId];
          final total =
              (w == null
                  ? null
                  : effectiveTotalMinutes(
                      w.totalMinutes,
                      w.prepMinutes,
                      w.cookMinutes,
                    )) ??
              effectiveTotalMinutes(
                r.totalMinutes,
                r.prepMinutes,
                r.cookMinutes,
              );
          final period = periods
              .where(
                (p) => !m.day.isBefore(p.startDay) && !m.day.isAfter(p.endDay),
              )
              .firstOrNull;
          var thaw = const <String>[];
          if (period != null) {
            final bought = foodBoughtOn(
              period.startDay,
              Day.of(m.createdAt.toLocal()),
            );
            thaw = [
              for (final p in storageFor(
                perishablesOf(lines[r.id] ?? const []),
                m.day.difference(bought),
              ).freeze)
                'the ${p.name}',
            ];
          }
          return ReminderDish(
            mealId: m.id,
            day: m.day,
            slot: m.slot,
            title: r.title,
            recipeId: r.id,
            totalMinutes: total,
            prepMinutes: w?.prepMinutes ?? r.prepMinutes,
            leadMinutes: r.leadTimeMinutes,
            prepNotes: r.advancePrepNotes,
            preheat: preheatIn(steps[r.id] ?? const []),
            thaw: thaw,
          );
        }(),
    ];
  }
}

/// A meal's time on [day] from the usual times and the meals' own.
MealTime mealTimeOf(
  Map<MealSlot, int> usual,
  Map<(Day, MealSlot), MealTimeRow> own,
  Day day,
  MealSlot slot,
) {
  final row = own[(day, slot)];
  if (row == null) {
    return MealTime(minutes: usual[slot] ?? defaultMealMinutes[slot]!);
  }
  return MealTime(
    kind: row.kind,
    minutes: row.minutes,
    remind: row.remind,
    usual: false,
  );
}
