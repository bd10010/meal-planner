import 'dart:math';

import 'planner.dart';

/// How often a side comes from the main's "Goes with" list when the main
/// doesn't say "Only these sides" and the plan asks for sides from the list
/// (D-115: "mostly the list, now and then another side, for variety").
const listShare = 0.8;

/// Whether [side] is on [main]'s "Goes with" list: named there, or it has
/// one of the tags named there.
bool goesWith(PlannerRecipe main, PlannerRecipe side) =>
    main.goesWithRecipeIds.contains(side.id) ||
    side.tagIds.any(main.goesWithTagIds.contains);

/// Picks [count] different sides to go with [main] (D-115), in the order
/// picked. The planner passes the [candidates] that may be planned for the
/// meal (already checked for leave-outs, time, effort and storage); this
/// only chooses among them:
/// - [main] says "Only these sides" (and has a list): only sides on its
///   list, whatever [fromList] says (the owner: "the tick wins").
/// - [fromList] and [main] has a list: each side is from the list
///   [listShare] of the time, otherwise another side (a recipe with the
///   course tag Side); when one group runs out, the other.
/// - Otherwise (random sides, or no list): any side, its listed ones
///   included.
///
/// [weigh]: how likely each is, relative to the others (the targets,
/// D-109); without it, all alike.
///
/// Never [main] itself, never the same side twice. Sides in [alreadyUsed]
/// (planned elsewhere in the plan) are picked only when nothing else is
/// left, so a week's sides vary. Fewer than [count] when there aren't
/// enough.
List<PlannerRecipe> pickSides({
  required PlannerRecipe main,
  required int count,
  required bool fromList,
  required Iterable<PlannerRecipe> candidates,
  required Random rng,
  Set<String> alreadyUsed = const {},
  double Function(PlannerRecipe)? weigh,
}) {
  if (count <= 0) return const [];
  final seen = <String>{main.id};
  final listed = <PlannerRecipe>[];
  final others = <PlannerRecipe>[];
  for (final c in candidates) {
    if (!seen.add(c.id)) continue;
    if (goesWith(main, c)) {
      listed.add(c);
    } else if (c.isSide) {
      others.add(c);
    }
  }

  final onlyList = main.onlyListedSides && main.hasSideList;
  final mostlyList = !onlyList && fromList && main.hasSideList;
  final picked = <PlannerRecipe>[];
  while (picked.length < count) {
    final List<PlannerRecipe> group;
    if (onlyList) {
      group = listed;
    } else if (mostlyList) {
      final fromListNow = rng.nextDouble() < listShare;
      final first = fromListNow ? listed : others;
      group = first.isNotEmpty ? first : (fromListNow ? others : listed);
    } else {
      group = [...listed, ...others];
    }
    if (group.isEmpty) break;
    final fresh = [
      for (final c in group)
        if (!alreadyUsed.contains(c.id)) c,
    ];
    final from = fresh.isNotEmpty ? fresh : group;
    final side = weigh == null
        ? from[rng.nextInt(from.length)]
        : _weighted(from, weigh, rng);
    picked.add(side);
    listed.remove(side);
    others.remove(side);
  }
  return picked;
}

PlannerRecipe _weighted(
  List<PlannerRecipe> from,
  double Function(PlannerRecipe) weigh,
  Random rng,
) {
  final weights = [for (final r in from) weigh(r)];
  final total = weights.fold(0.0, (a, b) => a + b);
  if (total <= 0) return from[rng.nextInt(from.length)];
  var at = rng.nextDouble() * total;
  for (var i = 0; i < from.length; i++) {
    at -= weights[i];
    if (at < 0) return from[i];
  }
  return from.last;
}
