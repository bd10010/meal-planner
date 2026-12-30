/// Discussion boards, as the server's functions tell them (5f, D-320,
/// D-322). None of it is kept in the phone's database.
library;

import '../nutrition/food_match.dart' show foldAccents;
import '../sharing/social.dart';

/// The longest each may be; the server has the same limits
/// (`20261230200000_boards.sql`).
const boardNameLength = 30;
const boardAboutLength = 200;
const postTitleLength = 200;
const postTextLength = 5000;

/// The most photos a post has (D-370): the server's rule too
/// (`private.check_board_photos`).
const maxBoardPhotos = 4;

/// How the posts are sorted.
enum BoardSort {
  /// The latest post or reply first.
  active('Active'),
  newest('New'),
  top('Top');

  const BoardSort(this.label);
  final String label;

  /// The server's word for it.
  String get key => switch (this) {
    active => 'active',
    newest => 'new',
    top => 'top',
  };
}

class Board {
  const Board({
    required this.id,
    required this.name,
    this.about = '',
    this.posts = 0,
    this.keeper = false,
    this.hidden = false,
  });

  factory Board.fromJson(Map<String, Object?> j) => Board(
    id: j['id']! as String,
    name: j['name'] as String? ?? '',
    about: j['about'] as String? ?? '',
    posts: _int(j['posts']),
    keeper: j['keeper'] == true,
    hidden: j['hidden'] == true,
  );

  final String id;
  final String name;
  final String about;
  final int posts;

  /// You made it, or look after every board: you may change it, delete it
  /// and take posts down.
  final bool keeper;

  /// You left it out of "All".
  final bool hidden;
}

/// Why [name] can't be a board's, or null. The server has the last word:
/// it also knows which are taken.
String? boardNameProblem(String name) {
  final length = name.trim().replaceAll(RegExp(r'\s+'), ' ').length;
  if (length < 2) return 'Use 2 letters or more.';
  if (length > boardNameLength) return 'Use $boardNameLength letters or fewer.';
  return null;
}

/// How many boards have a chip of their own; the rest are found by
/// searching (D-323).
const boardChips = 6;

/// The boards with a chip: the ones you opened last ([opened], the newest
/// first), then the first of [boards] (the busiest). In [boards]' own order,
/// so a tap never moves them. The one [shown] always has one, also when it's
/// hidden.
List<Board> chipBoards(
  List<Board> boards, {
  List<String> opened = const [],
  String? shown,
}) {
  final byId = {
    for (final b in boards)
      if (!b.hidden || b.id == shown) b.id: b,
  };
  final picked = {
    ?shown,
    ...opened,
    ...byId.keys,
  }.where(byId.containsKey).take(boardChips).toSet();
  return [
    for (final b in byId.values)
      if (picked.contains(b.id)) b,
  ];
}

/// The boards with every word of [query] in their name or line, the best
/// first: the name starts with it, a word of the name does, it's somewhere
/// in the name, it's in the line. Capitals and accents don't count.
/// Everything, as it was, for no words.
List<Board> findBoards(List<Board> boards, String query) {
  String plain(String text) => foldAccents(text.toLowerCase());
  final words = plain(
    query,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return boards;
  final asked = words.join(' ');
  int? rank(Board b) {
    final name = plain(b.name);
    final about = plain(b.about);
    if (!words.every((w) => name.contains(w) || about.contains(w))) {
      return null;
    }
    if (name.startsWith(asked)) return 0;
    if (words.every((w) => ' $name'.contains(' $w'))) return 1;
    return words.every(name.contains) ? 2 : 3;
  }

  final ranks = [for (final b in boards) rank(b)];
  return [
    for (var r = 0; r <= 3; r++)
      for (final (i, b) in boards.indexed)
        if (ranks[i] == r) b,
  ];
}

/// Ups minus downs, and your own vote: 1, -1 or 0.
class BoardVotes {
  const BoardVotes({this.score = 0, this.mine = 0});

  factory BoardVotes.fromJson(Map<String, Object?> j) =>
      BoardVotes(score: _int(j['score']), mine: _int(j['my_vote']).sign);

  final int score;
  final int mine;

  /// As it will be once you tap up (1) or down (-1): the same again takes
  /// it back, the other one turns it round.
  BoardVotes tapped(int vote) {
    final next = mine == vote ? 0 : vote;
    return BoardVotes(score: score - mine + next, mine: next);
  }

  @override
  bool operator ==(Object other) =>
      other is BoardVotes && other.score == score && other.mine == mine;

  @override
  int get hashCode => Object.hash(score, mine);
}

/// Who wrote something; null in a post or reply when their account is
/// gone.
class BoardAuthor {
  const BoardAuthor({required this.id, this.name = '', this.username});

  static BoardAuthor? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    return BoardAuthor(
      id: json['id'] as String,
      name: (json['name'] as String? ?? '').trim(),
      username: json['username'] as String?,
    );
  }

  final String id;
  final String name;

  /// Without the @.
  final String? username;

  /// "@samlee".
  String get label => username == null ? name : '@$username';
}

/// "@samlee", or what to call someone whose account is gone.
String authorLabel(BoardAuthor? author) => author?.label ?? 'Someone who left';

/// The recipe with a post. Null [recipe]: you can't open it, and the
/// server doesn't say what it is.
class PostRecipe {
  const PostRecipe(this.recipe);

  static PostRecipe? fromJson(Object? json) {
    if (json is! Map) return null;
    return PostRecipe(
      json['hidden'] == true || json['id'] is! String
          ? null
          : OtherRecipe.fromJson(Map<String, Object?>.from(json)),
    );
  }

  final OtherRecipe? recipe;
}

class BoardPost {
  const BoardPost({
    required this.id,
    required this.boardId,
    required this.boardName,
    required this.title,
    required this.createdAt,
    this.author,
    this.text = '',
    this.photos = const [],
    this.recipe,
    this.recipeId,
    this.edited = false,
    this.replies = 0,
    this.votes = const BoardVotes(),
    this.mine = false,
    this.canRemove = false,
  });

  factory BoardPost.fromJson(Map<String, Object?> j) => BoardPost(
    id: j['id']! as String,
    boardId: j['board_id'] as String? ?? '',
    boardName: j['board_name'] as String? ?? '',
    title: j['title'] as String? ?? '',
    createdAt: _time(j['created_at']),
    author: BoardAuthor.fromJson(j['author']),
    text: j['body'] as String? ?? '',
    photos: [...(j['photos'] as List? ?? const []).whereType<String>()],
    recipe: PostRecipe.fromJson(j['recipe']),
    recipeId: j['recipe_id'] as String?,
    edited: j['edited'] == true,
    replies: _int(j['replies']),
    votes: BoardVotes.fromJson(j),
    mine: j['mine'] == true,
    canRemove: j['can_remove'] == true,
  );

  final String id;
  final String boardId;
  final String boardName;
  final String title;
  final DateTime createdAt;
  final BoardAuthor? author;

  /// All of it on the post's page; its start in a list.
  final String text;

  /// In the bucket, in the order they're shown.
  final List<String> photos;
  final PostRecipe? recipe;

  /// Only on your own: which recipe it is, for editing.
  final String? recipeId;
  final bool edited;
  final int replies;
  final BoardVotes votes;
  final bool mine;

  /// Yours, or on a board you look after.
  final bool canRemove;
}

class BoardReply {
  const BoardReply({
    required this.id,
    required this.createdAt,
    this.parentId,
    this.author,
    this.text = '',
    this.edited = false,
    this.deleted = false,
    this.votes = const BoardVotes(),
    this.mine = false,
    this.canRemove = false,
  });

  factory BoardReply.fromJson(Map<String, Object?> j) => BoardReply(
    id: j['id']! as String,
    parentId: j['parent_id'] as String?,
    createdAt: _time(j['created_at']),
    author: BoardAuthor.fromJson(j['author']),
    text: j['body'] as String? ?? '',
    edited: j['edited'] == true,
    deleted: j['deleted'] == true,
    votes: BoardVotes.fromJson(j),
    mine: j['mine'] == true,
    canRemove: j['can_remove'] == true,
  );

  final String id;

  /// The reply it answers; null: it answers the post.
  final String? parentId;
  final DateTime createdAt;
  final BoardAuthor? author;
  final String text;
  final bool edited;

  /// Gone, but something under it isn't: only its place is left.
  final bool deleted;
  final BoardVotes votes;
  final bool mine;
  final bool canRemove;
}

class BoardThread {
  const BoardThread({required this.post, this.replies = const []});

  factory BoardThread.fromJson(Map<String, Object?> j) => BoardThread(
    post: BoardPost.fromJson(Map<String, Object?>.from(j['post']! as Map)),
    replies: [for (final r in _maps(j['replies'])) BoardReply.fromJson(r)],
  );

  final BoardPost post;
  final List<BoardReply> replies;
}

/// Some of the posts, and whether there are more after them.
class BoardPage {
  const BoardPage({this.posts = const [], this.more = false});

  factory BoardPage.fromJson(Map<String, Object?> j) => BoardPage(
    posts: [for (final p in _maps(j['posts'])) BoardPost.fromJson(p)],
    more: j['more'] == true,
  );

  final List<BoardPost> posts;
  final bool more;

  /// With the [next] page after it. A post that moved down since the first
  /// was fetched comes again: once is enough.
  BoardPage followedBy(BoardPage next) {
    final here = {for (final p in posts) p.id};
    return BoardPage(
      posts: [
        ...posts,
        for (final p in next.posts)
          if (!here.contains(p.id)) p,
      ],
      more: next.more,
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// How long ago [at] was: "now", "5 min", "2 h", "3 days", "5 Jan",
/// "5 Jan 2026". A phone whose clock is behind the server's says "now".
String boardAgoText(DateTime at, DateTime now) {
  final gone = now.difference(at);
  if (gone.inMinutes < 1) return 'now';
  if (gone.inHours < 1) return '${gone.inMinutes} min';
  if (gone.inDays < 1) return '${gone.inHours} h';
  if (gone.inDays == 1) return '1 day';
  if (gone.inDays < 7) return '${gone.inDays} days';
  final day = at.toLocal();
  final text = '${day.day} ${_months[day.month - 1]}';
  return day.year == now.toLocal().year ? text : '$text ${day.year}';
}

int _int(Object? n) => (n as num?)?.toInt() ?? 0;

DateTime _time(Object? text) =>
    DateTime.tryParse('${text ?? ''}') ?? DateTime.utc(2000);

Iterable<Map<String, Object?>> _maps(Object? json) => [
  if (json is List)
    for (final e in json)
      if (e is Map) Map<String, Object?>.from(e),
];
