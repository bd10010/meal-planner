import 'dart:async';
import 'dart:typed_data';

import 'package:meal_planner/data/sync/sync_backend.dart';

/// The server for sync tests (5c-1): the tables of
/// `supabase/migrations/20261227230000_shared_plans.sql` and
/// `20261228220000_shared_pantries.sql` (5c-3), with the same
/// row-level security and RPCs, in memory. Each phone talks to it through
/// [as], acting as one account. `server_updated_at` comes from a clock
/// that moves 1 ms per write, so the 5 s overlap re-reads rows (as it
/// would on the real server).
class FakeSyncServer {
  final tables = <String, Map<String, ServerRow>>{
    for (final t in syncedTables) t: {},
  };
  var _clock = DateTime.utc(2027, 1, 1, 12);

  /// While true, every call fails as offline.
  bool offline = false;

  /// The `photos` bucket (`20261228000000_photos_bucket.sql`): path →
  /// bytes. Every upload, as (user id, path), in [photoUploads].
  final photos = <String, Uint8List>{};
  final photoUploads = <(String, String)>[];

  final _changes = StreamController<void>.broadcast();

  /// The backend a phone signed in as [userId] uses.
  FakeSyncBackend as(String userId) => FakeSyncBackend._(this, userId);

  /// What signing in does (`AccountRepository.link`): the account's
  /// profile on the server.
  void addProfile(String id, String userId, String name) =>
      _write('profiles', {'id': id, 'user_id': userId, 'display_name': name});

  ServerRow? row(String table, String id) => tables[table]![id];

  List<ServerRow> rows(String table) => [...tables[table]!.values];

  String _stamp() =>
      (_clock = _clock.add(const Duration(milliseconds: 1))).toIso8601String();

  void _write(String table, ServerRow row) {
    final id = row['id']! as String;
    final now = _stamp();
    final old = tables[table]![id];
    tables[table]![id] = {
      'created_at': now,
      'updated_at': now,
      'deleted_at': null,
      ...?old,
      ...row,
      'server_updated_at': now,
    };
    _changes.add(null);
  }

  // Row-level security, as the migration's policies and helpers.

  String? _profileOf(String user) {
    for (final p in tables['profiles']!.values) {
      if (p['user_id'] == user && p['deleted_at'] == null) {
        return p['id']! as String;
      }
    }
    return null;
  }

  bool _isMember(String user, Object? plan) =>
      tables['plan_members']!.values.any(
        (m) =>
            m['plan_id'] == plan &&
            m['user_id'] == user &&
            m['deleted_at'] == null,
      );

  bool _isPantryMember(String user, Object? pantry) =>
      tables['pantry_members']!.values.any(
        (m) =>
            m['pantry_id'] == pantry &&
            m['user_id'] == user &&
            m['deleted_at'] == null,
      );

  /// Whether [user] is in a plan or pantry that [profile] is or was in.
  bool _sharesWith(String user, Object? profile) =>
      [('plan_members', 'plan_id'), ('pantry_members', 'pantry_id')].any(
        (t) => tables[t.$1]!.values.any(
          (mine) =>
              mine['user_id'] == user &&
              mine['deleted_at'] == null &&
              tables[t.$1]!.values.any(
                (theirs) =>
                    theirs[t.$2] == mine[t.$2] &&
                    theirs['profile_id'] == profile,
              ),
        ),
      );

  bool _isMealMember(String user, Object? meal) =>
      _isMember(user, tables['planned_meals']![meal]?['plan_id']);

  bool _canRead(String user, String table, ServerRow r) => switch (table) {
    'profiles' => r['user_id'] == user || _sharesWith(user, r['id']),
    'shared_pantries' => _isPantryMember(user, r['id']),
    'pantry_members' =>
      r['user_id'] == user || _isPantryMember(user, r['pantry_id']),
    'pantry_items' => _isPantryMember(user, r['pantry_id']),
    'shared_plans' => _isMember(user, r['id']),
    'plan_members' => r['user_id'] == user || _isMember(user, r['plan_id']),
    'planned_meals' => _isMember(user, r['plan_id']),
    'meal_eaters' => _isMealMember(user, r['meal_id']),
    'recipes' =>
      r['owner_id'] == _profileOf(user) ||
          tables['planned_meals']!.values.any(
            (m) => m['recipe_id'] == r['id'] && _isMember(user, m['plan_id']),
          ),
    _ => false,
  };

  bool _canWrite(String user, String table, ServerRow row) {
    final old = tables[table]![row['id']];
    final merged = {...?old, ...row};
    switch (table) {
      case 'planned_meals':
        return (old == null || _isMember(user, old['plan_id'])) &&
            _isMember(user, merged['plan_id']);
      case 'meal_eaters':
        return (old == null || _isMealMember(user, old['meal_id'])) &&
            _isMealMember(user, merged['meal_id']);
      case 'recipes':
        final me = _profileOf(user);
        return (old == null || old['owner_id'] == me) &&
            merged['owner_id'] == me;
      case 'pantry_items':
        return (old == null || _isPantryMember(user, old['pantry_id'])) &&
            _isPantryMember(user, merged['pantry_id']);
      default:
        // profiles go through AccountBackend; plans and members only
        // through RPCs.
        return false;
    }
  }

  // RPCs, as the migration's.

  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  var _codes = 0;

  Object? _pantryRpc(String user, String name, Map<String, Object?> p) {
    final me = _profileOf(user);
    final id = p['p_pantry'];
    ServerRow pantry(Object? id) => {...tables['shared_pantries']![id]!};
    Iterable<ServerRow> members(Object? id) =>
        rows('pantry_members').where((m) => m['pantry_id'] == id);
    int others() {
      if (!_isPantryMember(user, id)) throw const SyncRejected('not_member');
      return members(
        id,
      ).where((m) => m['user_id'] != user && m['deleted_at'] == null).length;
    }

    void join(Object? id) {
      if (me == null) throw const SyncRejected('no_profile');
      final mine = members(id).where((m) => m['profile_id'] == me).firstOrNull;
      if (mine != null && mine['deleted_at'] == null) return;
      _write('pantry_members', {
        'id': mine?['id'] ?? 'pm-${tables['pantry_members']!.length + 1}',
        'pantry_id': id,
        'profile_id': me,
        'user_id': user,
        'deleted_at': null,
      });
    }

    switch (name) {
      case 'create_shared_pantry':
        if (me == null) throw const SyncRejected('no_profile');
        _write('shared_pantries', {
          'id': p['p_id'],
          'name': p['p_name'],
          'invite_code': _nextCode(),
        });
        join(p['p_id']);
        return pantry(p['p_id']);
      case 'join_shared_pantry':
        final code = (p['p_code']! as String)
            .replaceAll(RegExp('[^A-Za-z0-9]'), '')
            .toUpperCase();
        final found = rows('shared_pantries')
            .where((s) => s['invite_code'] == code && s['deleted_at'] == null)
            .firstOrNull;
        if (found == null) throw const SyncRejected('no_pantry');
        join(found['id']);
        return pantry(found['id']);
      case 'leave_shared_pantry':
        if (others() == 0) throw const SyncRejected('last_member');
        final mine = members(id).firstWhere((m) => m['profile_id'] == me);
        _write('pantry_members', {'id': mine['id'], 'deleted_at': _stamp()});
        return null;
      case 'rename_shared_pantry':
        others();
        _write('shared_pantries', {'id': id, 'name': p['p_name']});
        return null;
      case 'delete_shared_pantry':
        if (others() > 0) throw const SyncRejected('not_alone');
        _write('shared_pantries', {'id': id, 'deleted_at': _stamp()});
        return null;
      case 'restore_shared_pantry':
        others();
        _write('shared_pantries', {'id': id, 'deleted_at': null});
        return pantry(id);
    }
    throw SyncRejected('error', 'no RPC $name');
  }

  /// Invite codes in order, so tests can know them: `2222222A`, …
  String _nextCode() {
    var n = ++_codes;
    final out = StringBuffer();
    for (var i = 0; i < 8; i++) {
      out.write(_alphabet[n % 32]);
      n ~/= 32;
    }
    return out.toString().split('').reversed.join();
  }

  Object? _rpc(String user, String name, Map<String, Object?> p) {
    if (name.endsWith('_shared_pantry')) return _pantryRpc(user, name, p);
    final me = _profileOf(user);
    ServerRow plan(Object? id) => tables['shared_plans']![id]!;
    void owner(Object? planId) {
      if (tables['shared_plans']![planId]?['owner_id'] != me) {
        throw const SyncRejected('not_owner');
      }
    }

    void member(Object? planId, String profile, String userId) {
      final existing = tables['plan_members']!.values.where(
        (m) => m['plan_id'] == planId && m['profile_id'] == profile,
      );
      if (existing.isEmpty) {
        _write('plan_members', {
          'id': 'member-${tables['plan_members']!.length + 1}',
          'plan_id': planId,
          'profile_id': profile,
          'user_id': userId,
        });
      } else if (existing.first['deleted_at'] != null) {
        _write('plan_members', {
          'id': existing.first['id'],
          'deleted_at': null,
          'user_id': userId,
        });
      }
    }

    switch (name) {
      case 'create_shared_plan':
        if (me == null) throw const SyncRejected('no_profile');
        _write('shared_plans', {
          'id': p['p_id'],
          'name': p['p_name'],
          'start_day': p['p_start_day'],
          'end_day': p['p_end_day'],
          'owner_id': me,
          'invite_code': _nextCode(),
        });
        member(p['p_id'], me, user);
        return {...plan(p['p_id'])};
      case 'join_shared_plan':
        if (me == null) throw const SyncRejected('no_profile');
        final code = (p['p_code']! as String)
            .replaceAll(RegExp('[^A-Za-z0-9]'), '')
            .toUpperCase();
        final found = tables['shared_plans']!.values.where(
          (s) => s['invite_code'] == code && s['deleted_at'] == null,
        );
        if (found.isEmpty) throw const SyncRejected('no_plan');
        member(found.first['id'], me, user);
        return {...found.first};
      case 'leave_shared_plan':
        final planId = p['p_plan'];
        if (!_isMember(user, planId)) throw const SyncRejected('not_member');
        final s = plan(planId);
        if (s['owner_id'] == me && s['deleted_at'] == null) {
          throw const SyncRejected('owner_cannot_leave');
        }
        final now = _stamp();
        for (final m in rows('plan_members')) {
          if (m['plan_id'] == planId &&
              m['profile_id'] == me &&
              m['deleted_at'] == null) {
            _write('plan_members', {'id': m['id'], 'deleted_at': now});
          }
        }
        for (final m in rows('planned_meals')) {
          if (m['plan_id'] == planId && m['claimed_by'] == me) {
            _write('planned_meals', {'id': m['id'], 'claimed_by': null});
          }
        }
        for (final e in rows('meal_eaters')) {
          if (tables['planned_meals']![e['meal_id']]?['plan_id'] == planId &&
              e['profile_id'] == me &&
              e['deleted_at'] == null) {
            _write('meal_eaters', {'id': e['id'], 'deleted_at': now});
          }
        }
        return null;
      case 'make_plan_owner':
        owner(p['p_plan']);
        final isMember = tables['plan_members']!.values.any(
          (m) =>
              m['plan_id'] == p['p_plan'] &&
              m['profile_id'] == p['p_profile'] &&
              m['deleted_at'] == null,
        );
        if (!isMember) throw const SyncRejected('not_member');
        _write('shared_plans', {'id': p['p_plan'], 'owner_id': p['p_profile']});
        return null;
      case 'update_shared_plan':
        owner(p['p_plan']);
        _write('shared_plans', {
          'id': p['p_plan'],
          'name': p['p_name'],
          'start_day': p['p_start_day'],
          'end_day': p['p_end_day'],
        });
        return null;
      case 'delete_shared_plan':
        owner(p['p_plan']);
        if (plan(p['p_plan'])['deleted_at'] == null) {
          _write('shared_plans', {'id': p['p_plan'], 'deleted_at': _stamp()});
        }
        return null;
      case 'restore_shared_plan':
        owner(p['p_plan']);
        if (plan(p['p_plan'])['deleted_at'] != null) {
          _write('shared_plans', {'id': p['p_plan'], 'deleted_at': null});
        }
        return null;
    }
    throw SyncRejected('error', 'no RPC $name');
  }
}

/// One account's view of [FakeSyncServer].
class FakeSyncBackend implements SyncBackend {
  FakeSyncBackend._(this.server, this.userId);

  final FakeSyncServer server;
  final String userId;

  /// Every upsert, as (table, row ids).
  final pushes = <(String, List<String>)>[];

  void _online() {
    if (server.offline) throw const SyncOffline();
  }

  /// JSON as it would cross the wire: a copy, so nothing is shared.
  static ServerRow _copy(ServerRow r) => {
    for (final e in r.entries)
      e.key: e.value is Map
          ? Map<String, Object?>.from(e.value! as Map)
          : e.value,
  };

  @override
  Future<void> upsert(String table, List<ServerRow> rows) async {
    _online();
    for (final r in rows) {
      if (!server._canWrite(userId, table, r)) {
        throw SyncRejected('permission', '$table ${r['id']}');
      }
    }
    pushes.add((table, [for (final r in rows) r['id']! as String]));
    for (final r in rows) {
      server._write(table, _copy(r));
    }
  }

  @override
  Future<List<ServerRow>> changedSince(
    String table,
    String? since, {
    required int limit,
  }) async {
    _online();
    final after = since == null ? null : DateTime.parse(since);
    final rows =
        [
          for (final r in server.tables[table]!.values)
            if (server._canRead(userId, table, r) &&
                (after == null ||
                    DateTime.parse(
                      r['server_updated_at']! as String,
                    ).isAfter(after)))
              r,
        ]..sort(
          (a, b) => (a['server_updated_at']! as String).compareTo(
            b['server_updated_at']! as String,
          ),
        );
    return [for (final r in rows.take(limit)) _copy(r)];
  }

  @override
  Future<List<ServerRow>> select(
    String table,
    String column,
    List<String> values,
  ) async {
    _online();
    return [
      for (final r in server.tables[table]!.values)
        if (values.contains(r[column]) && server._canRead(userId, table, r))
          _copy(r),
    ];
  }

  @override
  Future<Object?> rpc(String name, Map<String, Object?> params) async {
    _online();
    final out = server._rpc(userId, name, params);
    return out is ServerRow ? _copy(out) : out;
  }

  @override
  Future<void> uploadPhoto(
    String path,
    Uint8List bytes, {
    required String contentType,
  }) async {
    _online();
    // Each account writes only its own folder.
    if (!path.startsWith('$userId/')) {
      throw SyncRejected('permission', 'photos/$path');
    }
    if (bytes.length > 10485760) throw const SyncRejected('error', 'too big');
    server.photoUploads.add((userId, path));
    server.photos[path] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> downloadPhoto(String path) async {
    _online();
    return server.photos[path];
  }

  @override
  Stream<void> get nudges => server._changes.stream;

  @override
  void rest() {}

  @override
  void wake() {}
}
