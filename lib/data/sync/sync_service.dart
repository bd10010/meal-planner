import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;

import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/recipes/recipe_file.dart';
import '../db/database.dart';
import '../repositories/recipe_repository.dart';
import '../sharing/recipe_files.dart';
import '../sharing/shared_meals.dart';
import 'sync_backend.dart';

/// What the people strip says (PLAN_5c1, "Shared → List").
enum SyncStatus {
  /// Not started, or signed out.
  idle,

  /// Changes on their way up.
  sending,
  upToDate,

  /// The server couldn't be reached: changes wait on the phone.
  offline,

  /// The server refused something it shouldn't have, or a bug.
  failed,
}

/// Copies shared rows between the phone's database and the server (5c-1,
/// D-271, D-281). It runs under the repositories while signed in; screens
/// never call it.
///
/// - **Push:** the outbox (filled by the triggers in `sync.drift`), in
///   foreign-key order. An entry is removed only if it wasn't queued again
///   while it was being sent.
/// - **Pull:** each table's rows newer than its cursor minus 5 s (commit
///   order doesn't follow `server_updated_at`), in foreign-key order,
///   applied with `sync_applying` set so nothing is queued back. A row
///   still waiting in the outbox isn't overwritten: its push lands later,
///   and the last write wins.
/// - Row-level security hides rows until you can read them, with their old
///   timestamps, so cursors alone miss them: a plan you've just joined (or
///   one restored) is pulled in full, and recipes and profiles the phone
///   lacks are fetched by id.
///
/// A shared pantry (5c-3, D-291) works the same way: its people come down
/// as a plan's do, and its food goes both ways as dishes do.
///
/// Your recipes go up unless they're Only me (5d, D-301). Other people's
/// come down only with a shared plan, or one at a time when you open one
/// ([applyBrowsed]): looking through them is `SocialRepository`'s.
class SyncService {
  SyncService(
    this._db,
    this._backend,
    this._recipes,
    this._files, {
    this.debounce = const Duration(milliseconds: 500),
  });

  final AppDatabase _db;
  final SyncBackend _backend;
  final RecipeRepository _recipes;
  final RecipeFiles _files;

  /// How long after a local change (or a nudge) the next sync starts.
  final Duration debounce;

  static const _pushOrder = [
    'recipes',
    'planned_meals',
    'meal_eaters',
    'pantry_items',
  ];
  static const _batch = 100;
  static const _pageSize = 500;
  static const _overlap = Duration(seconds: 5);

  /// The profile that stands in for someone the server won't show.
  static const unknownProfileId = '00000000-0000-4000-8000-000000000000';

  final _statusChanges = StreamController<SyncStatus>.broadcast();
  SyncStatus _status = SyncStatus.idle;
  SyncStatus get status => _status;

  /// The status now and on every change.
  Stream<SyncStatus> watchStatus() async* {
    yield _status;
    yield* _statusChanges.stream;
  }

  void _set(SyncStatus s) {
    if (s == _status) return;
    _status = s;
    _statusChanges.add(s);
  }

  StreamSubscription<void>? _outbox;
  StreamSubscription<void>? _nudges;
  Timer? _timer;
  bool _stopped = false;

  /// Syncs now, then after every local change and every nudge.
  void start() {
    _outbox = _db.select(_db.syncOutbox).watch().listen((rows) {
      if (rows.isNotEmpty) schedule();
    });
    _nudges = _backend.nudges.listen((_) => schedule());
    unawaited(syncNow());
  }

  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    await _outbox?.cancel();
    await _nudges?.cancel();
    await _running;
    _set(SyncStatus.idle);
  }

  /// A sync in [debounce], unless another change comes first.
  void schedule() {
    if (_stopped) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  /// The app isn't in front any more.
  void rest() => _backend.rest();

  /// The app is in front again: whatever changed while it was away.
  void wake() {
    if (_stopped) return;
    _backend.wake();
    schedule();
  }

  Future<void>? _running;
  bool _again = false;

  /// Pushes, then pulls. If a sync is running, another follows it, and
  /// this completes after that one.
  Future<void> syncNow() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _loop();
  }

  Future<void> _loop() async {
    try {
      do {
        _again = false;
        await _round();
      } while (_again && !_stopped);
    } finally {
      _running = null;
    }
  }

  Future<void> _round() async {
    try {
      await _push();
      await _pull();
      // What the pull's own changes queued (none, normally).
      await _push();
      _set(SyncStatus.upToDate);
    } on SyncOffline {
      _set(SyncStatus.offline);
    } on Object catch (e, st) {
      debugPrint('Sync failed: $e\n$st');
      _set(SyncStatus.failed);
    }
  }

  // ---------------------------------------------------------------------
  // Push
  // ---------------------------------------------------------------------

  Future<void> _push() async {
    final queued = await (_db.select(
      _db.syncOutbox,
    )..orderBy([(o) => OrderingTerm.asc(o.queuedAt)])).get();
    if (queued.isEmpty) return;
    _set(SyncStatus.sending);
    final me = await _meId();
    for (final table in _pushOrder) {
      final items = [
        for (final q in queued)
          if (q.rowTable == table) q,
      ];
      for (var i = 0; i < items.length; i += _batch) {
        final chunk = items.sublist(i, min(i + _batch, items.length));
        final rows = <ServerRow>[];
        final sent = <SyncOutboxRow>[];
        final done = <SyncOutboxRow>[];
        for (final q in chunk) {
          final row = await _serverRow(table, q.rowId, me);
          if (row == null) {
            done.add(q);
          } else {
            rows.add(row);
            sent.add(q);
          }
        }
        if (rows.isNotEmpty) {
          try {
            await _backend.upsert(table, rows);
            done.addAll(sent);
          } on SyncRejected {
            // One row the server won't take (a plan you've left) mustn't
            // hold up the rest: send them one at a time, and drop what it
            // refuses.
            for (final (j, row) in rows.indexed) {
              try {
                await _backend.upsert(table, [row]);
              } on SyncRejected catch (e) {
                debugPrint('Sync: the server refused $table ${row['id']}: $e');
              }
              done.add(sent[j]);
            }
          }
        }
        await _forget(done);
      }
    }
    // Entries for tables this app doesn't push (none today).
    await _forget([
      for (final q in queued)
        if (!_pushOrder.contains(q.rowTable)) q,
    ]);
    if (queued.any((q) => q.rowTable == 'recipes')) {
      await _dropUnusedPhotos(me);
    }
  }

  /// The recipes of yours a shared plan uses, or ever used: people there
  /// may still need them (someone who left kept a copy of the dish).
  Future<Set<String>> _onSharedPlans() async {
    final m = _db.plannedMeals;
    final q = _db.selectOnly(m, distinct: true)
      ..addColumns([m.recipeId])
      ..where(m.sharedPlanId.isNotNull() & m.recipeId.isNotNull());
    return {for (final r in await q.get()) r.read(m.recipeId)!};
  }

  /// Takes this account's photos that no recipe online needs any more out
  /// of the bucket: a recipe became Only me or was deleted, or its photo
  /// was changed. Only photos this phone sent (`sync_state` has them). If
  /// the server can't be reached, the next push with a recipe tries again.
  Future<void> _dropUnusedPhotos(String me) async {
    final userId = await _myUserId();
    if (userId == null) return;
    final prefix = 'photo:$userId/';
    final sent = {
      for (final s in await (_db.select(
        _db.syncState,
      )..where((s) => s.serverTable.like('$prefix%'))).get())
        s.serverTable.substring(prefix.length),
    };
    if (sent.isEmpty) return;
    final shared = await _onSharedPlans();
    final online = {
      for (final r in await (_db.select(
        _db.recipes,
      )..where((r) => r.ownerId.equals(me) & r.deletedAt.isNull())).get())
        if (r.visibility != RecipeVisibility.private || shared.contains(r.id))
          r.id: r.coverPhoto,
    };
    String nameOf(String path) => path.split('/').last;
    final used = {for (final c in online.values) ?c}.map(nameOf).toSet();
    final steps = await (_db.select(
      _db.recipeSteps,
    )..where((s) => s.photo.isNotNull())).get();
    for (final s in steps) {
      if (online.containsKey(s.recipeId)) used.add(nameOf(s.photo!));
    }
    final unused = [...sent.difference(used)];
    for (var i = 0; i < unused.length; i += _batch) {
      final names = unused.sublist(i, min(i + _batch, unused.length));
      try {
        await _backend.deletePhotos([for (final n in names) '$userId/$n']);
      } on SyncRejected catch (e) {
        debugPrint("Sync: photos couldn't be removed: $e");
        continue;
      }
      // Forgotten, so a photo that's needed again goes up again.
      await (_db.delete(
        _db.syncState,
      )..where((s) => s.serverTable.isIn(names.map((n) => '$prefix$n')))).go();
    }
  }

  /// The largest photo sent (the bucket's limit): a bigger one stays on
  /// this phone, and the recipe goes up without it.
  static const maxPhotoBytes = 10 * 1024 * 1024;

  /// Sends the photo at [local] to [remote] in the bucket, once: a photo's
  /// name is a new UUID whenever it changes, so one sent is never sent
  /// again (remembered in `sync_state` as `photo:<remote>`). A photo the
  /// server refuses is left out; offline stops the push (it's retried).
  Future<void> _sendPhoto(String local, String remote) async {
    final key = 'photo:$remote';
    if (await _cursorOf(key) != null) return;
    final file = _files.photos.file(local);
    try {
      await _backend.uploadPhoto(
        remote,
        file.readAsBytesSync(),
        contentType: photoContentType(local),
      );
    } on SyncRejected catch (e) {
      debugPrint('Sync: the server refused photo $remote: $e');
      return;
    }
    await _db
        .into(_db.syncState)
        .insertOnConflictUpdate(
          SyncStateCompanion.insert(serverTable: key, cursor: 'sent'),
        );
  }

  static String photoContentType(String path) =>
      switch (path.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };

  /// Someone else's recipe's photos: each `<user>/<uuid>.jpg` in [sent]
  /// is kept at `photos/<uuid>.jpg` on this phone, fetched once. Returns
  /// the paths for `remoteDraft`; a photo that can't be fetched now is
  /// left out (the next change to the recipe tries again).
  Future<Map<String, String>> _fetchPhotos(SentRecipe sent) async {
    final d = sent.draft;
    final remote = {?d.coverPhoto, for (final s in d.steps) ?s.photo};
    final paths = <String, String>{};
    for (final r in remote) {
      // Only a plain file name: nothing in someone else's data may point
      // outside the photos folder.
      final name = r.split('/').last;
      if (!RegExp(r'^[A-Za-z0-9_-]+\.[A-Za-z0-9]+$').hasMatch(name)) continue;
      final local = 'photos/$name';
      if (!_files.photos.file(local).existsSync()) {
        final Uint8List? bytes;
        try {
          bytes = await _backend.downloadPhoto(r);
        } on SyncRejected catch (e) {
          debugPrint('Sync: photo $r refused: $e');
          continue;
        }
        if (bytes == null) continue;
        _files.photos.writeAt(local, bytes);
      }
      paths[r] = local;
    }
    return paths;
  }

  /// Removes outbox entries, unless they were queued again meanwhile.
  Future<void> _forget(List<SyncOutboxRow> rows) => _db.transaction(() async {
    for (final r in rows) {
      await (_db.delete(_db.syncOutbox)..where(
            (o) =>
                o.rowTable.equals(r.rowTable) &
                o.rowId.equals(r.rowId) &
                o.version.equals(r.version),
          ))
          .go();
    }
  });

  /// The server's row for a queued one, or null when there's nothing to
  /// send (gone, not shared, someone else's recipe).
  Future<ServerRow?> _serverRow(String table, String id, String me) async {
    switch (table) {
      case 'recipes':
        final r = await (_db.select(
          _db.recipes,
        )..where((r) => r.id.equals(id))).getSingleOrNull();
        if (r == null || r.ownerId != me) return null;
        // Only me, or deleted, and no shared plan ever used it: what the
        // server has of it is emptied, its name too (D-302).
        if ((r.visibility == RecipeVisibility.private || r.deletedAt != null) &&
            !(await _onSharedPlans()).contains(id)) {
          return {
            'id': r.id,
            'owner_id': r.ownerId,
            'title': 'Recipe',
            'data': recipeToJson(
              const SentRecipe(draft: RecipeDraft(title: 'Recipe')),
            ),
            'visibility': RecipeVisibility.private.name,
            ..._times(r.createdAt, r.updatedAt, r.deletedAt),
          };
        }
        // Its photos go up first, to the account's own folder in the
        // bucket; `data` names them there (step 7, D-271).
        final userId = await _myUserId();
        final photos = <String, String>{};
        final sent = await _files.sentRecipe(
          id,
          photo: (path) {
            if (userId == null || r.deletedAt != null) return null;
            final file = _files.photos.file(path);
            if (!file.existsSync() || file.lengthSync() > maxPhotoBytes) {
              return null;
            }
            return photos[path] = '$userId/${path.split('/').last}';
          },
        );
        for (final e in photos.entries) {
          await _sendPhoto(e.key, e.value);
        }
        return {
          'id': r.id,
          'owner_id': r.ownerId,
          'title': r.title,
          // A deleted recipe still sends its name.
          'data': recipeToJson(
            sent ?? SentRecipe(draft: RecipeDraft(title: r.title)),
          ),
          'visibility': r.visibility.name,
          ..._times(r.createdAt, r.updatedAt, r.deletedAt),
        };
      case 'planned_meals':
        final m = await (_db.select(
          _db.plannedMeals,
        )..where((m) => m.id.equals(id))).getSingleOrNull();
        if (m == null || m.sharedPlanId == null) return null;
        return {
          'id': m.id,
          'plan_id': m.sharedPlanId,
          'day': m.day.iso,
          'slot': m.slot.name,
          'position': m.position,
          'mode': m.mode.name,
          'recipe_id': m.recipeId,
          'variant_id': m.variantId,
          'leftover_of_id': m.leftoverOfId,
          'title': m.title,
          'status': m.status.name,
          'note': m.note,
          'claimed_by': m.claimedBy,
          'guests': m.guests,
          'extra_servings': m.extraServings,
          ..._times(m.createdAt, m.updatedAt, m.deletedAt),
        };
      case 'meal_eaters':
        final e = await (_db.select(
          _db.mealEaters,
        )..where((e) => e.id.equals(id))).getSingleOrNull();
        if (e == null) return null;
        return {
          'id': e.id,
          'meal_id': e.mealId,
          'profile_id': e.profileId,
          'eating': e.eating,
          ..._times(e.createdAt, e.updatedAt, e.deletedAt),
        };
      case 'pantry_items':
        final i = await (_db.select(
          _db.pantryItems,
        )..where((i) => i.id.equals(id))).getSingleOrNull();
        if (i == null || i.sharedPantryId == null) return null;
        final goneAt = i.goneAt;
        return {
          'id': i.id,
          'pantry_id': i.sharedPantryId,
          'name': i.name,
          'item_key': i.itemKey,
          'quantity': i.quantity,
          'unit': i.unit,
          'share_left': i.shareLeft,
          'place': i.place.name,
          'added_on': i.addedOn.iso,
          'expires_on': i.expiresOn?.iso,
          'gone_at': goneAt == null ? null : _iso(goneAt),
          'gone_reason': i.goneReason?.name,
          'added_by': i.addedBy,
          ..._times(i.createdAt, i.updatedAt, i.deletedAt),
        };
    }
    return null;
  }

  static Map<String, Object?> _times(
    DateTime created,
    DateTime updated,
    DateTime? deleted,
  ) => {
    'created_at': _iso(created),
    'updated_at': _iso(updated),
    'deleted_at': deleted == null ? null : _iso(deleted),
  };

  static String _iso(DateTime t) => t.toUtc().toIso8601String();

  // ---------------------------------------------------------------------
  // Pull
  // ---------------------------------------------------------------------

  /// A pull with no push before it: tests check that a row still waiting
  /// to go up isn't overwritten.
  @visibleForTesting
  Future<void> pullOnly() => _pull();

  Future<void> _pull() async {
    final me = await _meId();
    final backfill = _Backfill();
    for (final table in syncedTables) {
      final cursor = await _cursorOf(table);
      String? since = cursor == null
          ? null
          : _iso(DateTime.parse(cursor).subtract(_overlap));
      while (true) {
        final rows = await _backend.changedSince(
          table,
          since,
          limit: _pageSize,
        );
        if (rows.isEmpty) break;
        final newest = rows.last['server_updated_at']! as String;
        await _applyRows(table, rows, me, backfill, cursor: newest);
        if (rows.length < _pageSize) break;
        since = newest;
      }
    }
    await _backfillAll(backfill, me);
  }

  /// After creating, joining or restoring a plan: the plan's row as the
  /// RPC returned it, then everything in it.
  Future<void> applyServerPlan(ServerRow plan) async {
    final me = await _meId();
    final backfill = _Backfill();
    await _applyRows('shared_plans', [plan], me, backfill);
    backfill.plans.add(plan['id']! as String);
    await _backfillAll(backfill, me);
  }

  /// The same for a shared pantry.
  Future<void> applyServerPantry(ServerRow pantry) async {
    final me = await _meId();
    final backfill = _Backfill();
    await _applyRows('shared_pantries', [pantry], me, backfill);
    backfill.pantries.add(pantry['id']! as String);
    await _backfillAll(backfill, me);
  }

  /// Someone else's recipe, opened while looking through theirs (5d): the
  /// server's [recipe] row, and its owner's name. It's kept on this phone
  /// as a shared plan's recipes are, hidden from the Library and the
  /// planner, so the recipe page can show it.
  Future<void> applyBrowsed(ServerRow recipe, String ownerName) async {
    final me = await _meId();
    final owner = recipe['owner_id']! as String;
    if (owner == me) return;
    await _applying(() async {
      // The server shows a stranger's profile only through the RPCs, so
      // [_fetchNeeds] couldn't find their name.
      await _db
          .into(_db.profiles)
          .insert(
            ProfilesCompanion.insert(id: Value(owner), displayName: ownerName),
            onConflict: DoUpdate(
              (_) => ProfilesCompanion(displayName: Value(ownerName)),
            ),
          );
    });
    await _applyRows('recipes', [recipe], me, _Backfill());
  }

  /// After leaving [pantryId], or deleting it (the server already knows):
  /// it, your membership and its food go from this phone, and nothing is
  /// queued.
  Future<void> forgetPantry(String pantryId) => _applying(() async {
    final me = await _meId();
    final now = DateTime.now();
    await (_db.update(_db.pantryMembers)..where(
          (m) =>
              m.pantryId.equals(pantryId) &
              m.profileId.equals(me) &
              m.deletedAt.isNull(),
        ))
        .write(PantryMembersCompanion(deletedAt: Value(now)));
    await _dropPantryLocally(pantryId, now);
    await (_db.delete(_db.syncOutbox)..where(
          (o) =>
              o.rowTable.equals('pantry_items') &
              o.rowId.isInQuery(
                _db.selectOnly(_db.pantryItems)
                  ..addColumns([_db.pantryItems.id])
                  ..where(_db.pantryItems.sharedPantryId.equals(pantryId)),
              ),
        ))
        .go();
  });

  /// A pantry gone for you (deleted, or you're out): it and its food are
  /// marked deleted on this phone only.
  Future<void> _dropPantryLocally(String pantryId, DateTime now) async {
    await (_db.update(_db.sharedPantries)
          ..where((p) => p.id.equals(pantryId) & p.deletedAt.isNull()))
        .write(SharedPantriesCompanion(deletedAt: Value(now)));
    await (_db.update(_db.pantryItems)..where(
          (i) => i.sharedPantryId.equals(pantryId) & i.deletedAt.isNull(),
        ))
        .write(PantryItemsCompanion(deletedAt: Value(now)));
  }

  /// After leaving [planId] (the server already knows): the plan, your
  /// membership and its dishes go from this phone, and nothing is queued.
  /// The repository has copied the dishes you were eating first.
  Future<void> forgetPlan(String planId) => _applying(() async {
    final me = await _meId();
    final now = DateTime.now();
    await (_db.update(_db.planMembers)..where(
          (m) =>
              m.planId.equals(planId) &
              m.profileId.equals(me) &
              m.deletedAt.isNull(),
        ))
        .write(PlanMembersCompanion(deletedAt: Value(now)));
    await _dropPlanLocally(planId, now);
    // Nothing of it should go up any more.
    final meals = (_db.selectOnly(_db.plannedMeals)
      ..addColumns([_db.plannedMeals.id])
      ..where(_db.plannedMeals.sharedPlanId.equals(planId)));
    await (_db.delete(_db.syncOutbox)..where(
          (o) =>
              (o.rowTable.equals('planned_meals') & o.rowId.isInQuery(meals)) |
              (o.rowTable.equals('meal_eaters') &
                  o.rowId.isInQuery(
                    _db.selectOnly(_db.mealEaters)
                      ..addColumns([_db.mealEaters.id])
                      ..where(_db.mealEaters.mealId.isInQuery(meals)),
                  )),
        ))
        .go();
  });

  /// A plan gone for you (deleted, or you're out): it and its dishes are
  /// marked deleted on this phone only.
  Future<void> _dropPlanLocally(String planId, DateTime now) async {
    await (_db.update(_db.sharedPlans)
          ..where((p) => p.id.equals(planId) & p.deletedAt.isNull()))
        .write(SharedPlansCompanion(deletedAt: Value(now)));
    await (_db.update(_db.plannedMeals)
          ..where((m) => m.sharedPlanId.equals(planId) & m.deletedAt.isNull()))
        .write(PlannedMealsCompanion(deletedAt: Value(now)));
  }

  Future<void> _backfillAll(_Backfill more, String me) async {
    // Backfilling may find more (it never should twice for one plan).
    final done = <String>{};
    while (more.plans.difference(done).isNotEmpty) {
      final plan = more.plans.difference(done).first;
      done.add(plan);
      await _backfill(plan, me, more);
    }
    while (more.pantries.difference(done).isNotEmpty) {
      final pantry = more.pantries.difference(done).first;
      done.add(pantry);
      for (final table in const ['pantry_members', 'pantry_items']) {
        final rows = await _backend.select(table, 'pantry_id', [pantry]);
        if (rows.isNotEmpty) await _applyRows(table, rows, me, more);
      }
    }
  }

  /// Everything in [planId] the server lets you read, whatever its age.
  Future<void> _backfill(String planId, String me, _Backfill more) async {
    final members = await _backend.select('plan_members', 'plan_id', [planId]);
    if (members.isNotEmpty) {
      await _applyRows('plan_members', members, me, more);
    }
    final meals = await _backend.select('planned_meals', 'plan_id', [planId]);
    if (meals.isNotEmpty) {
      await _applyRows('planned_meals', meals, me, more);
    }
    final mealIds = [for (final m in meals) m['id']! as String];
    for (var i = 0; i < mealIds.length; i += _batch) {
      final eaters = await _backend.select(
        'meal_eaters',
        'meal_id',
        mealIds.sublist(i, min(i + _batch, mealIds.length)),
      );
      if (eaters.isNotEmpty) await _applyRows('meal_eaters', eaters, me, more);
    }
  }

  /// Applies server [rows] of [table]: first fetches what they point at
  /// and the phone lacks, then writes everything in one transaction with
  /// the "applying" flag, moving the table's cursor to [cursor].
  Future<void> _applyRows(
    String table,
    List<ServerRow> rows,
    String me,
    _Backfill backfill, {
    String? cursor,
  }) async {
    final needs = await _fetchNeeds(table, rows, me);
    final pending = {
      for (final o in await (_db.select(
        _db.syncOutbox,
      )..where((o) => o.rowTable.equals(table))).get())
        o.rowId,
    };
    await _applying(() async {
      await _applyProfiles(needs.profiles, me);
      await _placeholderProfiles(needs.missingProfiles);
      await _applyRecipes(needs.recipes, me);
      await _placeholderRecipes(needs.missingRecipes);
      await _applyPlans(needs.plans, backfill.plans);
      await _applyPantries(needs.pantries, backfill.pantries);
      final plans = <String>{};
      switch (table) {
        case 'profiles':
          await _applyProfiles(rows, me);
        case 'recipes':
          await _applyRecipes(rows, me);
        case 'shared_plans':
          await _applyPlans(rows, backfill.plans);
        case 'plan_members':
          plans.addAll(await _applyMembers(rows, me, backfill.plans));
        case 'planned_meals':
          plans.addAll(await _applyMeals(rows, pending));
        case 'meal_eaters':
          plans.addAll(await _applyEaters(rows, pending));
        case 'shared_pantries':
          await _applyPantries(rows, backfill.pantries);
        case 'pantry_members':
          await _applyPantryMembers(rows, me, backfill.pantries);
        case 'pantry_items':
          await _applyPantryItems(rows, pending);
      }
      await refreshSharedServings(_db, plans);
      if (cursor != null) await _saveCursor(table, cursor);
    });
  }

  /// The plans, recipes and profiles [rows] point at that this phone
  /// lacks, fetched from the server; what it won't show gets a stand-in.
  Future<_Needs> _fetchNeeds(
    String table,
    List<ServerRow> rows,
    String me,
  ) async {
    final profiles = <String>{};
    final plans = <String>{};
    final recipes = <String>{};
    final pantries = <String>{};
    String? s(ServerRow r, String key) => r[key] as String?;
    for (final r in rows) {
      switch (table) {
        case 'recipes' || 'shared_plans':
          profiles.add(s(r, 'owner_id')!);
        case 'plan_members':
          plans.add(s(r, 'plan_id')!);
          profiles.add(s(r, 'profile_id')!);
        case 'planned_meals':
          plans.add(s(r, 'plan_id')!);
          if (s(r, 'recipe_id') case final id?) recipes.add(id);
          if (s(r, 'claimed_by') case final id?) profiles.add(id);
        case 'meal_eaters':
          profiles.add(s(r, 'profile_id')!);
        case 'pantry_members':
          pantries.add(s(r, 'pantry_id')!);
          profiles.add(s(r, 'profile_id')!);
        case 'pantry_items':
          pantries.add(s(r, 'pantry_id')!);
          if (s(r, 'added_by') case final id?) profiles.add(id);
      }
    }
    if (table == 'shared_plans') {
      plans.removeAll([for (final r in rows) s(r, 'id')]);
    }
    if (table == 'recipes') {
      recipes.removeAll([for (final r in rows) s(r, 'id')]);
    }

    final missingPlans = plans.difference(
      await _have(_db.sharedPlans, _db.sharedPlans.id, plans),
    );
    final planRows = missingPlans.isEmpty
        ? const <ServerRow>[]
        : await _backend.select('shared_plans', 'id', [...missingPlans]);
    for (final p in planRows) {
      profiles.add(p['owner_id']! as String);
    }

    final missingPantries = pantries.difference(
      await _have(_db.sharedPantries, _db.sharedPantries.id, pantries),
    );
    final pantryRows = missingPantries.isEmpty
        ? const <ServerRow>[]
        : await _backend.select('shared_pantries', 'id', [...missingPantries]);

    final missingRecipes = recipes.difference(
      await _have(_db.recipes, _db.recipes.id, recipes),
    );
    final recipeRows = missingRecipes.isEmpty
        ? const <ServerRow>[]
        : await _backend.select('recipes', 'id', [...missingRecipes]);
    for (final r in recipeRows) {
      profiles.add(r['owner_id']! as String);
    }

    // A stand-in profile (empty name) is asked for again each time.
    profiles
      ..remove(me)
      ..remove(unknownProfileId);
    final known = {
      for (final p
          in await (_db.select(_db.profiles)..where(
                (p) => p.id.isIn(profiles) & p.displayName.equals('').not(),
              ))
              .get())
        p.id,
    };
    final missingProfiles = profiles.difference(known);
    final profileRows = missingProfiles.isEmpty
        ? const <ServerRow>[]
        : await _backend.select('profiles', 'id', [...missingProfiles]);
    return (
      profiles: profileRows,
      missingProfiles: missingProfiles.difference({
        for (final p in profileRows) p['id'],
      }),
      plans: planRows,
      pantries: pantryRows,
      recipes: recipeRows,
      missingRecipes: missingRecipes.difference({
        for (final r in recipeRows) r['id'],
      }),
    );
  }

  Future<Set<String>> _have(
    TableInfo table,
    GeneratedColumn<String> id,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return {};
    final q = _db.selectOnly(table)
      ..addColumns([id])
      ..where(id.isIn(ids));
    return {for (final r in await q.get()) r.read(id)!};
  }

  Future<void> _applyProfiles(List<ServerRow> rows, String me) async {
    for (final r in rows) {
      final id = r['id']! as String;
      if (id == me) continue; // AccountRepository looks after yours.
      final c = ProfilesCompanion(
        displayName: Value(r['display_name'] as String? ?? ''),
        userId: Value(r['user_id'] as String?),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(_timeOrNull(r['deleted_at'])),
      );
      await _db
          .into(_db.profiles)
          .insert(
            c.copyWith(
              id: Value(id),
              isMe: const Value(false),
              createdAt: Value(_time(r['created_at'])),
            ),
            onConflict: DoUpdate((_) => c),
          );
    }
  }

  /// Someone the server won't show (yet): a profile with no name, asked
  /// for again on the next pull, so the rows pointing at them can stay.
  Future<void> _placeholderProfiles(Set<String> ids) async {
    for (final id in ids) {
      await _db
          .into(_db.profiles)
          .insert(
            ProfilesCompanion.insert(id: Value(id), displayName: ''),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _applyRecipes(List<ServerRow> rows, String me) async {
    for (final r in rows) {
      final id = r['id']! as String;
      final owner = r['owner_id']! as String;
      if (owner == me) continue; // This phone is where yours come from.
      final deletedAt = _timeOrNull(r['deleted_at']);
      try {
        // Photos keep their names in the bucket, for [_fetchPhotos].
        final sent = recipeFromJson(r['data'], photo: (name) => name);
        final draft = await _files.remoteDraft(
          sent,
          photoPaths: await _fetchPhotos(sent),
        );
        await _recipes.applyRemote(
          draft,
          id: id,
          ownerId: owner,
          deletedAt: deletedAt,
        );
      } on RecipeFileError catch (e) {
        // A stand-in, so its dishes still have a recipe to point at (one
        // bad row must not stop the whole pull).
        debugPrint('Sync: recipe $id unreadable: $e');
        await _placeholderRecipes({id});
      }
    }
  }

  /// A recipe a dish points at that the server doesn't have: a stand-in
  /// with the right id, owned by nobody you know, until the real one
  /// arrives (it's replaced then, by id).
  Future<void> _placeholderRecipes(Set<String> ids) async {
    if (ids.isEmpty) return;
    await _placeholderProfiles({unknownProfileId});
    for (final id in ids) {
      await _db
          .into(_db.recipes)
          .insert(
            RecipesCompanion.insert(
              id: Value(id),
              ownerId: unknownProfileId,
              title: 'Recipe',
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _applyPlans(List<ServerRow> rows, Set<String> backfill) async {
    for (final r in rows) {
      final id = r['id']! as String;
      final local = await (_db.select(
        _db.sharedPlans,
      )..where((p) => p.id.equals(id))).getSingleOrNull();
      final deletedAt = _timeOrNull(r['deleted_at']);
      final c = SharedPlansCompanion(
        name: Value(r['name']! as String),
        startDay: Value(Day.parse(r['start_day']! as String)),
        endDay: Value(Day.parse(r['end_day']! as String)),
        ownerId: Value(r['owner_id']! as String),
        inviteCode: Value(r['invite_code']! as String),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(deletedAt),
      );
      await _db
          .into(_db.sharedPlans)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
      final wasLive = local != null && local.deletedAt == null;
      if (deletedAt == null && !wasLive) {
        // New to this phone, or restored: everything in it.
        backfill.add(id);
      } else if (deletedAt != null && wasLive) {
        // The owner deleted it: its dishes go from every plan (D-280).
        await _dropPlanLocally(id, deletedAt);
      }
    }
  }

  /// Returns the plans whose members changed.
  Future<Set<String>> _applyMembers(
    List<ServerRow> rows,
    String me,
    Set<String> backfill,
  ) async {
    final plans = <String>{};
    final have = await _have(_db.sharedPlans, _db.sharedPlans.id, {
      for (final r in rows) r['plan_id']! as String,
    });
    for (final r in rows) {
      final id = r['id']! as String;
      final planId = r['plan_id']! as String;
      final profileId = r['profile_id']! as String;
      // A plan you can't read any more (you left it): nothing to keep.
      if (!have.contains(planId)) continue;
      final local = await (_db.select(
        _db.planMembers,
      )..where((m) => m.id.equals(id))).getSingleOrNull();
      final deletedAt = _timeOrNull(r['deleted_at']);
      final c = PlanMembersCompanion(
        planId: Value(planId),
        profileId: Value(profileId),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(deletedAt),
      );
      await _db
          .into(_db.planMembers)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
      plans.add(planId);
      if (profileId != me) continue;
      final wasLive = local != null && local.deletedAt == null;
      if (deletedAt != null && wasLive) {
        // You left on another phone.
        await _dropPlanLocally(planId, deletedAt);
      } else if (deletedAt == null && !wasLive) {
        backfill.add(planId);
      }
    }
    return plans;
  }

  /// Returns the plans whose dishes changed.
  Future<Set<String>> _applyMeals(
    List<ServerRow> rows,
    Set<String> pending,
  ) async {
    final plans = <String>{};
    final livePlans = {
      for (final p
          in await (_db.select(_db.sharedPlans)..where(
                (p) =>
                    p.id.isIn({for (final r in rows) r['plan_id']! as String}) &
                    p.deletedAt.isNull(),
              ))
              .get())
        p.id,
    };
    final ids = {for (final r in rows) r['id']! as String};
    final have = await _have(_db.plannedMeals, _db.plannedMeals.id, {
      for (final r in rows)
        if (r['leftover_of_id'] case final String parent) parent,
    });
    // Parents first: leftovers point at the dish they come from.
    final ordered = [...rows]
      ..sort(
        (a, b) => (a['leftover_of_id'] == null ? 0 : 1).compareTo(
          b['leftover_of_id'] == null ? 0 : 1,
        ),
      );
    for (final r in ordered) {
      final id = r['id']! as String;
      final planId = r['plan_id']! as String;
      if (pending.contains(id) || !livePlans.contains(planId)) continue;
      final slot = _enum(MealSlot.values, r['slot']);
      final mode = _enum(MealMode.values, r['mode']);
      if (slot == null || mode == null) continue; // A newer app's.
      final parent = r['leftover_of_id'] as String?;
      final c = PlannedMealsCompanion(
        day: Value(Day.parse(r['day']! as String)),
        slot: Value(slot),
        position: Value((r['position'] as num?)?.toInt() ?? 0),
        mode: Value(mode),
        recipeId: Value(r['recipe_id'] as String?),
        variantId: Value(r['variant_id'] as String?),
        title: Value(r['title'] as String?),
        status: Value(
          _enum(MealStatus.values, r['status']) ?? MealStatus.planned,
        ),
        leftoverOfId: Value(
          parent != null && (have.contains(parent) || ids.contains(parent))
              ? parent
              : null,
        ),
        note: Value(r['note'] as String?),
        sharedPlanId: Value(planId),
        claimedBy: Value(r['claimed_by'] as String?),
        guests: Value((r['guests'] as num?)?.toInt() ?? 0),
        extraServings: Value((r['extra_servings'] as num?)?.toInt() ?? 0),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(_timeOrNull(r['deleted_at'])),
      );
      await _db
          .into(_db.plannedMeals)
          .insert(
            // People and servings are worked out after (refresh).
            c.copyWith(
              id: Value(id),
              servings: const Value(1),
              people: const Value(1),
              createdAt: Value(_time(r['created_at'])),
            ),
            onConflict: DoUpdate((_) => c),
          );
      plans.add(planId);
    }
    return plans;
  }

  /// Returns the plans whose who's-eating changed.
  Future<Set<String>> _applyEaters(
    List<ServerRow> rows,
    Set<String> pending,
  ) async {
    final meals = {
      for (final m
          in await (_db.select(_db.plannedMeals)..where(
                (m) =>
                    m.id.isIn({for (final r in rows) r['meal_id']! as String}),
              ))
              .get())
        m.id: m.sharedPlanId,
    };
    final plans = <String>{};
    for (final r in rows) {
      final id = r['id']! as String;
      final mealId = r['meal_id']! as String;
      if (pending.contains(id) || !meals.containsKey(mealId)) continue;
      final c = MealEatersCompanion(
        mealId: Value(mealId),
        profileId: Value(r['profile_id']! as String),
        eating: Value(r['eating'] as bool? ?? true),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(_timeOrNull(r['deleted_at'])),
      );
      await _db
          .into(_db.mealEaters)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
      if (meals[mealId] case final plan?) plans.add(plan);
    }
    return plans;
  }

  Future<void> _applyPantries(
    List<ServerRow> rows,
    Set<String> backfill,
  ) async {
    for (final r in rows) {
      final id = r['id']! as String;
      final local = await (_db.select(
        _db.sharedPantries,
      )..where((p) => p.id.equals(id))).getSingleOrNull();
      final deletedAt = _timeOrNull(r['deleted_at']);
      final c = SharedPantriesCompanion(
        name: Value(r['name']! as String),
        inviteCode: Value(r['invite_code']! as String),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(deletedAt),
      );
      await _db
          .into(_db.sharedPantries)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
      final wasLive = local != null && local.deletedAt == null;
      if (deletedAt == null && !wasLive) {
        backfill.add(id);
      } else if (deletedAt != null && wasLive) {
        // You stopped sharing it on another phone.
        await _dropPantryLocally(id, deletedAt);
      }
    }
  }

  Future<void> _applyPantryMembers(
    List<ServerRow> rows,
    String me,
    Set<String> backfill,
  ) async {
    final have = await _have(_db.sharedPantries, _db.sharedPantries.id, {
      for (final r in rows) r['pantry_id']! as String,
    });
    for (final r in rows) {
      final id = r['id']! as String;
      final pantryId = r['pantry_id']! as String;
      // A pantry you can't read any more (you left it): nothing to keep.
      if (!have.contains(pantryId)) continue;
      final local = await (_db.select(
        _db.pantryMembers,
      )..where((m) => m.id.equals(id))).getSingleOrNull();
      final deletedAt = _timeOrNull(r['deleted_at']);
      final c = PantryMembersCompanion(
        pantryId: Value(pantryId),
        profileId: Value(r['profile_id']! as String),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(deletedAt),
      );
      await _db
          .into(_db.pantryMembers)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
      if (r['profile_id'] != me) continue;
      final wasLive = local != null && local.deletedAt == null;
      if (deletedAt != null && wasLive) {
        // You left on another phone.
        await _dropPantryLocally(pantryId, deletedAt);
      } else if (deletedAt == null && !wasLive) {
        backfill.add(pantryId);
      }
    }
  }

  Future<void> _applyPantryItems(
    List<ServerRow> rows,
    Set<String> pending,
  ) async {
    final live = {
      for (final p
          in await (_db.select(_db.sharedPantries)..where(
                (p) =>
                    p.id.isIn({
                      for (final r in rows) r['pantry_id']! as String,
                    }) &
                    p.deletedAt.isNull(),
              ))
              .get())
        p.id,
    };
    for (final r in rows) {
      final id = r['id']! as String;
      if (pending.contains(id) || !live.contains(r['pantry_id'])) continue;
      final place = _enum(PantryPlace.values, r['place']);
      if (place == null) continue; // A newer app's.
      final goneAt = _timeOrNull(r['gone_at']);
      final c = PantryItemsCompanion(
        name: Value(r['name']! as String),
        itemKey: Value(r['item_key']! as String),
        quantity: Value((r['quantity'] as num?)?.toDouble()),
        unit: Value(r['unit'] as String?),
        shareLeft: Value((r['share_left'] as num?)?.toDouble() ?? 1),
        place: Value(place),
        addedOn: Value(Day.parse(r['added_on']! as String)),
        expiresOn: Value(switch (r['expires_on']) {
          final String day => Day.parse(day),
          _ => null,
        }),
        goneAt: Value(goneAt),
        goneReason: Value(
          goneAt == null
              ? null
              : _enum(PantryGone.values, r['gone_reason']) ?? PantryGone.used,
        ),
        sharedPantryId: Value(r['pantry_id']! as String),
        addedBy: Value(r['added_by'] as String?),
        updatedAt: Value(_time(r['updated_at'])),
        deletedAt: Value(_timeOrNull(r['deleted_at'])),
      );
      await _db
          .into(_db.pantryItems)
          .insert(
            c.copyWith(id: Value(id), createdAt: Value(_time(r['created_at']))),
            onConflict: DoUpdate((_) => c),
          );
    }
  }

  /// Runs [body] in a transaction with `sync_applying` set, so the
  /// triggers queue nothing it writes.
  Future<T> _applying<T>(Future<T> Function() body) =>
      _db.transaction(() async {
        await _db
            .into(_db.syncApplying)
            .insert(
              const SyncApplyingCompanion(id: Value(1)),
              mode: InsertMode.insertOrReplace,
            );
        try {
          return await body();
        } finally {
          await _db.delete(_db.syncApplying).go();
        }
      });

  Future<String?> _cursorOf(String table) async => (await (_db.select(
    _db.syncState,
  )..where((s) => s.serverTable.equals(table))).getSingleOrNull())?.cursor;

  /// Moves [table]'s cursor to [cursor], never back.
  Future<void> _saveCursor(String table, String cursor) async {
    final old = await _cursorOf(table);
    if (old != null && DateTime.parse(old).isAfter(DateTime.parse(cursor))) {
      return;
    }
    await _db
        .into(_db.syncState)
        .insertOnConflictUpdate(
          SyncStateCompanion.insert(serverTable: table, cursor: cursor),
        );
  }

  /// The signed-in account's user id (the folder its photos go in).
  Future<String?> _myUserId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).userId;

  Future<String> _meId() async => (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).id;

  static DateTime _time(Object? v) =>
      v is String ? DateTime.parse(v) : DateTime.now();

  static DateTime? _timeOrNull(Object? v) =>
      v is String ? DateTime.parse(v) : null;

  static T? _enum<T extends Enum>(List<T> values, Object? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}

/// The plans and pantries to pull in full: new to this phone, or back.
class _Backfill {
  final plans = <String>{};
  final pantries = <String>{};
}

typedef _Needs = ({
  List<ServerRow> profiles,
  Set<String> missingProfiles,
  List<ServerRow> plans,
  List<ServerRow> pantries,
  List<ServerRow> recipes,
  Set<String> missingRecipes,
});
