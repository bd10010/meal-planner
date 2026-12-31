import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/receipts/receipt_match.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/shopping_trip.dart';
import '../common/snack.dart';
import '../pantry/pantry_providers.dart';
import '../plan/plan_format.dart';
import 'shopping_providers.dart';

/// "Add 8 ticked items to the pantry" (D-460): what was bought, without a
/// receipt to scan.

/// The ticked items of a list that aren't in the pantry yet, and the names
/// of those that aren't food.
class TickedFood {
  const TickedFood(this.items, this.notFood);

  final List<NewPantryItem> items;
  final List<String> notFood;
}

/// What the button would add for a list showing [rows]: [items] are its
/// ticks and hand-added items, [chosen] the chosen recipes on it, [putAway]
/// what you've put in a pantry, [pantryId] the pantry it goes in.
///
/// Left out: what you've put in the pantry since you ticked it (this
/// button, a scanned receipt, the pantry's "+"), what the pantry has
/// enough of anyway, what meals made since have used, and hand-added
/// things that aren't food.
///
/// A function, not a provider: built on the list's own providers, one more
/// was marked dirty in the middle of a build when the tab woke (L-305).
TickedFood tickedFood({
  required ShoppingRows rows,
  required List<ShoppingItem> items,
  required List<ChosenRecipe> chosen,
  required List<PutAway> putAway,
  required String? pantryId,
  required Day today,
}) {
  final tickedAt = {
    for (final i in items)
      if (i.name == null) i.itemKey: ?i.checkedAt,
  };
  final chosenAt = {for (final c in chosen) c.id: c.addedAt};

  bool same(PantryItem i, String name, String? unit) =>
      i.key == PantryRepository.keyOf(name) || sameFood(i, name, unit: unit);

  /// Bought for [s], and not put in the pantry since. A chosen recipe
  /// doesn't keep when its items were ticked, only when it went on the
  /// list, so what's gone since then may be from an earlier shop.
  bool waiting(ShoppingLine line, ShoppingSource s) {
    final chosenOn = chosenAt[s.chosenId];
    final since = chosenOn ?? tickedAt[line.key];
    return since == null ||
        !putAway.any(
          (p) =>
              !p.at.isBefore(since) &&
              !(chosenOn != null && p.gone) &&
              same(p.item, line.name, s.unit),
        );
  }

  Day? dayOf(DateTime? at) {
    if (at == null) return null;
    final day = Day.of(at.toLocal());
    return day.isAfter(today) ? today : day;
  }

  final out = <NewPantryItem>[], notFood = <String>[];
  for (final r in [...rows.toBuy, ...rows.staples]) {
    if (!r.ticked || r.atHome) continue;
    if (r.added case final item?) {
      final typed = typedItem(item.name!);
      if (typed == null) continue;
      if (typedNotFood(typed.name)) {
        notFood.add(r.name);
        continue;
      }
      final at = item.checkedAt!;
      if (putAway.any(
        (p) => !p.at.isBefore(at) && same(p.item, typed.name, typed.unit),
      )) {
        continue;
      }
      out.add((
        name: typed.name,
        quantity: typed.quantity,
        unit: typed.unit,
        place: null,
        addedOn: dayOf(at),
      ));
      continue;
    }
    final line = r.line!;
    // Always at home, and in the pantry already: nothing to add.
    if (r.staple &&
        putAway.any(
          (p) =>
              !p.gone &&
              p.item.pantryId == pantryId &&
              same(p.item, line.name, null),
        )) {
      continue;
    }
    final sources = [
      for (final s in line.sources)
        if (waiting(line, s)) s,
    ];
    if (sources.isEmpty) continue;
    final amount = boughtAmount(line.only(sources).amounts);
    // The 2 eggs of a breakfast that's made are eaten; the jar bought
    // for a spoonful isn't.
    if (amount != null && sources.every((s) => s.made)) continue;
    out.add((
      name: line.name,
      quantity: amount?.quantity,
      unit: amount?.unitKey,
      // The list said to freeze it for its meals (D-048).
      place: r.freezeAll ? PantryPlace.freezer : null,
      addedOn: dayOf(tickedAt[line.key]),
    ));
  }
  return TickedFood(out, notFood);
}

/// Below what's to buy, once something ticked can go in the pantry. One
/// tap adds it all, with Undo.
class TickedToPantryButton extends ConsumerStatefulWidget {
  const TickedToPantryButton({
    super.key,
    required this.trip,
    required this.rows,
  });

  final ShoppingTrip trip;
  final ShoppingRows rows;

  @override
  ConsumerState<TickedToPantryButton> createState() =>
      _TickedToPantryButtonState();
}

class _TickedToPantryButtonState extends ConsumerState<TickedToPantryButton> {
  /// What was in the pantry when the button was tapped: it stays off until
  /// the pantry has the new food, so a double tap can't add it twice.
  List<PutAway>? _sentAt;

  Future<void> _add(
    TickedFood food,
    SharedPantryRow? pantry,
    List<PutAway> putAway,
  ) async {
    if (identical(putAway, _sentAt)) return;
    setState(() => _sentAt = putAway);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(pantryRepositoryProvider);
    final List<String> ids;
    try {
      ids = await repo.addItems(food.items, pantryId: pantry?.id);
    } catch (_) {
      if (mounted) setState(() => _sentAt = null);
      rethrow;
    }
    showSnackOn(
      messenger,
      [
        'Added ${plural(ids.length, 'item')} to ${pantry?.name ?? 'the pantry'}',
        ?switch (food.notFood) {
          [] => null,
          [final one] => 'left out $one',
          final some => "left out ${some.length} that aren't food",
        },
      ].join(' · '),
      actionLabel: 'Undo',
      onAction: () => repo.deleteAll(ids),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final items = ref.watch(shoppingItemsProvider(trip)).value;
    final chosen = ref.watch(tripChosenProvider(trip));
    final putAway = ref.watch(putAwayProvider).value;
    final choices = ref.watch(pantryChoicesProvider).value;
    final shared = ref.watch(sharedPantriesProvider).value;
    if (items == null ||
        chosen == null ||
        putAway == null ||
        choices == null ||
        shared == null) {
      return const SizedBox.shrink();
    }
    // The pantry the list checks (D-279); My pantry if it checks none.
    final id = choices.forPlan(trip.sharedPlanId).sharedId;
    final pantry = shared.where((p) => p.id == id).firstOrNull;
    final food = tickedFood(
      rows: widget.rows,
      items: items,
      chosen: chosen,
      putAway: putAway,
      pantryId: pantry?.id,
      today: Day.of(ref.watch(clockProvider)()),
    );
    if (food.items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: FilledButton.tonalIcon(
        icon: const Icon(Icons.kitchen_outlined),
        label: Text(
          'Add ${plural(food.items.length, 'ticked item')} to '
          '${pantry?.name ?? 'the pantry'}',
        ),
        onPressed: identical(putAway, _sentAt)
            ? null
            : () => _add(food, pantry, putAway),
      ),
    );
  }
}
