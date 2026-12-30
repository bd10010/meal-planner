import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/boards/boards.dart';

/// Boards ask the server and keep the answer while they're looked at; no
/// automatic retries: the screens say "You're offline" with a button.
Duration? _noRetry(int count, Object error) => null;

/// Every board, hidden ones too, and when that was asked.
final boardListProvider = FutureProvider<({List<Board> boards, DateTime at})>(
  retry: _noRetry,
  (ref) async {
    final repo = ref.watch(boardRepositoryProvider);
    final now = ref.watch(clockProvider);
    if (repo == null) return (boards: const <Board>[], at: now());
    return (boards: await repo.boards(), at: now());
  },
);

/// The board picked, by id; null: All. Kept while the app runs.
final pickedBoardProvider = NotifierProvider<PickedBoard, String?>(
  PickedBoard.new,
);

class PickedBoard extends Notifier<String?> {
  @override
  String? build() => null;

  void pick(String? id) {
    state = id;
    if (id != null) {
      unawaited(ref.read(settingsRepositoryProvider).addBoardOpened(id));
    }
  }
}

/// The boards opened last, the newest first; they keep a chip (D-323).
final boardsOpenedProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(settingsRepositoryProvider).watchBoardsOpened(),
);

/// The search box is open; back closes it first ([HomeShell]).
final boardSearchProvider = NotifierProvider<BoardSearch, bool>(
  BoardSearch.new,
);

class BoardSearch extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

final boardSortProvider = NotifierProvider<BoardSortChoice, BoardSort>(
  BoardSortChoice.new,
);

class BoardSortChoice extends Notifier<BoardSort> {
  @override
  BoardSort build() => BoardSort.active;

  void pick(BoardSort sort) => state = sort;
}

/// The board shown: the one picked while it's still there, else null
/// (All). A function, not one more provider in the chain (L-305).
Board? shownBoardOf(List<Board> boards, String? picked) =>
    boards.where((b) => b.id == picked).firstOrNull;

/// Which posts: of a board (null: all), in what order, with what in them.
typedef PostsAsked = ({String? board, BoardSort sort, String query});

final boardPostsProvider = AsyncNotifierProvider.autoDispose
    .family<BoardPosts, BoardPage, PostsAsked>(BoardPosts.new, retry: _noRetry);

class BoardPosts extends AsyncNotifier<BoardPage> {
  BoardPosts(this.asked);

  final PostsAsked asked;

  Future<BoardPage> _fetch(BoardRepository repo, int offset) async {
    final page = await repo.feed(
      board: asked.board,
      sort: asked.sort,
      query: asked.query,
      offset: offset,
    );
    if (ref.mounted) {
      ref.read(voteChangesProvider.notifier).forget([
        for (final p in page.posts) p.id,
      ]);
    }
    return page;
  }

  @override
  Future<BoardPage> build() async {
    final repo = ref.watch(boardRepositoryProvider);
    if (repo == null) return const BoardPage();
    // Asked again: as many as were there, so the list keeps its place.
    final had = state.value?.posts.length ?? 0;
    var page = await _fetch(repo, 0);
    while (page.more && page.posts.length < had && ref.mounted) {
      page = page.followedBy(await _fetch(repo, page.posts.length));
    }
    return page;
  }

  /// The next ones, after those here. Throws what went wrong; what's here
  /// stays.
  Future<void> more() async {
    final repo = ref.read(boardRepositoryProvider);
    final here = state.value;
    if (repo == null || here == null || !here.more) return;
    final next = await _fetch(repo, here.posts.length);
    // Asked again from the start meanwhile: that answer counts.
    if (!ref.mounted || !identical(state.value, here)) return;
    state = AsyncData(here.followedBy(next));
  }
}

/// A post with its replies; null signed out.
final boardThreadProvider = FutureProvider.autoDispose
    .family<BoardThread?, String>(retry: _noRetry, (ref, id) async {
      final repo = ref.watch(boardRepositoryProvider);
      if (repo == null) return null;
      final thread = await repo.thread(id);
      if (ref.mounted) {
        ref.read(voteChangesProvider.notifier).forget([
          id,
          for (final r in thread.replies) r.id,
        ]);
      }
      return thread;
    });

/// Votes given since the posts were fetched, by post or reply id, so the
/// list and the post's page both show them at once. The order stays as it
/// was fetched: nothing jumps away under the finger.
final voteChangesProvider =
    NotifierProvider<VoteChanges, Map<String, BoardVotes>>(VoteChanges.new);

class VoteChanges extends Notifier<Map<String, BoardVotes>> {
  @override
  Map<String, BoardVotes> build() {
    // Another account has its own.
    ref.watch(boardRepositoryProvider);
    return const {};
  }

  void put(String id, BoardVotes votes) => state = {...state, id: votes};

  /// Just fetched: the server's numbers are newer.
  void forget(Iterable<String> ids) {
    if (!ids.any(state.containsKey)) return;
    state = {...state}..removeWhere((id, _) => ids.contains(id));
  }
}

/// What's being written, kept while the app runs, so going back, or a
/// swipe that closes the sheet, never loses it. A post by its id, or
/// [newPost] for a new one; a reply by [replyKey].
class BoardPostDraft {
  const BoardPostDraft({
    required this.id,
    this.boardId,
    this.title = '',
    this.text = '',
    this.recipeId,
    this.photos = const [],
  });

  /// The id it will have: sending it again can't post it twice.
  final String id;

  /// Null: the board shown, else the first.
  final String? boardId;
  final String title;
  final String text;
  final String? recipeId;
  final List<BoardPhoto> photos;

  BoardPostDraft copyWith({
    String? boardId,
    String? title,
    String? text,
    String? Function()? recipeId,
    List<BoardPhoto>? photos,
  }) => BoardPostDraft(
    id: id,
    boardId: boardId ?? this.boardId,
    title: title ?? this.title,
    text: text ?? this.text,
    recipeId: recipeId == null ? this.recipeId : recipeId(),
    photos: photos ?? this.photos,
  );
}

const newPost = 'new';
String replyKey(String postId, String? parentId) =>
    'reply:$postId/${parentId ?? ''}';

final boardDraftsProvider =
    NotifierProvider<BoardDrafts, Map<String, BoardPostDraft>>(BoardDrafts.new);

class BoardDrafts extends Notifier<Map<String, BoardPostDraft>> {
  @override
  Map<String, BoardPostDraft> build() {
    // Signing out leaves nothing for the next person.
    ref.watch(boardRepositoryProvider);
    return const {};
  }

  void keep(String key, BoardPostDraft draft) => state = {...state, key: draft};

  void drop(String key) => state = {...state}..remove(key);
}

/// "Everyone can read what you post" was read (D-322).
final boardsNoteReadProvider = StreamProvider<bool>(
  (ref) => ref.watch(settingsRepositoryProvider).watchBoardsNoteRead(),
);

/// Something was posted, changed or taken down. The whole app's providers:
/// Undo can come after the page that asked has closed.
void refreshBoards(ProviderContainer app, {String? post}) {
  app
    ..invalidate(boardListProvider)
    ..invalidate(boardPostsProvider);
  if (post != null) app.invalidate(boardThreadProvider(post));
}

/// Back in the app, or on the Boards tab: asked again when it's been five
/// minutes. What was there stays on screen meanwhile.
void refreshBoardsIfOld(WidgetRef ref) {
  if (!ref.exists(boardListProvider)) return;
  final list = ref.read(boardListProvider);
  if (list.isLoading) return;
  final at = list.value?.at;
  final now = ref.read(clockProvider)();
  if (at != null && now.difference(at) < const Duration(minutes: 5)) return;
  ref
    ..invalidate(boardListProvider)
    ..invalidate(boardPostsProvider)
    ..invalidate(boardThreadProvider);
}
