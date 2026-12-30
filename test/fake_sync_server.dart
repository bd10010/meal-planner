import 'dart:async';
import 'dart:typed_data';

import 'package:meal_planner/data/sync/sync_backend.dart';

import 'fake_boards.dart';
import 'fake_prices.dart';

/// The server for sync tests (5c-1): the tables of
/// `supabase/migrations/20261227230000_shared_plans.sql` and
/// `20261228220000_shared_pantries.sql` (5c-3), and the friends and
/// browsing of `20261229200000_friends.sql` (5d), and
/// `20261229230000_usernames.sql` (D-305), and [boards] (5f), with the same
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

  /// The next call of this RPC is done, but its answer gets lost.
  String? loseAnswerTo;

  /// The `photos` bucket (`20261228000000_photos_bucket.sql`): path →
  /// bytes. Every upload, as (user id, path), in [photoUploads].
  final photos = <String, Uint8List>{};
  final photoUploads = <(String, String)>[];

  /// `friend_links`: who asked whom, and whether it was accepted.
  final friendLinks = <({String from, String to, bool accepted})>[];

  /// `friend_codes`, by profile id.
  final friendCodes = <String, String>{};

  /// `usernames`, by profile id.
  final usernames = <String, String>{};

  /// `recipe_likes`, as (recipe id, profile id), the latest last.
  final likes = <(String, String)>{};

  /// `recipe_views`, as (recipe id, profile id), and `social_comments` by
  /// id (`20261230000000_explore.sql`, 5e).
  final views = <(String, String)>{};
  final comments = <String, Map<String, Object?>>{};

  /// `posts` by id, and `post_likes` as (post id, profile id)
  /// (`20261230100000_feed.sql`, 5e). [oldRemoval]: removed posts count as
  /// removed over an hour ago.
  final posts = <String, Map<String, Object?>>{};
  final postLikes = <(String, String)>{};
  bool oldRemoval = false;

  /// While true, a post fails for a reason of the server's own.
  bool refusePosts = false;

  /// `activity_seen`, by profile id; when each like was given.
  final activitySeen = <String, String>{};
  final _likedAt = <(String, String), String>{};

  /// Food prices from receipts (`20261231000000_food_prices.sql`).
  final prices = FakePrices();

  /// Discussion boards (`20261230200000_boards.sql`).
  late final boards = FakeBoards(
    stamp: _stamp,
    author: (profile) => switch (tables['profiles']![profile]) {
      null => null,
      final p => {
        'id': p['id'],
        'name': p['display_name'],
        'username': usernames[p['id']],
      },
    },
    recipe: (user, id) {
      if (id == null) return null;
      final r = tables['recipes']![id];
      return r != null && canBrowse(user, r)
          ? _recipeCard(r, _profileOf(user)!)
          : {'hidden': true};
    },
  );

  /// `plan_invites` (`20261230400000_plan_invites.sql`, D-345), by id.
  final planInvites =
      <String, ({String plan, String from, String to, String at})>{};

  final _changes = StreamController<void>.broadcast();

  /// The backend a phone signed in as [userId] uses.
  FakeSyncBackend as(String userId) => FakeSyncBackend._(this, userId);

  /// What signing in does (`AccountRepository.link`): the account's
  /// profile on the server.
  void addProfile(String id, String userId, String name) {
    _write('profiles', {'id': id, 'user_id': userId, 'display_name': name});
    // `private.make_username`, for plain names: samlee, samlee2, ...
    if (usernames.containsKey(id)) return;
    final base = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    var made = base;
    for (var n = 2; usernames.containsValue(made); n++) {
      made = '$base$n';
    }
    usernames[id] = made;
  }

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
    'recipes' => r['owner_id'] == _profileOf(user) || _canReadRecipe(user, r),
    _ => false,
  };

  /// A dish on a plan you're in uses it, and its owner is or was there.
  bool _canReadRecipe(String user, ServerRow r) =>
      tables['planned_meals']!.values.any(
        (m) =>
            m['recipe_id'] == r['id'] &&
            _isMember(user, m['plan_id']) &&
            tables['plan_members']!.values.any(
              (o) =>
                  o['plan_id'] == m['plan_id'] &&
                  o['profile_id'] == r['owner_id'],
            ),
      );

  // Friends and browsing (5d).

  static bool _pair(({String from, String to, bool accepted}) l, a, b) =>
      (l.from == a && l.to == b) || (l.from == b && l.to == a);

  bool _areFriends(Object? a, Object? b) =>
      friendLinks.any((l) => l.accepted && _pair(l, a, b));

  bool canBrowse(String user, ServerRow r) {
    final me = _profileOf(user);
    final visibility = r['visibility'];
    if (me == null || r['deleted_at'] != null || visibility == 'private') {
      return false;
    }
    final owner = r['owner_id'];
    return owner == me ||
        (visibility == 'public' &&
            tables['profiles']![owner]!['is_private'] != true) ||
        _areFriends(owner, me);
  }

  static Map _recipeOf(ServerRow r) => (r['data']! as Map)['recipe'] as Map;

  static Set<Object?> _photosOf(ServerRow r) => {
    ?_recipeOf(r)['coverPhoto'],
    for (final s in _recipeOf(r)['steps'] as List? ?? const [])
      ?(s as Map)['photo'],
  };

  bool _canSeePhoto(String user, String path) =>
      path.startsWith('$user/') ||
      tables['recipes']!.values.any(
        (r) =>
            _photosOf(r).contains(path) &&
            path.split('/').first ==
                tables['profiles']![r['owner_id']]!['user_id'] &&
            (canBrowse(user, r) || _canReadRecipe(user, r)),
      ) ||
      _onABoard(user, path) ||
      posts.values.any(
        (t) =>
            (t['photos']! as List).contains(path) &&
            _canSeePost(t, _profileOf(user)),
      );

  /// In a board post of its owner's: for everyone with an account.
  bool _onABoard(String user, String path) =>
      _profileOf(user) != null &&
      boards.shows(path, _profileOf(path.split('/').first));

  // Posts (5e part B).

  bool _canSeePost(Map<String, Object?>? t, String? me) =>
      t != null &&
      me != null &&
      t['deleted_at'] == null &&
      (t['author_id'] == me || _areFriends(t['author_id'], me));

  Map<String, Object?> _postLikesOf(Object? post, String me) => {
    'likes': postLikes.where((l) => l.$1 == post).length,
    'liked': postLikes.contains((post, me)),
    'liked_by': [
      for (final l in [...postLikes].reversed)
        if (l.$1 == post && l.$2 != me && _areFriends(l.$2, me)) _named(l.$2),
    ].take(3).toList(),
  };

  Map<String, Object?> _postCard(
    String user,
    Map<String, Object?> t,
    String me,
  ) {
    final r = tables['recipes']![t['recipe_id']];
    final open = r != null && canBrowse(user, r);
    return {
      'id': t['id'],
      'author_id': t['author_id'],
      'author_name': _named(t['author_id'])['name'],
      'mine': t['author_id'] == me,
      'recipe_title': t['recipe_title'],
      'recipe_id': open || t['author_id'] == me ? t['recipe_id'] : null,
      'recipe': open ? _recipeCard(r, me) : null,
      'text': t['body'],
      'photos': t['photos'],
      'created_at': t['created_at'],
      'comments': comments.values
          .where((c) => c['post_id'] == t['id'] && c['deleted_at'] == null)
          .length,
      ..._postLikesOf(t['id'], me),
    };
  }

  Map<String, Object?> _postLine(Map<String, Object?> t, String me) => {
    'id': t['id'],
    'title': t['recipe_title'],
    'mine': t['author_id'] == me,
    'photo': (t['photos']! as List).firstOrNull,
  };

  /// The owner of what a comment is on.
  Object? _ownerOfPlace(Map<String, Object?>? c) =>
      posts[c?['post_id']]?['author_id'] ??
      tables['recipes']![c?['recipe_id']]?['owner_id'];

  Map<String, Object?> _likesOf(Object? recipe, String me) => {
    'likes': likes.where((l) => l.$1 == recipe).length,
    'liked': likes.contains((recipe, me)),
    'liked_by': [
      for (final l in [...likes].reversed)
        if (l.$1 == recipe && l.$2 != me && _areFriends(l.$2, me)) _named(l.$2),
    ].take(3).toList(),
  };

  Map<String, Object?> _named(Object? person) => {
    'id': person,
    'name': tables['profiles']![person]!['display_name'],
  };

  int _commentsOn(Object? recipe) => comments.values
      .where((c) => c['recipe_id'] == recipe && c['deleted_at'] == null)
      .length;

  Map<String, Object?> _countsOf(Object? recipe, String me) => {
    ..._likesOf(recipe, me),
    'comments': _commentsOn(recipe),
    'views': views.where((v) => v.$1 == recipe).length,
  };

  Map<String, Object?> _commentCard(Map<String, Object?> c, String me) => {
    'id': c['id'],
    'author_id': c['author_id'],
    'author_name': tables['profiles']![c['author_id']]!['display_name'],
    'body': c['body'],
    'created_at': c['created_at'],
    'mine': c['author_id'] == me,
    'can_delete': c['author_id'] == me || _ownerOfPlace(c) == me,
  };

  /// `private.activity_of`, newest first.
  List<Map<String, Object?>> _activityOf(String user, String me) {
    Map<String, Object?> about(ServerRow r) => {
      'id': r['id'],
      'title': r['title'],
      'mine': r['owner_id'] == me,
      'cover': _recipeOf(r)['coverPhoto'],
    };
    final out = <Map<String, Object?>>[];
    for (final c in comments.values) {
      if (c['deleted_at'] != null || c['author_id'] == me) continue;
      final post = posts[c['post_id']];
      final r = tables['recipes']![c['recipe_id']];
      final after = comments.values.any(
        (b) =>
            b['recipe_id'] == c['recipe_id'] &&
            b['post_id'] == c['post_id'] &&
            b['author_id'] == me &&
            b['deleted_at'] == null &&
            '${b['created_at']}'.compareTo('${c['created_at']}') < 0,
      );
      final seen = post == null ? canBrowse(user, r!) : _canSeePost(post, me);
      if (!seen || (_ownerOfPlace(c) != me && !after)) continue;
      out.add({
        'kind': 'comment',
        'id': c['id'],
        'at': c['created_at'],
        'person': _named(c['author_id']),
        if (post != null) 'post': _postLine(post, me) else 'recipe': about(r!),
        'text': c['body'],
      });
    }
    for (final t in posts.values) {
      if (!_canSeePost(t, me)) continue;
      final at = [
        for (final l in postLikes)
          if (l.$1 == t['id']) _likedAt[l]!,
      ]..sort();
      final r = tables['recipes']![t['recipe_id']];
      if (t['author_id'] == me) {
        if (at.isEmpty) continue;
        out.add({
          'kind': 'likes',
          'id': t['id'],
          'at': at.last,
          'post': _postLine(t, me),
          'likes': _postLikesOf(t['id'], me),
        });
      } else if (r != null && r['owner_id'] == me && canBrowse(user, r)) {
        out.add({
          'kind': 'made',
          'id': t['id'],
          'at': t['created_at'],
          'person': _named(t['author_id']),
          'post': _postLine(t, me),
        });
      }
    }
    for (final r in rows('recipes')) {
      if (r['owner_id'] != me || !canBrowse(user, r)) continue;
      final at = [
        for (final l in likes)
          if (l.$1 == r['id']) _likedAt[l]!,
      ]..sort();
      if (at.isEmpty) continue;
      out.add({
        'kind': 'likes',
        'id': r['id'],
        'at': at.last,
        'recipe': about(r),
        'likes': _likesOf(r['id'], me),
      });
    }
    for (final l in friendLinks) {
      final made = _linkedAt[_pairKey(l.from, l.to)]!;
      if (l.to == me && !l.accepted) {
        out.add({
          'kind': 'request',
          'id': 'link-${l.from}',
          'at': made.$1,
          'person': _named(l.from),
        });
      } else if (l.accepted &&
          ((l.from == me && made.$2 != made.$1) ||
              (l.to == me && made.$2 == made.$1))) {
        out.add({
          'kind': 'friends',
          'id': 'link-${l.from}-${l.to}',
          'at': made.$2,
          'person': _named(l.from == me ? l.to : l.from),
        });
      }
    }
    for (final e in openInvites(me)) {
      out.add({'kind': 'invite', 'at': e.value.at, ..._inviteLine(e)});
    }
    final seen = activitySeen[me] ?? '';
    return [
      for (final e in out) {...e, 'new': '${e['at']}'.compareTo(seen) > 0},
    ]..sort((a, b) => '${b['at']}'.compareTo('${a['at']}'));
  }

  bool _onPlan(Object? plan, Object? person) => rows('plan_members').any(
    (m) =>
        m['plan_id'] == plan &&
        m['profile_id'] == person &&
        m['deleted_at'] == null,
  );

  /// `private.open_invites`, newest first; the server's day is its clock's.
  List<MapEntry<String, ({String plan, String from, String to, String at})>>
  openInvites(String me) => [
    for (final e in planInvites.entries)
      if (tables['shared_plans']![e.value.plan]! case final s
          when e.value.to == me &&
              s['deleted_at'] == null &&
              '${s['end_day']}'.compareTo(
                    _clock
                        .subtract(const Duration(days: 1))
                        .toIso8601String()
                        .substring(0, 10),
                  ) >=
                  0 &&
              _onPlan(e.value.plan, e.value.from) &&
              _areFriends(e.value.from, me))
        e,
  ]..sort((a, b) => b.value.at.compareTo(a.value.at));

  Map<String, Object?> _inviteLine(
    MapEntry<String, ({String plan, String from, String to, String at})> e,
  ) {
    final s = tables['shared_plans']![e.value.plan]!;
    return {
      'id': e.key,
      'person': _named(e.value.from),
      'plan': {
        for (final k in const ['id', 'name', 'start_day', 'end_day']) k: s[k],
      },
    };
  }

  static String _pairKey(String a, String b) => ([a, b]..sort()).join('|');

  /// When two people's link was made, and accepted.
  final _linkedAt = <String, (String, String?)>{};

  Map<String, Object?> _recipeCard(ServerRow r, String me) {
    final d = _recipeOf(r);
    return {
      'id': r['id'],
      'owner_id': r['owner_id'],
      'owner_name': tables['profiles']![r['owner_id']]!['display_name'],
      'friend': _areFriends(r['owner_id'], me),
      'title': r['title'],
      'cover': d['coverPhoto'],
      'total_minutes': d['totalMinutes'],
      'prep_minutes': d['prepMinutes'],
      'cook_minutes': d['cookMinutes'],
      'tags': d['tags'] ?? const [],
      'ingredients': [
        for (final i in d['ingredients'] as List? ?? const [])
          (i as Map)['name'],
      ],
      'servings': d['servings'],
      'cost_cents': d['costPerServingCents'],
      'lines': [
        for (final i in d['ingredients'] as List? ?? const [])
          {
            for (final key in const [
              'name',
              'quantity',
              'quantityMax',
              'unit',
              'note',
              'optional',
            ])
              if ((i as Map)[key] != null) key: i[key],
          },
      ],
      'created_at': r['created_at'],
      'week_likes': likes.where((l) => l.$1 == r['id']).length,
      ..._countsOf(r['id'], me),
    };
  }

  Map<String, Object?> _personCard(Object? person, String me) {
    final p = tables['profiles']![person]!;
    final link = friendLinks.where((l) => _pair(l, person, me)).firstOrNull;
    return {
      'id': p['id'],
      'name': p['display_name'],
      'username': usernames[person],
      'is_private': p['is_private'] == true,
      'status': person == me
          ? 'me'
          : link == null
          ? 'none'
          : link.accepted
          ? 'friend'
          : link.from == me
          ? 'sent'
          : 'received',
    };
  }

  static const _socialRpcs = {
    'browse_recipes',
    'search_recipes',
    'person_page',
    'open_recipe',
    'recipe_likes_of',
    'recipe_social',
    'comments_of',
    'add_comment',
    'remove_comment',
    'restore_comment',
    'my_activity',
    'activity_count',
    'mark_activity_seen',
    'like_recipe',
    'my_friends',
    'new_friend_code',
    'search_people',
    'add_friend_by_code',
    'request_friend',
    'accept_friend',
    'remove_friend',
    'set_account_private',
    'set_username',
    'friend_posts',
    'person_posts',
    'open_post',
    'add_post',
    'remove_post',
    'restore_post',
    'removed_posts',
    'forget_posts',
    'like_post',
    'people_you_may_know',
  };

  Object? _socialRpc(String user, String name, Map<String, Object?> p) {
    final me = _profileOf(user);
    if (me == null) throw const SyncRejected('no_profile');
    List<ServerRow> newest(bool Function(ServerRow) where) => [
      for (final r in rows('recipes'))
        if (canBrowse(user, r) && where(r)) r,
    ]..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    List<Object?> cards(Iterable<ServerRow> rows) => [
      for (final r in rows) _recipeCard(r, me),
    ];
    bool has(Object? text, String query) =>
        '$text'.toLowerCase().contains(query.toLowerCase());
    ServerRow recipe() {
      final r = tables['recipes']![p['p_recipe']];
      if (r == null || !canBrowse(user, r)) {
        throw const SyncRejected('no_recipe');
      }
      return r;
    }

    void link(String other, {required bool accept}) {
      final at = friendLinks.indexWhere((l) => _pair(l, me, other));
      final key = _pairKey(me, other);
      if (at < 0) {
        friendLinks.add((from: me, to: other, accepted: accept));
        final now = _stamp();
        _linkedAt[key] = (now, accept ? now : null);
      } else if (accept || friendLinks[at].to == me) {
        final l = friendLinks[at];
        friendLinks[at] = (from: l.from, to: l.to, accepted: true);
        if (!l.accepted) _linkedAt[key] = (_linkedAt[key]!.$1, _stamp());
      }
    }

    Map<String, Object?> post(Object? id) {
      final t = posts[id];
      if (!_canSeePost(t, me)) throw const SyncRejected('no_post');
      return t!;
    }

    /// Where a comment is: `private.can_see_place`.
    Map<String, Object?> place() => p['p_post'] == null
        ? {'recipe_id': recipe()['id'], 'post_id': null}
        : {'recipe_id': null, 'post_id': post(p['p_post'])['id']};

    final other = p['p_profile'] as String?;
    switch (name) {
      case 'friend_posts' || 'person_posts':
        return [
          for (final t in posts.values)
            if ((name == 'friend_posts' || t['author_id'] == other) &&
                _canSeePost(t, me))
              _postCard(user, t, me),
        ]..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
      case 'open_post':
        return _postCard(user, post(p['p_post']), me);
      case 'add_post':
        if (refusePosts) throw const SyncRejected('error', 'refused');
        final title = (p['p_title'] as String? ?? '').trim();
        final text = (p['p_text'] as String? ?? '').trim();
        final photos = [...(p['p_photos'] as List? ?? const [])];
        if (title.isEmpty ||
            text.length > 1000 ||
            photos.length > 10 ||
            photos.any((x) => !'$x'.startsWith('$user/'))) {
          throw const SyncRejected('bad_post');
        }
        final original = tables['recipes']![p['p_original']];
        final mine = tables['recipes']![p['p_recipe']];
        final id = p['p_id']! as String;
        final old = posts[id];
        if (old != null &&
            (old['author_id'] != me || old['deleted_at'] != null)) {
          throw const SyncRejected('no_post');
        }
        final t = posts[id] = {
          'id': id,
          'author_id': me,
          'recipe_id': original != null && canBrowse(user, original)
              ? original['id']
              : mine != null &&
                    (mine['owner_id'] == me || canBrowse(user, mine))
              ? mine['id']
              : null,
          'recipe_title': title,
          'body': text.isEmpty ? null : text,
          'photos': photos,
          'created_at': old?['created_at'] ?? _stamp(),
          'deleted_at': null,
        };
        return _postCard(user, t, me);
      case 'remove_post' || 'restore_post':
        final t = posts[p['p_id']];
        final remove = name == 'remove_post';
        if (t == null ||
            t['author_id'] != me ||
            (t['deleted_at'] == null) != remove) {
          throw const SyncRejected('no_post');
        }
        t['deleted_at'] = remove ? _stamp() : null;
        return null;
      case 'removed_posts':
        return [
          for (final t in posts.values)
            if (oldRemoval && t['author_id'] == me && t['deleted_at'] != null)
              {'id': t['id'], 'photos': t['photos']},
        ];
      case 'forget_posts':
        posts.removeWhere(
          (id, t) =>
              oldRemoval &&
              (p['p_ids']! as List).contains(id) &&
              t['author_id'] == me &&
              t['deleted_at'] != null,
        );
        return null;
      case 'like_post':
        final t = post(p['p_post']);
        if (t['author_id'] == me) throw const SyncRejected('own_post');
        final like = (t['id']! as String, me);
        if (p['p_on'] == true) {
          if (postLikes.add(like)) _likedAt[like] = _stamp();
        } else {
          postLikes.remove(like);
        }
        return _postLikesOf(t['id'], me);
      case 'people_you_may_know':
        final friends = [
          for (final l in friendLinks)
            if (l.accepted && (l.from == me || l.to == me))
              l.from == me ? l.to : l.from,
        ];
        return [
            for (final r in rows('profiles'))
              if (r['id'] != me &&
                  !friendLinks.any((l) => _pair(l, me, r['id'])))
                {
                  ..._personCard(r['id'], me),
                  'friends_in_common': friends
                      .where((f) => _areFriends(f, r['id']))
                      .length,
                  'recipes': newest((x) => x['owner_id'] == r['id']).length,
                },
          ]
          ..removeWhere(
            (c) => c['is_private'] == true && c['friends_in_common'] == 0,
          )
          ..sort((a, b) {
            int by(String key) => (b[key]! as int).compareTo(a[key]! as int);
            final common = by('friends_in_common');
            if (common != 0) return common;
            final recipes = by('recipes');
            return recipes != 0
                ? recipes
                : '${a['name']}'.compareTo('${b['name']}');
          });
      case 'browse_recipes':
        return cards(
          newest(
            (r) =>
                r['owner_id'] != me &&
                (p['p_friends'] != true || _areFriends(r['owner_id'], me)),
          ),
        );
      case 'search_recipes':
        final q = p['p_query']! as String;
        if (q.length < 2) return const <Object?>[];
        return cards(
          newest(
            (r) =>
                r['owner_id'] != me &&
                (has(r['title'], q) ||
                    (_recipeCard(r, me)['ingredients']! as List).any(
                      (i) => has(i, q),
                    )),
          ),
        );
      case 'person_page':
        if (tables['profiles']![other] == null) {
          throw const SyncRejected('no_person');
        }
        return {
          ..._personCard(other, me),
          'recipes': cards(newest((r) => r['owner_id'] == other)),
        };
      case 'open_recipe':
        final r = recipe();
        if (r['owner_id'] != me) views.add((r['id']! as String, me));
        return {
          'recipe': {...r},
          'owner_name': tables['profiles']![r['owner_id']]!['display_name'],
        };
      case 'recipe_likes_of':
        return _likesOf(recipe()['id'], me);
      case 'like_recipe':
        final r = recipe();
        if (r['owner_id'] == me) throw const SyncRejected('own_recipe');
        final like = (r['id']! as String, me);
        if (p['p_on'] == true) {
          if (likes.add(like)) _likedAt[like] = _stamp();
        } else {
          likes.remove(like);
        }
        return _likesOf(r['id'], me);
      case 'recipe_social':
        return _countsOf(recipe()['id'], me);
      case 'comments_of':
        final at = place();
        return [
          for (final c in comments.values)
            if (c['recipe_id'] == at['recipe_id'] &&
                c['post_id'] == at['post_id'] &&
                c['deleted_at'] == null)
              _commentCard(c, me),
        ]..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
      case 'add_comment':
        final at = place();
        final body = (p['p_body'] as String? ?? '').trim();
        if (body.isEmpty || body.length > 1000) {
          throw const SyncRejected('bad_comment');
        }
        final c = comments.putIfAbsent(
          p['p_id']! as String,
          () => {
            'id': p['p_id'],
            ...at,
            'author_id': me,
            'body': body,
            'created_at': _stamp(),
            'deleted_at': null,
          },
        );
        if (c['author_id'] != me ||
            c['recipe_id'] != at['recipe_id'] ||
            c['post_id'] != at['post_id']) {
          throw const SyncRejected('no_comment');
        }
        return _commentCard(c, me);
      case 'remove_comment':
        final c = comments[p['p_id']];
        final owner = _ownerOfPlace(c);
        if (c == null ||
            c['deleted_at'] != null ||
            (c['author_id'] != me && owner != me)) {
          throw const SyncRejected('no_comment');
        }
        c['deleted_at'] = _stamp();
        c['deleted_by'] = me;
        return null;
      case 'restore_comment':
        final c = comments[p['p_id']];
        if (c == null || c['deleted_at'] == null || c['deleted_by'] != me) {
          throw const SyncRejected('no_comment');
        }
        c['deleted_at'] = c['deleted_by'] = null;
        return null;
      case 'my_activity':
        return _activityOf(user, me);
      case 'activity_count':
        return _activityOf(user, me).where((e) => e['new'] == true).length;
      case 'mark_activity_seen':
        final until = p['p_until']! as String;
        if (until.compareTo(activitySeen[me] ?? '') > 0) {
          activitySeen[me] = until;
        }
        return null;
      case 'my_friends':
        final people = [
          for (final l in friendLinks)
            if (l.from == me || l.to == me)
              _personCard(l.from == me ? l.to : l.from, me),
        ]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
        return {
          'code': friendCodes[me] ??= _nextCode(),
          'username': usernames[me],
          'is_private': tables['profiles']![me]!['is_private'] == true,
          'people': people,
        };
      case 'new_friend_code':
        return friendCodes[me] = _nextCode();
      case 'search_people':
        final typed = (p['p_query']! as String).trim();
        final q = typed.replaceFirst(RegExp('^@+'), '').trim();
        final found = [
          if (q.length >= 2)
            for (final r in rows('profiles'))
              if (r['id'] != me &&
                  (has(usernames[r['id']], q) ||
                      (!typed.startsWith('@') && has(r['display_name'], q))))
                _personCard(r['id'], me),
        ];
        bool exact(Map<String, Object?> c) => c['username'] == q.toLowerCase();
        return [...found.where(exact), ...found.where((c) => !exact(c))];
      case 'set_username':
        final wanted = (p['p_username']! as String)
            .trim()
            .replaceFirst(RegExp('^@+'), '')
            .toLowerCase();
        if (!RegExp(r'^[a-z][a-z0-9_]{2,19}$').hasMatch(wanted)) {
          throw const SyncRejected('bad_username');
        }
        if (usernames.entries.any((e) => e.value == wanted && e.key != me)) {
          throw const SyncRejected('username_taken');
        }
        return usernames[me] = wanted;
      case 'add_friend_by_code':
        final code = (p['p_code']! as String)
            .replaceAll(RegExp('[^A-Za-z0-9]'), '')
            .toUpperCase();
        final found = friendCodes.entries
            .where((e) => e.value == code)
            .firstOrNull
            ?.key;
        if (found == null) throw const SyncRejected('no_friend_code');
        if (found == me) throw const SyncRejected('own_code');
        link(found, accept: true);
        return _personCard(found, me);
      case 'request_friend':
        if (other == me || tables['profiles']![other] == null) {
          throw const SyncRejected('no_person');
        }
        link(other!, accept: false);
        return _personCard(other, me);
      case 'accept_friend':
        final at = friendLinks.indexWhere(
          (l) => l.from == other && l.to == me && !l.accepted,
        );
        if (at >= 0) link(other!, accept: true);
        return _personCard(other, me);
      case 'remove_friend':
        friendLinks.removeWhere((l) => _pair(l, me, other));
        return _personCard(other, me);
      case 'set_account_private':
        _write('profiles', {'id': me, 'is_private': p['p_private']});
        return null;
    }
    throw SyncRejected('error', 'no RPC $name');
  }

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
    if (_socialRpcs.contains(name)) return _socialRpc(user, name, p);
    final me = _profileOf(user);
    if (FakePrices.rpcs.contains(name)) {
      if (me == null) throw const SyncRejected('no_profile');
      return prices.call(me, name, p);
    }
    if (FakeBoards.rpcs.contains(name)) {
      if (me == null) throw const SyncRejected('no_profile');
      return boards.call(user, me, name, p);
    }
    ServerRow plan(Object? id) => tables['shared_plans']![id]!;
    void owner(Object? planId) {
      if (tables['shared_plans']![planId]?['owner_id'] != me) {
        throw const SyncRejected('not_owner');
      }
    }

    void onPlan(Object? planId) {
      if (me == null) throw const SyncRejected('no_profile');
      if (!_onPlan(planId, me)) throw const SyncRejected('not_member');
    }

    void member(Object? planId, String profile, String userId) {
      // `plan_members_answer_invite`: joining answers the invite.
      planInvites.removeWhere((_, i) => i.plan == planId && i.to == profile);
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
      case 'plan_invited':
        onPlan(p['p_plan']);
        return [
          for (final i in planInvites.values)
            if (i.plan == p['p_plan']) i.to,
        ];
      case 'invite_to_plan':
        final planId = p['p_plan']! as String, to = p['p_profile']! as String;
        onPlan(planId);
        if (plan(planId)['deleted_at'] != null) {
          throw const SyncRejected('plan_deleted');
        }
        if (!_areFriends(me, to)) throw const SyncRejected('not_friends');
        if (_onPlan(planId, to)) return null;
        final old = planInvites.entries
            .where((e) => e.value.plan == planId && e.value.to == to)
            .firstOrNull;
        if (old?.value.from == me) return null;
        planInvites[old?.key ?? 'invite-${planInvites.length + 1}'] = (
          plan: planId,
          from: me!,
          to: to,
          at: _stamp(),
        );
        return null;
      case 'uninvite_from_plan':
        onPlan(p['p_plan']);
        planInvites.removeWhere(
          (_, i) => i.plan == p['p_plan'] && i.to == p['p_profile'],
        );
        return null;
      case 'my_plan_invites':
        if (me == null) throw const SyncRejected('no_profile');
        return [for (final e in openInvites(me)) _inviteLine(e)];
      case 'answer_plan_invite':
        if (me == null) throw const SyncRejected('no_profile');
        if (p['p_yes'] != true) {
          planInvites.removeWhere((k, i) => k == p['p_invite'] && i.to == me);
          return null;
        }
        final yes = openInvites(
          me,
        ).where((e) => e.key == p['p_invite']).firstOrNull;
        if (yes == null) throw const SyncRejected('no_invite');
        member(yes.value.plan, me, user);
        return {...plan(yes.value.plan)};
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
    if (server.loseAnswerTo == name) {
      server.loseAnswerTo = null;
      throw const SyncOffline();
    }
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
    // Storage says "not found" for one you may not read.
    return server._canSeePhoto(userId, path) ? server.photos[path] : null;
  }

  @override
  Future<void> deletePhotos(List<String> paths) async {
    _online();
    for (final path in paths) {
      if (path.startsWith('$userId/')) server.photos.remove(path);
    }
  }

  @override
  Stream<void> get nudges => server._changes.stream;

  @override
  void rest() {}

  @override
  void wake() {}
}
