import '../../domain/boards/boards.dart';
import '../sync/sync_backend.dart';
import 'social_repository.dart';

/// Discussion boards (5f, D-320, D-322). Everything asks the server and
/// needs to be online; nothing is kept on the phone. What goes wrong is a
/// [SocialException], in words.
///
/// New things get their id here, before they're sent: sending one again
/// after an answer that never came can't post it twice.
class BoardRepository {
  BoardRepository(this._backend);

  final SyncBackend _backend;

  // Boards

  /// Every board, hidden ones too, in the order to show them.
  Future<List<Board>> boards() async => [
    for (final b in _list(await _call('board_list', const {})))
      Board.fromJson(b),
  ];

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
  }) async {
    final post = await _post('add_board_post', {
      'p_id': id,
      'p_board': boardId,
      'p_title': title,
      'p_body': text,
      'p_recipe': recipeId,
    });
    final same =
        post.title == title.trim().replaceAll(RegExp(r'\s+'), ' ') &&
        post.text == text.trim() &&
        post.recipeId == recipeId;
    // It was there from a try whose answer got lost, and has been changed
    // since: these are the words that count.
    return same
        ? post
        : editPost(id, title: title, text: text, recipeId: recipeId);
  }

  Future<BoardPost> editPost(
    String id, {
    required String title,
    String text = '',
    String? recipeId,
  }) => _post('edit_board_post', {
    'p_id': id,
    'p_title': title,
    'p_body': text,
    'p_recipe': recipeId,
  });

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
      throw const SocialException("You're offline.", offline: true);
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
