import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/body/targets.dart';
import '../../domain/body/weight.dart';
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

  /// Set once the starter single items were added at start (D-130); a
  /// later batch's key ends in its number (D-210, [starterItemsKey]).
  static const starterItems = 'starter_items_added';

  static String starterItemsKey(int batch) =>
      batch == 1 ? starterItems : '${starterItems}_$batch';

  Future<bool> starterItemsAdded([int batch = 1]) async =>
      await _get(starterItemsKey(batch)) != null;

  Future<void> setStarterItemsAdded([int batch = 1]) =>
      _set(starterItemsKey(batch), DateTime.now().toIso8601String());

  /// Set once the starter restaurant and store food was added (D-180).
  static const starterBought = 'starter_bought_added';

  Future<bool> starterBoughtAdded() async => await _get(starterBought) != null;

  Future<void> setStarterBoughtAdded() =>
      _set(starterBought, DateTime.now().toIso8601String());

  // Which pantry (5c-3, D-279, D-291).

  /// The pantry your own meals use: `mine` (or absent), `none` or a shared
  /// pantry's id.
  static const pantryOwn = 'pantry_own';

  /// A shared plan's, by its id; absent: the same as your own meals.
  static const pantryPlanPrefix = 'pantry_plan:';

  static String pantryKey(String? sharedPlanId) =>
      sharedPlanId == null ? pantryOwn : '$pantryPlanPrefix$sharedPlanId';

  // Weight (3c, D-102).

  /// lb or kg; absent: lb.
  static const weightUnit = 'weight_unit';

  /// The weigh-in reminder's time, minutes from midnight, or `off`;
  /// absent: 7:30 am.
  static const weighInAt = 'weigh_in_at';

  /// The owner's height, birth year, sex, activity and goal, as JSON.
  static const bodyProfile = 'body_profile';

  /// "Other people can see your recipes" on Home was read (5d, D-302).
  static const seenByOthersRead = 'seen_by_others_read';

  Stream<bool> watchSeenByOthersRead() =>
      _watch(seenByOthersRead).map((v) => v != null);

  Future<void> setSeenByOthersRead() => _set(seenByOthersRead, 'yes');

  /// People taken off "People you may know" (D-313), by profile id.
  static const hiddenPeople = 'hidden_people';

  Stream<Set<String>> watchHiddenPeople() => _watch(hiddenPeople).map(_idsOf);

  Future<void> setPersonHidden(String profileId, bool hidden) =>
      _db.transaction(() async {
        final ids = _idsOf(await _get(hiddenPeople));
        hidden ? ids.add(profileId) : ids.remove(profileId);
        await _set(hiddenPeople, ids.join(','));
      });

  static Set<String> _idsOf(String? saved) => {
    for (final id in (saved ?? '').split(','))
      if (id.isNotEmpty) id,
  };

  /// "Everyone can read this" was said before the first post (5f, D-322).
  static const boardsNoteRead = 'boards_note_read';

  Stream<bool> watchBoardsNoteRead() =>
      _watch(boardsNoteRead).map((v) => v != null);

  Future<void> setBoardsNoteRead() => _set(boardsNoteRead, 'yes');

  /// The boards you opened last, the newest first: they keep a chip (D-323).
  static const boardsOpened = 'boards_opened';

  Stream<List<String>> watchBoardsOpened() =>
      _watch(boardsOpened).map((v) => _idsOf(v).toList());

  Future<void> addBoardOpened(String id) => _db.transaction(() async {
    final before = _idsOf(await _get(boardsOpened));
    await _set(boardsOpened, {id, ...before}.take(20).join(','));
  });

  Stream<String?> _watch(String name) =>
      (_db.select(_db.appSettings)..where((s) => s.name.equals(name)))
          .watchSingleOrNull()
          .map((r) => r?.value);

  Future<String?> _get(String name) async => (await (_db.select(
    _db.appSettings,
  )..where((s) => s.name.equals(name))).getSingleOrNull())?.value;

  Future<void> _set(String name, String value) => _db
      .into(_db.appSettings)
      .insertOnConflictUpdate(
        AppSettingsCompanion.insert(
          name: name,
          value: value,
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// How the app looks, an `AppLook`'s name; absent: the standard one
  /// (D-430).
  static const appLook = 'look';

  Stream<String?> watchLook() => _watch(appLook);

  Future<String?> look() => _get(appLook);

  Future<void> setLook(String name) => _set(appLook, name);

  Stream<WeightUnit> watchWeightUnit() =>
      _watch(weightUnit).map(WeightUnit.byName);

  Future<WeightUnit> unit() async => WeightUnit.byName(await _get(weightUnit));

  Future<void> setWeightUnit(WeightUnit unit) => _set(weightUnit, unit.name);

  static int? _minutes(String? v) =>
      v == null ? defaultWeighInMinutes : int.tryParse(v);

  /// The weigh-in reminder's time; null while it's off.
  Stream<int?> watchWeighInMinutes() => _watch(weighInAt).map(_minutes);

  Future<int?> weighInMinutes() async => _minutes(await _get(weighInAt));

  /// Sets the reminder's time, or turns it off (null).
  Future<void> setWeighInMinutes(int? minutes) =>
      _set(weighInAt, minutes?.toString() ?? 'off');

  static BodyProfile? _profile(String? v) {
    if (v == null) return null;
    try {
      return BodyProfile.fromJson(jsonDecode(v) as Map<String, Object?>);
    } on Object {
      return null;
    }
  }

  Stream<BodyProfile?> watchBodyProfile() => _watch(bodyProfile).map(_profile);

  Future<BodyProfile?> profile() async => _profile(await _get(bodyProfile));

  Future<void> setBodyProfile(BodyProfile p) =>
      _set(bodyProfile, jsonEncode(p.toJson()));
}
