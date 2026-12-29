import 'dart:math' as math;

import '../recipes/recipe_names.dart';
import 'social.dart';

/// One of your own recipes, as far as your taste goes. It never leaves
/// the phone (D-302).
class TasteSource {
  const TasteSource({
    required this.title,
    this.isFavorite = false,
    this.rating,
    this.timesCooked = 0,
    this.tags = const {},
    this.ingredients = const {},
  });

  final String title;
  final bool isFavorite;
  final int? rating;
  final int timesCooked;
  final Set<String> tags;
  final Set<String> ingredients;

  /// How much it says about what you like: having it counts a little, a
  /// favorite, a good rating and cooking it count more. One or two stars
  /// count against what's in it.
  double get weight {
    if (rating case final r? when r <= 2) return -1;
    return 1 +
        (isFavorite ? 2 : 0) +
        switch (rating) {
          5 => 2,
          4 => 1,
          _ => 0,
        } +
        0.4 * math.min(timesCooked, 5);
  }
}

/// Home's "For you" (D-301, D-302): other people's [recipes], the ones
/// most like what you like first, helped by likes, being a friend's, and
/// being new. Yours, and ones you already have one of that name of (a
/// saved copy, the same samples), are left out. The same person's recipes
/// are spread out.
List<OtherRecipe> recommend(
  Iterable<OtherRecipe> recipes, {
  required List<TasteSource> mine,
  required DateTime now,
}) {
  final have = {for (final m in mine) recipeNameKey(m.title)};
  final left = [
    for (final r in oncePerName([...recipes]))
      if (!have.contains(recipeNameKey(r.title))) r,
  ];
  if (left.isEmpty) return const [];

  final taste = _Taste(left, mine);
  final mostLikes = left.map((r) => r.likes.count).reduce(math.max);
  double score(OtherRecipe r) {
    final days = math.max(0, now.difference(r.createdAt).inHours / 24);
    return taste.match(r) +
        (mostLikes == 0
            ? 0
            : 0.35 * math.log(1 + r.likes.count) / math.log(1 + mostLikes)) +
        (r.fromFriend ? 0.15 : 0) +
        0.15 * math.exp(-days / 30);
  }

  final scored = [for (final r in left) (recipe: r, score: score(r))]
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      // The same order every time, whatever order they came in.
      return byScore != 0 ? byScore : a.recipe.id.compareTo(b.recipe.id);
    });

  // Each of the last three tiles by the same person holds a recipe back a
  // little, so one person with many recipes doesn't fill the screen.
  final out = <OtherRecipe>[];
  while (scored.isNotEmpty) {
    final last = out.length <= 3 ? out : out.sublist(out.length - 3);
    var best = 0;
    var bestScore = double.negativeInfinity;
    for (final (i, s) in scored.indexed) {
      // Sorted: nothing further down can beat this one.
      if (s.score <= bestScore) break;
      final same = last.where((r) => r.ownerId == s.recipe.ownerId).length;
      final held = s.score - 0.12 * same;
      if (held > bestScore) (best, bestScore) = (i, held);
    }
    out.add(scored.removeAt(best).recipe);
  }
  return out;
}

/// How alike a recipe is to what you like, from -1 to 1: the cosine
/// between its tags and ingredients and yours, where a word many recipes
/// share (salt, dinner) counts for little.
class _Taste {
  _Taste(List<OtherRecipe> others, List<TasteSource> mine) {
    final all = [
      for (final r in others) {...r.tags, ...r.ingredients},
      for (final m in mine) {...m.tags, ...m.ingredients},
    ];
    final inHowMany = <String, int>{};
    for (final words in all) {
      for (final w in words) {
        inHowMany[w] = (inHowMany[w] ?? 0) + 1;
      }
    }
    for (final MapEntry(:key, :value) in inHowMany.entries) {
      _rare[key] = math.log((1 + all.length) / (1 + value));
    }
    for (final m in mine) {
      final words = {...m.tags, ...m.ingredients};
      final length = _length(words);
      if (length == 0) continue;
      for (final w in words) {
        _likes[w] = (_likes[w] ?? 0) + m.weight * _worth(w) / length;
      }
    }
    _size = math.sqrt(_likes.values.fold(0, (a, b) => a + b * b));
  }

  final _rare = <String, double>{};
  final _likes = <String, double>{};
  late final double _size;

  /// A cuisine or a method says more about a dish than one ingredient.
  double _worth(String word) =>
      (_rare[word] ?? 0) * (word.contains(':') ? 2 : 1);

  double _length(Set<String> words) =>
      math.sqrt(words.fold(0.0, (a, w) => a + _worth(w) * _worth(w)));

  double match(OtherRecipe r) {
    final words = {...r.tags, ...r.ingredients};
    final length = _length(words);
    if (length == 0 || _size == 0) return 0;
    final dot = words.fold(0.0, (a, w) => a + (_likes[w] ?? 0) * _worth(w));
    return dot / (length * _size);
  }
}
