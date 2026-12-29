import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/nutrition/shopping_cost.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/shopping_trip.dart';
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

/// The shared plans with a list of their own: dishes you said you'd make
/// on days no period covers (D-283).
final sharedTripsProvider = StreamProvider.autoDispose<List<ShoppingTrip>>(
  (ref) => ref
      .watch(shoppingRepositoryProvider)
      .watchSharedTrips(Day.of(ref.watch(clockProvider)())),
);

/// What a list's meals need: a period's, or a shared plan's own.
final tripSourcesProvider = StreamProvider.autoDispose
    .family<List<ShoppingSource>, ShoppingTrip>((ref, trip) {
      final repo = ref.watch(shoppingRepositoryProvider);
      return switch (trip.sharedPlanId) {
        null => repo.watchSources(trip.range),
        final id => repo.watchSharedSources(id, trip.shoppingDay),
      };
    });

/// A list's ticks and hand-added items.
final shoppingItemsProvider = StreamProvider.autoDispose
    .family<List<ShoppingItem>, ShoppingTrip>(
      (ref, trip) => ref
          .watch(shoppingRepositoryProvider)
          .watchItems(trip.end, sharedPlanId: trip.sharedPlanId),
    );

final shoppingPrefsProvider =
    StreamProvider.autoDispose<Map<String, ShoppingPref>>(
      (ref) => ref.watch(shoppingRepositoryProvider).watchPrefs(),
    );

/// The list the owner picked with the chips, or with a period's 🛒 on the
/// calendar (D-038): a period by its shopping day (its first), so the
/// calendar can ask for a day's shopping without looking the period up, or
/// a shared plan by its id (D-283). Null: the usual choice.
final pickedTripProvider =
    NotifierProvider<PickedTrip, ({Day? day, String? sharedPlanId})?>(
      PickedTrip.new,
    );

class PickedTrip extends Notifier<({Day? day, String? sharedPlanId})?> {
  @override
  ({Day? day, String? sharedPlanId})? build() => null;

  void pick(Day shoppingDay) => state = (day: shoppingDay, sharedPlanId: null);

  void pickTrip(ShoppingTrip trip) => state = trip.isShared
      ? (day: null, sharedPlanId: trip.sharedPlanId)
      : (day: trip.shoppingDay, sharedPlanId: null);
}

/// The items picked to send to someone (D-284), by [ShoppingRow.id]; null
/// when not picking. `HomeShell` reads it too: back ends picking, and the
/// "+" hides meanwhile.
final shoppingPickProvider = NotifierProvider<ShoppingPick, Set<String>?>(
  ShoppingPick.new,
);

class ShoppingPick extends Notifier<Set<String>?> {
  @override
  Set<String>? build() => null;

  void start() => state = const {};

  void toggle(String id) {
    final picked = state ?? const {};
    state = picked.contains(id) ? ({...picked}..remove(id)) : {...picked, id};
  }

  void addAll(Iterable<String> ids) => state = {...?state, ...ids};

  void stop() => state = null;
}

/// The lists the chips offer: the period under way and the next, another
/// opened from its 🛒 on the calendar (D-038, D-040), then the shared
/// plans with a list of their own (D-283). Empty when there are none;
/// null while loading.
final tripChoicesProvider = Provider.autoDispose<List<ShoppingTrip>?>((ref) {
  final periods = ref.watch(periodsProvider).value;
  final trips = ref.watch(shoppingTripsProvider);
  final shared = ref.watch(sharedTripsProvider).value;
  if (periods == null || trips == null || shared == null) return null;
  final usual = [?trips.current, ?trips.next];
  final picked = ref.watch(pickedTripProvider)?.day;
  final other = picked == null || usual.any((p) => p.shoppingDay == picked)
      ? null
      : periods.where((p) => p.shoppingDay == picked).firstOrNull;
  final shown = [...usual, ?other]..sort((a, b) => a.start.compareTo(b.start));
  return [for (final p in shown) ShoppingTrip.period(p), ...shared];
});

/// The period the list shows: the one picked; else the one under way on
/// its own shopping day; else the next, unless nothing is planned in it
/// yet and the one under way has meals (D-036). With no period under way,
/// a shared plan's own list comes before a period that starts later than
/// its first dish (D-283). Null while loading, and when there's no list
/// to show.
final shownTripProvider = Provider.autoDispose<ShoppingTrip?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  final choices = ref.watch(tripChoicesProvider);
  if (trips == null || choices == null || choices.isEmpty) return null;
  final picked = ref.watch(pickedTripProvider);
  if (picked != null) {
    for (final t in choices) {
      if (t.isShared
          ? t.sharedPlanId == picked.sharedPlanId
          : t.shoppingDay == picked.day) {
        return t;
      }
    }
  }
  final (:current, :next) = trips;
  if (current == null) {
    final shared = choices.where((t) => t.isShared).firstOrNull;
    if (next == null) return shared;
    return shared != null && shared.range.start.isBefore(next.start)
        ? shared
        : ShoppingTrip.period(next);
  }
  if (next == null) return ShoppingTrip.period(current);
  final today = Day.of(ref.watch(clockProvider)());
  if (current.shoppingDay == today) return ShoppingTrip.period(current);
  final nextNeeds = ref.watch(shoppingSourcesProvider(next.range)).value;
  final currentNeeds = ref.watch(shoppingSourcesProvider(current.range)).value;
  if (nextNeeds == null || currentNeeds == null) return null;
  return ShoppingTrip.period(
    nextNeeds.isEmpty && currentNeeds.isNotEmpty ? current : next,
  );
});

/// A list, ready to show; null while loading.
///
/// What the pantry has moves to "You probably have" (D-065): for a period
/// that starts after today, the meals before its shopping day use the
/// pantry first.
final shoppingRowsProvider = Provider.autoDispose
    .family<ShoppingRows?, ShoppingTrip>((ref, trip) {
      final sources = ref.watch(tripSourcesProvider(trip)).value;
      final items = ref.watch(shoppingItemsProvider(trip)).value;
      final prefs = ref.watch(shoppingPrefsProvider).value;
      final pantry = ref.watch(pantryItemsProvider).value;
      final today = Day.of(ref.watch(clockProvider)());
      final before = today.isBefore(trip.range.start)
          ? ref
                .watch(
                  shoppingSourcesProvider(
                    PlanPeriod(today, trip.range.start.add(-1)),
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

/// "Tue 15 – Sun 20" for a period's list, "Game night" for a shared
/// plan's.
String tripTitle(ShoppingTrip trip) => trip.name ?? periodRange(trip.range);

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

  /// The list's shopping day (a period's first day), for a planned item.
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

  /// "Garlic: 2 cloves", for someone else to buy: no "optional" or
  /// "freeze it", which are for the cook (D-284).
  String get sendLine =>
      line == null || amount.isEmpty ? name : '$name: $amount';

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

  /// The rows with [ids], in the list's order.
  List<ShoppingRow> picked(Set<String> ids) => [
    for (final r in toBuy.followedBy(staples))
      if (ids.contains(r.id)) r,
  ];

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

  /// A few items as a message to someone (D-284): in store order, without
  /// the dates and aisles, which mean little to them.
  static String sendText(Iterable<ShoppingRow> rows) => [
    'From my shopping list:',
    for (final r in rows) '• ${r.sendLine}',
  ].join('\n');

  /// The list as text to send: what's left to buy, by aisle, staples left
  /// out.
  String shareText(ShoppingTrip trip) {
    final out = StringBuffer('Shopping list · ${tripTitle(trip)}');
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
