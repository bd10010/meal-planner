import 'boards.dart';

/// How far replies move to the right: deeper ones stay at this step and
/// say who they answer, as the phone is narrow.
const maxReplyIndent = 4;

/// A reply with this score or less starts folded.
const foldedScore = -4;

/// A reply where it's shown.
class ReplyRow {
  const ReplyRow({
    required this.reply,
    required this.depth,
    this.folded = false,
    this.under = 0,
    this.answers,
  });

  final BoardReply reply;

  /// 0: it answers the post.
  final int depth;

  /// Only its first line shows, and none of the [under] replies below it.
  final bool folded;
  final int under;

  /// Who it answers, when its place no longer shows that.
  final BoardAuthor? answers;

  int get indent => depth < maxReplyIndent ? depth : maxReplyIndent;
}

/// Whether [r] is folded before anyone taps it: voted far down, and not
/// your own.
bool startsFolded(BoardReply r) =>
    !r.deleted && !r.mine && r.votes.score <= foldedScore;

/// [replies] as they're read: each one's answers right under it, the best
/// voted first, then the oldest. [tapped]: the ones folded or opened by
/// hand, the other way round from [startsFolded].
List<ReplyRow> replyTree(
  List<BoardReply> replies, {
  Set<String> tapped = const {},
}) {
  final byId = {for (final r in replies) r.id: r};
  final under = <String?, List<BoardReply>>{};
  for (final r in replies) {
    // One whose parent didn't come along answers the post, rather than
    // not showing at all.
    final parent = byId.containsKey(r.parentId) ? r.parentId : null;
    (under[parent] ??= []).add(r);
  }
  for (final list in under.values) {
    list.sort((a, b) {
      final byScore = b.votes.score.compareTo(a.votes.score);
      if (byScore != 0) return byScore;
      final byTime = a.createdAt.compareTo(b.createdAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  }

  int count(String id) => (under[id] ?? const []).fold(
    0,
    (n, r) => n + (r.deleted ? 0 : 1) + count(r.id),
  );

  final rows = <ReplyRow>[];
  void add(BoardReply r, int depth) {
    final folded = startsFolded(r) != tapped.contains(r.id);
    rows.add(
      ReplyRow(
        reply: r,
        depth: depth,
        folded: folded,
        under: count(r.id),
        answers: depth > maxReplyIndent ? byId[r.parentId]?.author : null,
      ),
    );
    if (folded) return;
    for (final answer in under[r.id] ?? const <BoardReply>[]) {
      add(answer, depth + 1);
    }
  }

  for (final r in under[null] ?? const <BoardReply>[]) {
    add(r, 0);
  }
  return rows;
}
