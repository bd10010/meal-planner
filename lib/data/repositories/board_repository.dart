import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/boards/boards.dart';
import '../db/database.dart' show newId;
import '../sync/sync_backend.dart';
import '../sync/sync_service.dart';
import 'social_repository.dart';

/// A photo of a post being written: one it has already, or one picked just
/// now, which goes up when the post is sent. It remembers where it went, so
/// trying again never sends it twice.
class BoardPhoto {
  BoardPhoto.sent(String this._remote) : picked = null;
  BoardPhoto.picked(PostPhoto this.picked);

  /// Null: the post had it already.
  final PostPhoto? picked;
  String? _remote;

  /// Where it is in the bucket, once it's there.
  String? get remote => _remote;

  /// On its way with a post, or the server may have that post, its answer
  /// lost: the file must stay.
  bool _maybeUsed = false;

  /// The same photo, also in a copy of the post fetched again.
  bool isSame(BoardPhoto other) =>
      identical(this, other) ||
      (picked == null && other.picked == null && _remote == other._remote);
}

/// Discussion boards (5f, D-320, D-322). Everything asks the server and
/// needs to be online; nothing is kept on the phone. What goes wrong is a
/// [SocialException], in words.
///
/// New things get their id here, before they're sent: sending one again
/// after an answer that never came can't post it twice.
class BoardRepository {
  BoardRepository(this._backend, {this.userId});

  final SyncBackend _backend;

  /// The account's id: photos go up into its own folder.
  final Future<String?> Function()? userId;

  bool _tidied = false;

  // Boards

  /// Every board, hidden ones too, in the order to show them.
  Future<List<Board>> boards() async {
    final out = [
      for (final b in _list(await _call('board_list', const {})))
        Board.fromJson(b),
    ];
    if (!_tidied) {
      _tidied = true;
      unawaited(_forgetRemovedPhotos());
    }
    return out;
  }

  Future<Board> createBoard(
    String id, {
    required String name,
    String about = '',
  }) => _board('create_board', {'p_id': id, 'p_name': name, 'p_about': about});

  Future<Board> updateBoard(
    String id, {
    required String name,
    String about = '',
  }) => _board('update_board', {'p_id': id, 'p_name': name, 'p_about': about});

  /// With all its posts; [restoreBoard] undoes it.
  Future<void> deleteBoard(String id) => _call('delete_board', {'p_id': id});

  Future<Board> restoreBoard(String id) =>
      _board('restore_board', {'p_id': id});

  /// Leaves it out of "All", for you alone.
  Future<void> hideBoard(String id, {required bool on}) =>
      _call('hide_board', {'p_board': id, 'p_on': on});

  // Reading

  /// Posts from the [offset]th on, of [board] or of every board you
  /// haven't hidden, with [query] in the post or a reply.
  Future<BoardPage> feed({
    String? board,
    BoardSort sort = BoardSort.active,
    String query = '',
    int offset = 0,
  }) async => BoardPage.fromJson(
    _map(
      await _call('board_feed', {
        'p_board': board,
        'p_sort': sort.key,
        'p_query': query.trim(),
        'p_offset': offset,
      }),
    ),
  );

  Future<BoardThread> thread(String postId) async => BoardThread.fromJson(
    _map(await _call('board_thread', {'p_post': postId})),
  );

  // Writing

  Future<BoardPost> addPost(
    String id, {
    required String boardId,
    required String title,
    String text = '',
    String? recipeId,
    List<BoardPhoto> photos = const [],
  }) async {
    final post = await _withPhotos(
      photos,
      (paths) => _post('add_board_post', {
        'p_id': id,
        'p_board': boardId,
        'p_title': title,
        'p_body': text,
        'p_recipe': recipeId,
        'p_photos': paths,
      }),
    );
    final same =
        post.title == title.trim().replaceAll(RegExp(r'\s+'), ' ') &&
        post.text == text.trim() &&
        post.recipeId == recipeId &&
        listEquals(post.photos, [for (final p in photos) p.remote]);
    // It was there from a try whose answer got lost, and has been changed
    // since: these are the words that count.
    return same
        ? post
        : editPost(
            id,
            title: title,
            text: text,
            recipeId: recipeId,
            photos: photos,
            had: post.photos,
          );
  }

  /// [photos]: all it has from now on. [had]: the ones it had until now;
  /// those taken off are deleted.
  Future<BoardPost> editPost(
    String id, {
    required String title,
    String text = '',
    String? recipeId,
    List<BoardPhoto> photos = const [],
    List<String> had = const [],
  }) async {
    final post = await _withPhotos(
      photos,
      (paths) => _post('edit_board_post', {
        'p_id': id,
        'p_title': title,
        'p_body': text,
        'p_recipe': recipeId,
        'p_photos': paths,
      }),
    );
    unawaited(
      _delete([
        for (final path in had)
          if (!post.photos.contains(path)) path,
      ]),
    );
    return post;
  }

  /// Taken off a post before it was sent, or the post thrown away: those
  /// that went up for it go again.
  Future<void> dropPhotos(Iterable<BoardPhoto> photos) async {
    final gone = [
      for (final p in photos)
        if (p.picked != null && p._remote != null && !p._maybeUsed) p,
    ];
    final paths = [for (final p in gone) p._remote!];
    for (final p in gone) {
      p._remote = null;
    }
    await _delete(paths);
  }

  /// Your own, or any on a board you look after. Only whoever took it down
  /// can put it back.
  Future<void> removePost(String id) =>
      _call('remove_board_post', {'p_id': id});

  Future<BoardPost> restorePost(String id) =>
      _post('restore_board_post', {'p_id': id});

  /// [parentId]: the reply it answers; null: the post.
  Future<BoardReply> addReply(
    String id, {
    required String postId,
    String? parentId,
    required String text,
  }) async {
    final reply = await _reply('add_board_reply', {
      'p_id': id,
      'p_post': postId,
      'p_parent': parentId,
      'p_body': text,
    });
    // As [addPost].
    return reply.text == text.trim() ? reply : editReply(id, text);
  }

  Future<BoardReply> editReply(String id, String text) =>
      _reply('edit_board_reply', {'p_id': id, 'p_body': text});

  Future<void> removeReply(String id) =>
      _call('remove_board_reply', {'p_id': id});

  Future<BoardReply> restoreReply(String id) =>
      _reply('restore_board_reply', {'p_id': id});

  /// Up (1), down (-1), or none (0).
  Future<BoardVotes> votePost(String id, int vote) => _vote(id, null, vote);

  Future<BoardVotes> voteReply(String id, int vote) => _vote(null, id, vote);

  // Inside

  /// Sends the [photos] that aren't up yet, then the post with all of them.
  Future<BoardPost> _withPhotos(
    List<BoardPhoto> photos,
    Future<BoardPost> Function(List<String> paths) send,
  ) async {
    final fresh = [
      for (final p in photos)
        if (!p._maybeUsed) p,
    ];
    void mark({required bool used}) {
      for (final p in fresh) {
        p._maybeUsed = used;
      }
    }

    mark(used: true);
    var asked = false;
    try {
      final toSend = [
        for (final (i, p) in photos.indexed)
          if (p._remote == null) (i + 1, p),
      ];
      if (toSend.isNotEmpty) {
        final folder = await userId?.call();
        if (folder == null) {
          throw const SocialException('Sign in to send photos.');
        }
        // Side by side, and all of them awaited even when one fails, so
        // each knows whether it's up.
        await Future.wait([
          for (final (number, p) in toSend) _upload(p, folder, number),
        ]);
      }
      asked = true;
      return await send([for (final p in photos) p._remote!]);
    } on SocialException catch (e) {
      // Only a post whose answer got lost may be there with them.
      if (!asked || !e.offline) mark(used: false);
      rethrow;
    }
  }

  Future<void> _upload(BoardPhoto photo, String folder, int number) async {
    final (:bytes, :extension) = photo.picked!;
    final path = '$folder/${newId()}$extension';
    try {
      await _backend.uploadPhoto(
        path,
        bytes,
        contentType: SyncService.photoContentType(path),
      );
    } on SyncOffline {
      throw _offline;
    } on SyncRejected {
      throw SocialException("Photo $number can't be sent. Try another.");
    }
    photo._remote = path;
  }

  Future<void> _delete(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _backend.deletePhotos(paths);
    } on Object catch (e) {
      // Nobody sees them any more; they only take up room.
      debugPrint("Boards: photos not deleted: $e");
    }
  }

  /// Photos of your posts that have been gone for a day, past any Undo.
  Future<void> _forgetRemovedPhotos() async {
    try {
      final gone = _list(await _call('removed_board_photos', const {}));
      if (gone.isEmpty) return;
      await _backend.deletePhotos([
        for (final p in gone)
          ...(p['photos'] as List? ?? const []).whereType<String>(),
      ]);
      await _call('forget_board_photos', {
        'p_ids': [for (final p in gone) p['id']],
      });
    } on Object catch (e) {
      // The next start tries again.
      debugPrint('Boards: photos of removed posts not cleared away: $e');
    }
  }

  static const _offline = SocialException("You're offline.", offline: true);

  Future<BoardVotes> _vote(String? post, String? reply, int vote) async =>
      BoardVotes.fromJson(
        _map(
          await _call('board_vote', {
            'p_post': post,
            'p_reply': reply,
            'p_value': vote,
          }),
        ),
      );

  Future<Board> _board(String rpc, Map<String, Object?> params) async =>
      Board.fromJson(_map(await _call(rpc, params)));

  Future<BoardPost> _post(String rpc, Map<String, Object?> params) async =>
      BoardPost.fromJson(_map(await _call(rpc, params)));

  Future<BoardReply> _reply(String rpc, Map<String, Object?> params) async =>
      BoardReply.fromJson(_map(await _call(rpc, params)));

  Future<Object?> _call(String rpc, Map<String, Object?> params) async {
    try {
      return await _backend.rpc(rpc, params);
    } on SyncOffline {
      throw _offline;
    } on SyncRejected catch (e) {
      throw SocialException(_words(e));
    }
  }

  static String _words(SyncRejected e) => switch (e.key) {
    'no_board' => 'This board is gone.',
    'board_taken' => "There's already a board with that name.",
    'bad_board' => 'Use 2 to $boardNameLength letters for the name.',
    'no_post' => 'This post is gone.',
    'bad_post' => "This can't be posted. Is it too long?",
    'no_reply' => 'This reply is gone.',
    'bad_reply' => "This can't be posted. Is it too long?",
    'own_vote' => "You can't vote on your own.",
    'not_yours' => "That's not yours to change.",
    _ => 'Something went wrong (${e.key}). Try again.',
  };

  static List<Map<String, Object?>> _list(Object? json) => [
    if (json is List)
      for (final e in json)
        if (e is Map) Map<String, Object?>.from(e),
  ];

  static Map<String, Object?> _map(Object? json) => json is Map
      ? Map<String, Object?>.from(json)
      : throw const SocialException(
          'The server gave an answer this app is too old for.',
        );
}
