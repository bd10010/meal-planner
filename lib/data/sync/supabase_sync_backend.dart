import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'live_updates.dart';
import 'sync_backend.dart';

/// The real [SyncBackend]: PostgREST for rows and RPCs, Realtime for
/// nudges (5c-1, D-271). Uses the client `SupabaseAccountBackend` started,
/// so its session (and row-level security's `auth.uid()`) is the
/// signed-in account's.
class SupabaseSyncBackend implements SyncBackend {
  SupabaseSyncBackend(this._client);

  final SupabaseClient _client;
  late final _live = LiveUpdates(_openChannel);
  int _channels = 0;

  /// A request that takes longer is treated as offline.
  static const _timeout = Duration(seconds: 20);

  @override
  Future<void> upsert(String table, List<ServerRow> rows) =>
      _guard(() => _client.from(table).upsert(rows));

  @override
  Future<List<ServerRow>> changedSince(
    String table,
    String? since, {
    required int limit,
  }) => _guard(() async {
    var query = _client.from(table).select();
    if (since != null) query = query.gt('server_updated_at', since);
    final rows = await query
        .order('server_updated_at', ascending: true)
        .limit(limit);
    return [for (final r in rows) Map<String, Object?>.from(r)];
  });

  @override
  Future<List<ServerRow>> select(
    String table,
    String column,
    List<String> values,
  ) => _guard(() async {
    if (values.isEmpty) return const [];
    final rows = await _client.from(table).select().inFilter(column, values);
    return [for (final r in rows) Map<String, Object?>.from(r)];
  });

  @override
  Future<Object?> rpc(String name, Map<String, Object?> params) =>
      _guard(() => _client.rpc(name, params: params));

  @override
  Future<void> uploadPhoto(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) => _guard(
    () => _client.storage
        .from('photos')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        ),
  );

  @override
  Future<Uint8List?> downloadPhoto(String path) => _guard(() async {
    try {
      return await _client.storage.from('photos').download(path);
    } on StorageException catch (e) {
      // Not there (never uploaded, or too big to go up).
      if (e.statusCode == '400' || e.statusCode == '404') return null;
      rethrow;
    }
  });

  @override
  Future<void> deletePhotos(List<String> paths) => _guard(() async {
    if (paths.isEmpty) return;
    await _client.storage.from('photos').remove(paths);
  });

  @override
  Stream<void> get nudges => _live.nudges;

  @override
  void rest() => _live.rest();

  @override
  void wake() => _live.wake();

  /// One channel for every synced table. Row-level security decides
  /// which changes this account hears about. Its status matters: joined
  /// with an expired sign-in, it says "subscribed", then an error, and
  /// stays silent after that (L-298).
  CloseLive _openChannel({
    required void Function() onChange,
    required void Function() onUp,
    required void Function() onDown,
  }) {
    // Its own name each time, so leaving an old one can't end a new one.
    var channel = _client.channel('sync-${_channels++}');
    for (final table in syncedTables) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(),
      );
    }
    channel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed) return onUp();
      debugPrint('Live updates: ${status.name} ${error ?? ''}');
      onDown();
    });
    return () async {
      try {
        await _client.removeChannel(channel);
      } on Object catch (e) {
        debugPrint("Live updates: couldn't close: $e");
      }
    };
  }

  static Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on PostgrestException catch (e) {
      // RPCs raise a bare key as the message (P0001); row-level security
      // refuses with 42501.
      if (e.code == 'P0001') throw SyncRejected(e.message);
      if (e.code == '42501') throw SyncRejected('permission', e.message);
      if (e.code == 'PGRST301' || e.code == 'PGRST303') {
        // The session's token expired or was refused: like being offline
        // until Supabase refreshes it.
        throw SyncOffline(e);
      }
      throw SyncRejected('error', '${e.code}: ${e.message}');
    } on StorageException catch (e) {
      if (e.statusCode == '401' || e.statusCode == '403') {
        throw SyncRejected('permission', e.message);
      }
      throw SyncRejected('error', '${e.statusCode}: ${e.message}');
    } on SocketException catch (e) {
      throw SyncOffline(e);
    } on ClientException catch (e) {
      throw SyncOffline(e);
    } on TimeoutException catch (e) {
      throw SyncOffline(e);
    } on AuthException catch (e) {
      throw SyncOffline(e);
    }
  }
}
