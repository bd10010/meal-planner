/// The server, as the sync service sees it (5c-1, D-271, D-281). Rows are
/// JSON maps as PostgREST sends them: ids as strings, days as
/// `2027-01-09`, times as ISO 8601 with a time zone, `data` as a map.
/// [SupabaseSyncBackend] is the real one; tests share a fake server
/// between two phones (`test/fake_sync_server.dart`).
library;

import 'dart:typed_data';

/// A server row.
typedef ServerRow = Map<String, Object?>;

/// The server tables the phone syncs, in foreign-key order: a row's
/// parents come before it.
const syncedTables = [
  'profiles',
  'recipes',
  'shared_plans',
  'plan_members',
  'planned_meals',
  'meal_eaters',
  'shared_pantries',
  'pantry_members',
  'pantry_items',
];

/// The server couldn't be reached (no internet, a timeout). Nothing was
/// changed; try again later.
class SyncOffline implements Exception {
  const SyncOffline([this.cause]);
  final Object? cause;

  @override
  String toString() => 'SyncOffline($cause)';
}

/// The server said no: [key] is an RPC's error (`no_plan`, `not_owner`,
/// `not_member`, `owner_cannot_leave`, `no_profile`, and a pantry's
/// `no_pantry`, `last_member`, `not_alone`; friends' and recipes', 5d, are
/// in `SocialRepository`), or `permission` for
/// row-level security, or `error` for anything else ([detail] says what).
class SyncRejected implements Exception {
  const SyncRejected(this.key, [this.detail]);
  final String key;
  final String? detail;

  @override
  String toString() => 'SyncRejected($key${detail == null ? '' : ': $detail'})';
}

abstract class SyncBackend {
  /// Adds or replaces [rows] in [table] (by id), all or none.
  Future<void> upsert(String table, List<ServerRow> rows);

  /// The rows of [table] this account may read whose `server_updated_at`
  /// is after [since] (all when null), oldest first, at most [limit].
  Future<List<ServerRow>> changedSince(
    String table,
    String? since, {
    required int limit,
  });

  /// The rows of [table] this account may read whose [column] is one of
  /// [values].
  Future<List<ServerRow>> select(
    String table,
    String column,
    List<String> values,
  );

  /// Calls an RPC (`create_shared_plan`, `join_shared_plan`, …).
  Future<Object?> rpc(String name, Map<String, Object?> params);

  /// Puts a photo at [path] in the `photos` bucket, replacing one there.
  /// [path] starts with the account's user id (its own folder).
  Future<void> uploadPhoto(
    String path,
    Uint8List bytes, {
    required String contentType,
  });

  /// The photo at [path] in the `photos` bucket; null when it isn't there.
  Future<Uint8List?> downloadPhoto(String path);

  /// Removes the photos at [paths] (the account's own folder) from the
  /// `photos` bucket; ones that aren't there are fine.
  Future<void> deletePhotos(List<String> paths);

  /// Something changed on the server that this account may read (Realtime):
  /// time to pull. Connected while someone listens.
  Stream<void> get nudges;

  /// The app isn't in front: [nudges] may stop until [wake].
  void rest();

  /// The app is in front again: if [nudges] lost its connection, try now.
  void wake();
}

/// No server: signed out, or accounts unavailable. Every call is offline.
class NoSyncBackend implements SyncBackend {
  const NoSyncBackend();

  @override
  Future<void> upsert(String table, List<ServerRow> rows) async =>
      throw const SyncOffline();

  @override
  Future<List<ServerRow>> changedSince(
    String table,
    String? since, {
    required int limit,
  }) async => throw const SyncOffline();

  @override
  Future<List<ServerRow>> select(
    String table,
    String column,
    List<String> values,
  ) async => throw const SyncOffline();

  @override
  Future<Object?> rpc(String name, Map<String, Object?> params) async =>
      throw const SyncOffline();

  @override
  Future<void> uploadPhoto(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async => throw const SyncOffline();

  @override
  Future<Uint8List?> downloadPhoto(String path) async =>
      throw const SyncOffline();

  @override
  Future<void> deletePhotos(List<String> paths) async =>
      throw const SyncOffline();

  @override
  Stream<void> get nudges => const Stream.empty();

  @override
  void rest() {}

  @override
  void wake() {}
}
