/// Library → Home as a feed (5e, D-311 to D-313). Worked out on the phone,
/// so what you cook and like never leaves it.
library;

import 'social.dart';

/// One thing on Home, from the top down.
sealed class FeedItem {
  const FeedItem();
}

/// An "I made this" post.
class FeedMade extends FeedItem {
  const FeedMade(this.post);
  final MadePost post;
}

/// A friend's new recipe as a post; or everything they added in a day, as
/// one ("Sam added 6 recipes").
class FeedAdded extends FeedItem {
  const FeedAdded(this.recipes);

  /// All one person's, the newest first; never empty.
  final List<OtherRecipe> recipes;

  DateTime get at => recipes.first.createdAt;
}

/// A recipe you may like, as a post.
class FeedSuggested extends FeedItem {
  const FeedSuggested(this.recipe);
  final OtherRecipe recipe;
}

/// The sideways rows.
class FeedForYou extends FeedItem {
  const FeedForYou(this.recipes);
  final List<OtherRecipe> recipes;
}

class FeedPopular extends FeedItem {
  const FeedPopular(this.recipes);
  final List<OtherRecipe> recipes;
}

class FeedPeople extends FeedItem {
  const FeedPeople(this.people);
  final List<MaybeFriend> people;
}

/// How many a sideways row shows; See more has the rest.
const feedRowLength = 10;

/// A friend's recipe is news this long; after that it's found like anyone
/// else's.
const feedNewsDays = 60;

/// This many recipes by one person on one day become one post.
const feedGroupFrom = 3;

/// Home, top to bottom: friends' news with the rows in between, then
/// recipes you may like. A row with nothing in it is left out, and a
/// recipe shows once: as news, in a row or as a suggestion. (Someone who
/// made it is news of its own.)
///
/// [all] is everyone's recipes and [forYou] the ones picked for you, the
/// best first (`recommend`). [hidden]: people taken off "People you may
/// know".
List<FeedItem> buildFeed({
  required List<OtherRecipe> all,
  required List<OtherRecipe> forYou,
  required List<MadePost> posts,
  required List<MaybeFriend> people,
  Set<String> hidden = const {},
  required DateTime now,
}) {
  final news =
      [
        for (final p in posts) (at: p.createdAt, id: p.id, item: FeedMade(p)),
        for (final a in _added(all, now))
          (at: a.at, id: a.recipes.first.id, item: a),
      ]..sort((a, b) {
        final byTime = b.at.compareTo(a.at);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
  final shown = {
    for (final n in news)
      if (n.item case FeedAdded(:final recipes))
        for (final r in recipes) r.id,
  };

  // First, as the most liked are likely the best picks for you as well, and
  // would leave this row empty.
  final popular = popularThisWeek([
    for (final r in all)
      if (!shown.contains(r.id)) r,
  ]).take(feedRowLength).toList();
  shown.addAll([for (final r in popular) r.id]);
  final picked = [
    for (final r in forYou)
      if (!shown.contains(r.id)) r,
  ];
  // Half in the row, half as posts, or a small circle's Home would be one
  // row and nothing to scroll. One or two make no row at all.
  final inRow = picked.length < 3
      ? 0
      : ((picked.length + 1) ~/ 2).clamp(0, feedRowLength);
  final row = picked.take(inRow).toList();
  shown.addAll([for (final r in row) r.id]);

  final maybe = [
    for (final p in people)
      if (!hidden.contains(p.person.id)) p,
  ].take(feedRowLength).toList();

  final out = <FeedItem>[
    for (final n in news) n.item,
    for (final r in picked)
      if (!shown.contains(r.id)) FeedSuggested(r),
  ];
  // Between the posts: after 2, then after every 3 more. Fewer posts: the
  // rows left over come at the end.
  var at = 2;
  for (final item in <FeedItem>[
    if (row.isNotEmpty) FeedForYou(row),
    if (maybe.isNotEmpty) FeedPeople(maybe),
    if (popular.isNotEmpty) FeedPopular(popular),
  ]) {
    out.insert(at.clamp(0, out.length), item);
    at += 4;
  }
  return out;
}

/// [recipes] other people liked in the last seven days, the most liked
/// first. Your own like alone makes nothing popular.
List<OtherRecipe> popularThisWeek(Iterable<OtherRecipe> recipes) =>
    [
      for (final r in recipes)
        if (r.weekLikes > (r.likes.mine ? 1 : 0)) r,
    ]..sort((a, b) {
      final byLikes = b.weekLikes.compareTo(a.weekLikes);
      if (byLikes != 0) return byLikes;
      final byTime = b.createdAt.compareTo(a.createdAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });

/// Friends' new recipes, each person's day as one item once it has
/// [feedGroupFrom].
List<FeedAdded> _added(List<OtherRecipe> all, DateTime now) {
  final from = now.subtract(const Duration(days: feedNewsDays));
  final byDay = <(String, int, int, int), List<OtherRecipe>>{};
  for (final r in all) {
    if (!r.fromFriend || r.createdAt.isBefore(from)) continue;
    final t = r.createdAt.toLocal();
    (byDay[(r.ownerId, t.year, t.month, t.day)] ??= []).add(r);
  }
  return [
    for (final day in byDay.values)
      if (day.length >= feedGroupFrom)
        FeedAdded(day..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
      else
        for (final r in day) FeedAdded([r]),
  ];
}
