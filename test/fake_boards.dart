import 'package:meal_planner/data/sync/sync_backend.dart';
import 'package:meal_planner/domain/boards/boards.dart';

/// `20261230200000_boards.sql` and `20261230500000_board_photos.sql` in memory, for [FakeSyncServer]: the same
/// rules, errors and answers.
class FakeBoards {
  FakeBoards({required this.stamp, required this.author, required this.recipe});

  /// The server's clock.
  final String Function() stamp;

  /// `private.board_author`, by profile id.
  final Map<String, Object?>? Function(Object? profile) author;

  /// `private.board_recipe`: what [user] may see of a recipe.
  final Object? Function(String user, String? recipe) recipe;

  static const questions = '5f000000-0000-4000-8000-000000000001';
  static const general = '5f000000-0000-4000-8000-000000000002';

  /// `app_admins`, by profile id.
  final admins = <String>{};
  final boards = <String, Map<String, Object?>>{
    questions: _board('Questions', 'Ask anything about cooking', null),
    general: _board('General', 'Everything else about food', null),
  };
  final posts = <String, Map<String, Object?>>{};
  final replies = <String, Map<String, Object?>>{};

  /// `board_votes`: (post or reply id, profile id) → 1 or -1.
  final votes = <(String, String), int>{};

  /// `board_hides`, as (board id, profile id).
  final hides = <(String, String)>{};

  static Map<String, Object?> _board(String name, String about, String? by) => {
    'name': name,
    'about': about,
    'maker': by,
    'deleted_by': null,
  };

  static const rpcs = {
    'board_list',
    'create_board',
    'update_board',
    'delete_board',
    'restore_board',
    'hide_board',
    'board_feed',
    'board_thread',
    'add_board_post',
    'edit_board_post',
    'remove_board_post',
    'restore_board_post',
    'add_board_reply',
    'edit_board_reply',
    'remove_board_reply',
    'restore_board_reply',
    'board_vote',
    'removed_board_photos',
    'forget_board_photos',
  };

  /// Posts that went more than a day ago, by id: a test says when.
  final longGone = <String>{};

  /// Whether everyone may see [path]: a live post of its owner's has it.
  /// [owner]: that account's profile id.
  bool shows(String path, String? owner) => posts.values.any(
    (p) =>
        _live(p) &&
        _live(boards[p['board']]) &&
        p['author'] == owner &&
        (p['photos']! as List).contains(path),
  );

  static bool _live(Map<String, Object?>? row) =>
      row != null && row['deleted_by'] == null;

  Map<String, Object?> _liveBoard(Object? id) =>
      _live(boards[id]) ? boards[id]! : throw const SyncRejected('no_board');

  Map<String, Object?> _livePost(Object? id) =>
      _live(posts[id]) && _live(boards[posts[id]!['board']])
      ? posts[id]!
      : throw const SyncRejected('no_post');

  Map<String, Object?> _liveReply(Object? id) {
    final r = replies[id];
    if (!_live(r)) throw const SyncRejected('no_reply');
    try {
      _livePost(r!['post']);
    } on SyncRejected {
      throw const SyncRejected('no_reply');
    }
    return r;
  }

  bool _keeps(Object? board, String me) =>
      admins.contains(me) || boards[board]!['maker'] == me;

  Map<String, Object?> _votesOf(String id, String me) => {
    'score': votes.entries
        .where((v) => v.key.$1 == id)
        .fold<int>(0, (n, v) => n + v.value),
    'my_vote': votes[(id, me)] ?? 0,
  };

  Map<String, Object?> _boardCard(String id, String me) => {
    'id': id,
    'name': boards[id]!['name'],
    'about': boards[id]!['about'],
    'posts': posts.values.where((p) => p['board'] == id && _live(p)).length,
    'keeper': _keeps(id, me),
    'hidden': hides.contains((id, me)),
  };

  Iterable<Map<String, Object?>> _repliesTo(Object? post) =>
      replies.values.where((r) => r['post'] == post);

  Map<String, Object?> _postCard(
    String id,
    String user,
    String me, {
    bool whole = true,
  }) {
    final p = posts[id]!;
    final body = p['body']! as String;
    return {
      'id': id,
      'board_id': p['board'],
      'board_name': boards[p['board']]!['name'],
      'author': author(p['author']),
      'title': p['title'],
      'body': whole || body.length <= 280 ? body : body.substring(0, 280),
      'photos': p['photos'],
      'recipe': recipe(user, p['recipe'] as String?),
      'created_at': p['created_at'],
      'edited': p['edited'] == true,
      'replies': _repliesTo(id).where(_live).length,
      'mine': p['author'] == me,
      'can_remove': p['author'] == me || _keeps(p['board'], me),
      ..._votesOf(id, me),
      if (p['author'] == me) 'recipe_id': p['recipe'],
    };
  }

  Map<String, Object?> _replyCard(String id, String me) {
    final r = replies[id]!;
    if (!_live(r)) {
      return {
        'id': id,
        'parent_id': r['parent'],
        'created_at': r['created_at'],
        'deleted': true,
      };
    }
    return {
      'id': id,
      'parent_id': r['parent'],
      'author': author(r['author']),
      'body': r['body'],
      'created_at': r['created_at'],
      'edited': r['edited'] == true,
      'mine': r['author'] == me,
      'can_remove': r['author'] == me || _keeps(posts[r['post']]!['board'], me),
      ..._votesOf(id, me),
    };
  }

  static String _line(Object? text) =>
      '${text ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Checks a name and what it's about; [id]: the board that may have it.
  (String, String) _named(Map<String, Object?> p, String id) {
    final name = _line(p['p_name']), about = _line(p['p_about']);
    if (name.length < 2 ||
        name.length > boardNameLength ||
        about.length > boardAboutLength) {
      throw const SyncRejected('bad_board');
    }
    _free(name, id);
    return (name, about);
  }

  void _free(Object? name, String id) {
    String key(Object? n) => '$n'.toLowerCase().replaceAll(RegExp(r'\s'), '');
    if (boards.entries.any(
      (b) => b.key != id && _live(b.value) && key(b.value['name']) == key(name),
    )) {
      throw const SyncRejected('board_taken');
    }
  }

  Object? call(String user, String me, String rpc, Map<String, Object?> p) {
    final id = p['p_id'] as String? ?? '';
    final body = '${p['p_body'] ?? ''}'.trim();
    void mustWrite(Map<String, Object?> row) {
      if (row['author'] != me) throw const SyncRejected('not_yours');
    }

    void mustKeep(Object? board, [Map<String, Object?>? row]) {
      if (row?['author'] != me && !_keeps(board, me)) {
        throw const SyncRejected('not_yours');
      }
    }

    /// Undo, for whoever took it down.
    void putBack(Map<String, Object?>? row, String gone) {
      if (row == null || row['deleted_by'] != me) throw SyncRejected(gone);
      row['deleted_by'] = null;
    }

    String title() {
      final title = _line(p['p_title']);
      if (title.isEmpty ||
          title.length > postTitleLength ||
          body.length > postTextLength) {
        throw const SyncRejected('bad_post');
      }
      return title;
    }

    /// Null: not sent, as by a build that doesn't know them.
    List<Object?>? photos() {
      final photos = p['p_photos'] as List?;
      if (photos != null &&
          (photos.length > maxBoardPhotos ||
              photos.any((x) => !'$x'.startsWith('$user/')))) {
        throw const SyncRejected('bad_post');
      }
      return photos == null ? null : [...photos];
    }

    void replyText() {
      if (body.isEmpty || body.length > postTextLength) {
        throw const SyncRejected('bad_reply');
      }
    }

    switch (rpc) {
      case 'board_list':
        return [
          for (final b in boards.keys)
            if (_live(boards[b])) _boardCard(b, me),
        ];
      case 'create_board':
        final (name, about) = _named(p, id);
        boards.putIfAbsent(id, () => _board(name, about, me));
        if (boards[id]!['maker'] != me || !_live(boards[id])) {
          throw const SyncRejected('bad_board');
        }
        return _boardCard(id, me);
      case 'update_board':
        _liveBoard(id);
        mustKeep(id);
        final (name, about) = _named(p, id);
        boards[id]!.addAll({'name': name, 'about': about});
        return _boardCard(id, me);
      case 'delete_board':
        _liveBoard(id);
        mustKeep(id);
        boards[id]!['deleted_by'] = me;
        return null;
      case 'restore_board':
        if (boards[id]?['deleted_by'] == me) _free(boards[id]!['name'], id);
        putBack(boards[id], 'no_board');
        return _boardCard(id, me);
      case 'hide_board':
        final hide = (p['p_board']! as String, me);
        p['p_on'] == true ? hides.add(hide) : hides.remove(hide);
        return null;
      case 'board_feed':
        final board = p['p_board'];
        if (board != null) _liveBoard(board);
        final query = '${p['p_query'] ?? ''}'.trim().toLowerCase();
        bool has(Object? text) => '$text'.toLowerCase().contains(query);
        String active(String post) => [
          posts[post]!['created_at']! as String,
          for (final r in _repliesTo(post))
            if (_live(r)) r['created_at']! as String,
        ].reduce((a, b) => a.compareTo(b) > 0 ? a : b);
        int score(String post) => _votesOf(post, me)['score']! as int;
        final found =
            [
              for (final MapEntry(key: post, value: row) in posts.entries)
                if (_live(row) &&
                    _live(boards[row['board']]) &&
                    (board == null
                        ? !hides.contains((row['board'], me))
                        : row['board'] == board) &&
                    (has(row['title']) ||
                        has(row['body']) ||
                        _repliesTo(
                          post,
                        ).any((r) => _live(r) && has(r['body']))))
                  post,
            ]..sort((a, b) {
              if (p['p_sort'] == 'top') {
                final by = score(b).compareTo(score(a));
                if (by != 0) return by;
              }
              return p['p_sort'] == 'new'
                  ? '${posts[b]!['created_at']}'.compareTo(
                      '${posts[a]!['created_at']}',
                    )
                  : active(b).compareTo(active(a));
            });
        final from = p['p_offset'] as int? ?? 0;
        return {
          'posts': [
            for (final post in found.skip(from).take(30))
              _postCard(post, user, me, whole: false),
          ],
          'more': found.length > from + 30,
        };
      case 'board_thread':
        final post = p['p_post']! as String;
        _livePost(post);
        final kept = <Object?>{};
        for (final MapEntry(:key, :value) in replies.entries) {
          if (value['post'] != post || !_live(value)) continue;
          Object? up = key;
          while (up != null && kept.add(up)) {
            up = replies[up]!['parent'];
          }
        }
        return {
          'post': _postCard(post, user, me),
          'replies': [
            for (final r in replies.keys)
              if (kept.contains(r)) _replyCard(r, me),
          ],
        };
      case 'add_board_post':
        _liveBoard(p['p_board']);
        final text = title();
        final sent = photos() ?? const [];
        posts.putIfAbsent(
          id,
          () => {
            'board': p['p_board'],
            'author': me,
            'title': text,
            'body': body,
            'recipe': p['p_recipe'],
            'photos': sent,
            'created_at': stamp(),
          },
        );
        if (posts[id]!['author'] != me || !_live(posts[id])) {
          throw const SyncRejected('bad_post');
        }
        return _postCard(id, user, me);
      case 'edit_board_post':
        final row = _livePost(id);
        mustWrite(row);
        final next = {'title': title(), 'body': body, 'recipe': p['p_recipe']};
        final kept = photos() ?? row['photos']! as List;
        if (next.entries.any((e) => row[e.key] != e.value) ||
            '$kept' != '${row['photos']}') {
          row.addAll({...next, 'photos': kept, 'edited': true});
        }
        return _postCard(id, user, me);
      case 'removed_board_photos':
        return [
          for (final MapEntry(key: post, value: row) in posts.entries)
            if (longGone.contains(post) &&
                row['author'] == me &&
                (row['photos']! as List).isNotEmpty)
              {'id': post, 'photos': row['photos']},
        ];
      case 'forget_board_photos':
        for (final post in p['p_ids']! as List) {
          if (longGone.contains(post) && posts[post]!['author'] == me) {
            posts[post]!['photos'] = const <Object?>[];
          }
        }
        return null;
      case 'remove_board_post':
        final row = _livePost(id);
        mustKeep(row['board'], row);
        row['deleted_by'] = me;
        return null;
      case 'restore_board_post':
        putBack(posts[id], 'no_post');
        return _postCard(id, user, me);
      case 'add_board_reply':
        _livePost(p['p_post']);
        final parent = p['p_parent'];
        if (parent != null && _liveReply(parent)['post'] != p['p_post']) {
          throw const SyncRejected('no_reply');
        }
        replyText();
        replies.putIfAbsent(
          id,
          () => {
            'post': p['p_post'],
            'parent': parent,
            'author': me,
            'body': body,
            'created_at': stamp(),
          },
        );
        if (replies[id]!['author'] != me || !_live(replies[id])) {
          throw const SyncRejected('bad_reply');
        }
        return _replyCard(id, me);
      case 'edit_board_reply':
        final row = _liveReply(id);
        mustWrite(row);
        replyText();
        if (row['body'] != body) row.addAll({'body': body, 'edited': true});
        return _replyCard(id, me);
      case 'remove_board_reply':
        final row = _liveReply(id);
        mustKeep(posts[row['post']]!['board'], row);
        row['deleted_by'] = me;
        return null;
      case 'restore_board_reply':
        putBack(replies[id], 'no_reply');
        return _replyCard(id, me);
      case 'board_vote':
        final post = p['p_post'] as String?, reply = p['p_reply'] as String?;
        final row = post != null ? _livePost(post) : _liveReply(reply);
        if (row['author'] == me) throw const SyncRejected('own_vote');
        final vote = ((post ?? reply)!, me);
        final value = p['p_value']! as int;
        value == 0 ? votes.remove(vote) : votes[vote] = value;
        return _votesOf(vote.$1, me);
    }
    throw SyncRejected('error', 'no RPC $rpc');
  }
}
