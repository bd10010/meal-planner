import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/nutrition/shopping_cost.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_list.dart';
import '../pantry/pantry_format.dart';
import '../pantry/pantry_providers.dart';
import '../plan/plan_format.dart';
import '../plan/plan_providers.dart';

/// The period under way and the next one (D-040); null while loading.
final shoppingTripsProvider =
    Provider.autoDispose<({ShoppingPeriod? current, ShoppingPeriod? next})?>((
      ref,
    ) {
      final periods = ref.watch(periodsProvider).value;
      if (periods == null) return null;
      return periodsAround(periods, Day.of(ref.watch(clockProvider)()));
    });

/// What every meal cooked in a period needs.
final shoppingSourcesProvider = StreamProvider.autoDispose
    .family<List<ShoppingSource>, PlanPeriod>(
      (ref, period) =>
          ref.watch(shoppingRepositoryProvider).watchSources(period),
    );

/// Ticks and hand-added items of the period ending on a day.
final shoppingItemsProvider = StreamProvider.autoDispose
    .family<List<ShoppingItem>, Day>(
      (ref, tripEnd) =>
          ref.watch(shoppingRepositoryProvider).watchItems(tripEnd),
    );

final shoppingPrefsProvider =
    StreamProvider.autoDispose<Map<String, ShoppingPref>>(
      (ref) => ref.watch(shoppingRepositoryProvider).watchPrefs(),
    );

/// The shopping day (first day) of the period the owner picked, with the
/// chips or a period's 🛒 on the calendar (D-038); null: the usual
/// choice. A day rather than a period, so the calendar can ask for a
/// day's shopping without looking the period up.
final pickedTripProvider = NotifierProvider<PickedTrip, Day?>(PickedTrip.new);

class PickedTrip extends Notifier<Day?> {
  @override
  Day? build() => null;

  void pick(Day? shoppingDay) => state = shoppingDay;
}

/// The periods the chips offer: the one under way and the next, and
/// another opened from its 🛒 on the calendar (D-038, D-040). Empty when
/// there are neither; null while loading.
final tripChoicesProvider = Provider.autoDispose<List<ShoppingPeriod>?>((ref) {
  final periods = ref.watch(periodsProvider).value;
  final trips = ref.watch(shoppingTripsProvider);
  if (periods == null || trips == null) return null;
  final usual = [?trips.current, ?trips.next];
  final picked = ref.watch(pickedTripProvider);
  if (picked == null || usual.any((p) => p.shoppingDay == picked)) {
    return usual;
  }
  final other = periods.where((p) => p.shoppingDay == picked).firstOrNull;
  if (other == null) return usual;
  return [...usual, other]..sort((a, b) => a.start.compareTo(b.start));
});

/// The period the list shows: the one picked; else the one under way on
/// its own shopping day; else the next, unless nothing is planned in it
/// yet and the one under way has meals (D-036). Null while loading, and
/// when there's no period to show.
final shownTripProvider = Provider.autoDispose<ShoppingPeriod?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  final choices = ref.watch(tripChoicesProvider);
  if (trips == null || choices == null || choices.isEmpty) return null;
  final picked = ref.watch(pickedTripProvider);
  for (final p in choices) {
    if (p.shoppingDay == picked) return p;
  }
  final (:current, :next) = trips;
  if (current == null || next == null) return current ?? next;
  final today = Day.of(ref.watch(clockProvider)());
  if (current.shoppingDay == today) return current;
  final nextNeeds = ref.watch(shoppingSourcesProvider(next.range)).value;
  final currentNeeds = ref.watch(shoppingSourcesProvider(current.range)).value;
  if (nextNeeds == null || currentNeeds == null) return null;
  return nextNeeds.isEmpty && currentNeeds.isNotEmpty ? current : next;
});

/// A period's list, ready to show; null while loading.
///
/// What the pantry has moves to "You probably have" (D-065): for a period
/// that starts after today, the meals before its shopping day use the
/// pantry first.
final shoppingRowsProvider = Provider.autoDispose
    .family<ShoppingRows?, ShoppingPeriod>((ref, trip) {
      final sources = ref.watch(shoppingSourcesProvider(trip.range)).value;
      final items = ref.watch(shoppingItemsProvider(trip.end)).value;
      final prefs = ref.watch(shoppingPrefsProvider).value;
      final pantry = ref.watch(pantryItemsProvider).value;
      final today = Day.of(ref.watch(clockProvider)());
      final before = today.isBefore(trip.start)
          ? ref
                .watch(
                  shoppingSourcesProvider(
                    PlanPeriod(today, trip.start.add(-1)),
                  ),
                )
                .value
          : const <ShoppingSource>[];
      if (sources == null ||
          items == null ||
          prefs == null ||
          pantry == null ||
          before == null) {
        return null;
      }
      final ticks = {
        for (final i in items)
          if (i.name == null && i.checkedAt != null) i.itemKey,
      };
      final lines = buildShoppingLines(sources, prefs: prefs);
      final cover = pantryCover(
        [
          for (final l in lines)
            if (!l.staple) l,
        ],
        pantry,
        before: before,
      );
      return ShoppingRows([
        for (final line in lines)
          ShoppingRow.planned(
            line,
            ticked: ticks.contains(line.key),
            shoppingDay: trip.shoppingDay,
            cover: cover[line.key] ?? PantryCover.nothing,
          ),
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
  ShoppingRow.planned(
    ShoppingLine this.line, {
    required this.ticked,
    required Day this.shoppingDay,
    this.cover = PantryCover.nothing,
  }) : added = null,
       aisle = line.aisle,
       // Nothing to freeze when it's at home already.
       freezeDays = !line.staple && cover.kind == CoverKind.full
           ? const []
           : line.freezeDays(shoppingDay);

  ShoppingRow.added(ShoppingItem this.added, {required this.aisle})
    : line = null,
      shoppingDay = null,
      freezeDays = const [],
      cover = PantryCover.nothing,
      ticked = added.checkedAt != null;

  final ShoppingLine? line;
  final ShoppingItem? added;
  final Aisle aisle;
  final bool ticked;

  /// What the pantry has of it (D-065): planned items only, not staples.
  final PantryCover cover;

  /// The period's shopping day (its first day), for a planned item.
  final Day? shoppingDay;

  /// The days of the meals it must be frozen for when you shop (D-048).
  final List<Day> freezeDays;

  /// Every meal it's for needs it frozen.
  bool get freezeAll =>
      freezeDays.isNotEmpty &&
      line!.sources.every((s) => line!.mustFreeze(s, shoppingDay!));

  /// Whether what's bought for [s] goes in the freezer.
  bool freezes(ShoppingSource s) =>
      freezeDays.isNotEmpty && line!.mustFreeze(s, shoppingDay!);

  /// "Freeze it", "Freeze what's for Sat 26 Dec", or null.
  String? get freezeText {
    if (freezeDays.isEmpty) return null;
    if (freezeAll) return 'Freeze it';
    return "Freeze what's for ${freezeDays.map(shortDate).join(', ')}";
  }

  /// The shopping key: ticks, staples and aisles are stored by it.
  String get key => line?.key ?? added!.itemKey;

  /// "Garlic"; an item added by hand as typed, with a capital like the
  /// others ("Paper towels", "2 lemons").
  String get name {
    if (line case final l?) return l.name;
    final typed = added!.name!;
    return typed.isEmpty ? typed : typed[0].toUpperCase() + typed.substring(1);
  }

  /// An item the planned meals need, not one added by hand.
  bool get planned => line != null;

  bool get staple => line?.staple ?? false;

  /// The pantry has all of it, good on the days it's needed (D-065).
  bool get atHome => planned && !staple && cover.kind == CoverKind.full;

  /// Under "You probably have": a staple, or what the pantry has.
  bool get probablyHave => staple || atHome;

  /// "3 cloves", "4 slices + 1 cup", or "". When the pantry has some, what
  /// the meals not made yet need, to compare with it: a made meal took its
  /// share already ("8" eggs next to "6" at home read as too few).
  String get amount {
    final l = line;
    if (l == null) return '';
    if (cover.kind == CoverKind.none || !l.sources.any((s) => s.made)) {
      return l.amountText;
    }
    return addUpAmounts(l.sources.where((s) => !s.made)).join(' + ');
  }

  /// "Chili, Tacos", "Optional · Chili", "Salmon · Freeze it", "Chili ·
  /// You have 1 cup", "In the fridge · 1 gal", "Added by you".
  String get detail => switch (line) {
    null => 'Added by you',
    final l when atHome => [
      if (l.optional) 'Optional',
      atHomeText(cover.items),
    ].join(' · '),
    final l => [
      if (l.optional) 'Optional',
      l.recipeTitles.join(', '),
      ?freezeText,
      if (cover.kind == CoverKind.part) 'You have ${_have()}',
    ].join(' · '),
  };

  /// "1 cup", "2 + ½ lb", or "some".
  String _have() {
    final amounts = [
      for (final i in cover.items)
        if (leftText(i) case final t when t.isNotEmpty) t,
    ];
    return amounts.isEmpty ? 'some' : amounts.join(' + ');
  }

  /// The aisle the rules give it, before any choice of the owner's.
  Aisle get guessedAisle =>
      aisleFor(key, unitKeys: [for (final s in line?.sources ?? []) s.unit]);

  /// "Garlic: 3 cloves", "Parsley (optional)", "Salmon: 2 (freeze it)",
  /// "2 lemons".
  String get shareLine {
    final l = line;
    if (l == null) return name;
    final text = amount.isEmpty ? name : '$name: $amount';
    final notes = [
      if (l.optional) 'optional',
      if (freezeDays.isNotEmpty) freezeAll ? 'freeze it' : 'freeze some',
    ];
    return notes.isEmpty ? text : '$text (${notes.join(', ')})';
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
        if (!r.probablyHave) r,
    ];
    staples = [
      for (final r in sorted)
        if (r.probablyHave) r,
    ];
  }

  late final List<ShoppingRow> toBuy;

  /// "You probably have": staples, and what the pantry has (D-065).
  late final List<ShoppingRow> staples;

  bool get isEmpty => toBuy.isEmpty && staples.isEmpty;

  /// Only items added by hand: no meals planned for the trip yet.
  bool get nothingPlanned =>
      !toBuy.any((r) => r.planned) && !staples.any((r) => r.planned);

  /// How many items are still to buy (staples aside).
  int get left => toBuy.where((r) => !r.ticked).length;

  /// What the items still to buy cost (staples aside): whole items and
  /// packages, at US average prices (1h, D-080, D-086). Items added by
  /// hand are read like ingredient lines ("2 lemons").
  late final ShoppingCost leftCost = shoppingCost(
    [
      for (final r in toBuy)
        if (!r.ticked) ?r.line,
    ],
    typed: [
      for (final r in toBuy)
        if (!r.ticked && r.added != null) r.name,
    ],
  );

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
