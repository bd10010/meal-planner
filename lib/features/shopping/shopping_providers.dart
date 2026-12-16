import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/trips.dart';
import '../plan/plan_format.dart';
import '../plan/plan_providers.dart';

/// Saved plans as shopping trips, from two weeks back.
final planTripsProvider = StreamProvider.autoDispose<List<ShoppingTrip>>((ref) {
  final today = Day.of(ref.watch(clockProvider)());
  return ref.watch(shoppingRepositoryProvider).watchPlanTrips(today.add(-14));
});

/// The trip under way and the next one (D-036); null while loading.
final shoppingTripsProvider =
    Provider.autoDispose<({ShoppingTrip current, ShoppingTrip next})?>((ref) {
      final plans = ref.watch(planTripsProvider).value;
      if (plans == null) return null;
      final today = Day.of(ref.watch(clockProvider)());
      final weekday = ref.watch(startingSettingsProvider).shoppingDay;
      return tripsAround(today, weekday, plans);
    });

/// What every meal cooked in a period needs.
final shoppingSourcesProvider = StreamProvider.autoDispose
    .family<List<ShoppingSource>, PlanPeriod>(
      (ref, period) =>
          ref.watch(shoppingRepositoryProvider).watchSources(period),
    );

/// Ticks and hand-added items of the trip ending on a day.
final shoppingItemsProvider = StreamProvider.autoDispose
    .family<List<ShoppingItem>, Day>(
      (ref, tripEnd) =>
          ref.watch(shoppingRepositoryProvider).watchItems(tripEnd),
    );

final shoppingPrefsProvider =
    StreamProvider.autoDispose<Map<String, ShoppingPref>>(
      (ref) => ref.watch(shoppingRepositoryProvider).watchPrefs(),
    );

/// The trip the owner picked with the chips; null: the usual choice.
final pickedTripProvider = NotifierProvider<PickedTrip, ShoppingTrip?>(
  PickedTrip.new,
);

class PickedTrip extends Notifier<ShoppingTrip?> {
  @override
  ShoppingTrip? build() => null;

  void pick(ShoppingTrip? trip) => state = trip;
}

/// The trips the chips offer: the current and the next one. On the day a
/// trip is shopped for they're the same, so then it and the one after.
/// Null while loading.
final tripChoicesProvider = Provider.autoDispose<List<ShoppingTrip>?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  final plans = ref.watch(planTripsProvider).value;
  if (trips == null || plans == null) return null;
  final (:current, :next) = trips;
  if (current != next) return [current, next];
  final weekday = ref.watch(startingSettingsProvider).shoppingDay;
  return [next, ?tripAfter(next, weekday, plans)];
});

/// The trip the list shows: the one picked, else the next trip, unless
/// nothing is planned in it yet and the current one has meals (D-036).
/// Null while loading.
final shownTripProvider = Provider.autoDispose<ShoppingTrip?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  final choices = ref.watch(tripChoicesProvider);
  if (trips == null || choices == null) return null;
  final (:current, :next) = trips;
  final picked = ref.watch(pickedTripProvider);
  if (picked != null && choices.contains(picked)) return picked;
  if (current == next) return next;
  final nextNeeds = ref.watch(shoppingSourcesProvider(next.period)).value;
  final currentNeeds = ref.watch(shoppingSourcesProvider(current.period)).value;
  if (nextNeeds == null || currentNeeds == null) return null;
  return nextNeeds.isEmpty && currentNeeds.isNotEmpty ? current : next;
});

/// A trip's list, ready to show; null while loading.
final shoppingRowsProvider = Provider.autoDispose
    .family<ShoppingRows?, ShoppingTrip>((ref, trip) {
      final sources = ref.watch(shoppingSourcesProvider(trip.period)).value;
      final items = ref.watch(shoppingItemsProvider(trip.period.end)).value;
      final prefs = ref.watch(shoppingPrefsProvider).value;
      if (sources == null || items == null || prefs == null) return null;
      final ticks = {
        for (final i in items)
          if (i.name == null && i.checkedAt != null) i.itemKey,
      };
      return ShoppingRows([
        for (final line in buildShoppingLines(sources, prefs: prefs))
          ShoppingRow.planned(line, ticked: ticks.contains(line.key)),
        for (final i in items)
          if (i.name != null)
            ShoppingRow.added(
              i,
              aisle: prefs[i.itemKey]?.aisle ?? aisleFor(i.itemKey),
            ),
      ]);
    });

/// One row of the list: an item the planned meals need ([line]), or one
/// the owner added by hand ([added]).
class ShoppingRow {
  ShoppingRow.planned(ShoppingLine this.line, {required this.ticked})
    : added = null,
      aisle = line.aisle;

  ShoppingRow.added(ShoppingItem this.added, {required this.aisle})
    : line = null,
      ticked = added.checkedAt != null;

  final ShoppingLine? line;
  final ShoppingItem? added;
  final Aisle aisle;
  final bool ticked;

  /// The shopping key: ticks, staples and aisles are stored by it.
  String get key => line?.key ?? added!.itemKey;

  /// "Garlic"; an item added by hand as typed ("2 lemons").
  String get name => line?.name ?? added!.name!;

  bool get staple => line?.staple ?? false;

  /// "3 cloves", "4 slices + 1 cup", or "".
  String get amount => line?.amountText ?? '';

  /// "Chili, Tacos", "Optional · Chili", "Added by you".
  String get detail => switch (line) {
    null => 'Added by you',
    final l => [
      if (l.optional) 'Optional',
      l.recipeTitles.join(', '),
    ].join(' · '),
  };

  /// The aisle the rules give it, before any choice of the owner's.
  Aisle get guessedAisle =>
      aisleFor(key, unitKeys: [for (final s in line?.sources ?? []) s.unit]);

  /// "Garlic: 3 cloves", "Parsley (optional)", "2 lemons".
  String get shareLine {
    final l = line;
    if (l == null) return name;
    final text = amount.isEmpty ? name : '$name: $amount';
    return l.optional ? '$text (optional)' : text;
  }

  /// Stable across rebuilds, so a row keeps its own widget when it moves.
  String get id => added?.id ?? 'line:$key';
}

/// A trip's rows: what to buy, and the staples ("You probably have").
/// Each sorted by aisle (store order), what's left to buy first, then by
/// name.
class ShoppingRows {
  ShoppingRows(Iterable<ShoppingRow> rows) {
    final sorted = rows.toList()
      ..sort((a, b) {
        final c = a.aisle.index.compareTo(b.aisle.index);
        if (c != 0) return c;
        if (a.ticked != b.ticked) return a.ticked ? 1 : -1;
        final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return n != 0 ? n : a.id.compareTo(b.id);
      });
    toBuy = [
      for (final r in sorted)
        if (!r.staple) r,
    ];
    staples = [
      for (final r in sorted)
        if (r.staple) r,
    ];
  }

  late final List<ShoppingRow> toBuy;
  late final List<ShoppingRow> staples;

  bool get isEmpty => toBuy.isEmpty && staples.isEmpty;

  /// How many items are still to buy (staples aside).
  int get left => toBuy.where((r) => !r.ticked).length;

  int get ticked =>
      toBuy.where((r) => r.ticked).length +
      staples.where((r) => r.ticked).length;

  /// [toBuy] in its aisles.
  List<(Aisle, List<ShoppingRow>)> get byAisle {
    final groups = <Aisle, List<ShoppingRow>>{};
    for (final r in toBuy) {
      groups.putIfAbsent(r.aisle, () => []).add(r);
    }
    return [for (final MapEntry(:key, :value) in groups.entries) (key, value)];
  }

  /// The list as text to send: what's left to buy, by aisle, staples left
  /// out.
  String shareText(PlanPeriod period) {
    final out = StringBuffer('Shopping list · ${periodRange(period)}');
    Aisle? aisle;
    for (final r in toBuy) {
      if (r.ticked) continue;
      if (r.aisle != aisle) {
        aisle = r.aisle;
        out.write('\n\n${aisle.label}');
      }
      out.write('\n• ${r.shareLine}');
    }
    return out.toString();
  }
}
