import 'social.dart';

/// How Explore is sorted (D-311).
enum ExploreSort {
  forYou('For you'),
  liked('Most liked'),
  viewed('Most viewed'),
  newest('Newest'),
  cheapest('Cheapest'),
  quickest('Quickest');

  const ExploreSort(this.label);
  final String label;
}

/// [recipes] by [sort]. A cost or time nobody knows comes last. What's the
/// same goes by likes, then the newest first. [ExploreSort.forYou] leaves
/// the order as it came: [forYouFirst]'s, or a search's best match.
List<OtherRecipe> sortRecipes(Iterable<OtherRecipe> recipes, ExploreSort sort) {
  if (sort == ExploreSort.forYou) return [...recipes];
  const unknown = 1 << 40;
  // Smaller comes first.
  int key(OtherRecipe r) => switch (sort) {
    ExploreSort.liked => -r.likes.count,
    ExploreSort.viewed => -r.views,
    ExploreSort.cheapest => r.cost?.cents ?? unknown,
    ExploreSort.quickest => r.minutes ?? unknown,
    ExploreSort.newest || ExploreSort.forYou => 0,
  };
  final keyed = [for (final r in recipes) (recipe: r, key: key(r))]
    ..sort((a, b) {
      final byKey = a.key.compareTo(b.key);
      if (byKey != 0) return byKey;
      if (sort != ExploreSort.newest) {
        final byLikes = b.recipe.likes.count.compareTo(a.recipe.likes.count);
        if (byLikes != 0) return byLikes;
      }
      final byTime = b.recipe.createdAt.compareTo(a.recipe.createdAt);
      // The same order every time, whatever order they came in.
      return byTime != 0 ? byTime : a.recipe.id.compareTo(b.recipe.id);
    });
  return [for (final k in keyed) k.recipe];
}

/// [all] with the ones picked for you first, in their order, then the
/// rest: the ones you have already, which "For you" leaves out.
List<OtherRecipe> forYouFirst(List<OtherRecipe> all, List<OtherRecipe> forYou) {
  final first = {for (final r in forYou) r.id};
  return [
    ...forYou,
    for (final r in all)
      if (!first.contains(r.id)) r,
  ];
}
