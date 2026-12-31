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

/// The recipes to shop for without planning them (1d2, D-300).
final chosenRecipesProvider = StreamProvider.autoDispose<List<ChosenRecipe>>(
  (ref) => ref.watch(chosenRecipeRepositoryProvider).watch(),
);

/// What a list's planned meals need: a period's, or a shared plan's own.
/// The chosen recipes' own list has none.
final tripSourcesProvider = StreamProvider.autoDispose
    .family<List<ShoppingSource>, ShoppingTrip>((ref, trip) {
      final repo = ref.watch(shoppingRepositoryProvider);
      if (trip.isOwn) return Stream.value(const []);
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
/// a shared plan by its id (D-283). Both null: the list with the chosen
/// recipes on it (D-300). Null: the usual choice.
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
      : (day: trip.isOwn ? null : trip.shoppingDay, sharedPlanId: null);

  /// The list the chosen recipes are on, whichever that is.
  void pickChosen() => state = (day: null, sharedPlanId: null);
}

/// The period whose list opens by itself (D-036): the one under way on its
/// own shopping day; else the next, unless nothing is planned in it yet
/// and the one under way has meals. Its `trip` is null when there's no
/// period from today on. Null while loading.
///
/// A function, not a provider, like [_chosenTrip] and [_chosenOn]: planning
/// a meal while the tab is in the background changed a chain of providers
/// built on each other, and waking the tab then marked one of them dirty in
/// the middle of a build (L-305).
({ShoppingTrip? trip})? _usualPeriod(Ref ref) {
  final trips = ref.watch(shoppingTripsProvider);
  if (trips == null) return null;
  final (:current, :next) = trips;
  if (current == null || next == null) {
    final only = current ?? next;
    return (trip: only == null ? null : ShoppingTrip.period(only));
  }
  final today = Day.of(ref.watch(clockProvider)());
  if (current.shoppingDay == today) return (trip: ShoppingTrip.period(current));
  final nextNeeds = ref.watch(shoppingSourcesProvider(next.range)).value;
  final currentNeeds = ref.watch(shoppingSourcesProvider(current.range)).value;
  if (nextNeeds == null || currentNeeds == null) return null;
  return (
    trip: ShoppingTrip.period(
      nextNeeds.isEmpty && currentNeeds.isNotEmpty ? current : next,
    ),
  );
}

/// The list the chosen recipes are on (D-300): the period's that opens by
/// itself, so one list has everything for the next shop; their own when
/// there's no period. They move along as periods come and go, as nothing
/// ties them to one. Null while loading.
ShoppingTrip? _chosenTrip(Ref ref) {
  final usual = _usualPeriod(ref);
  if (usual == null) return null;
  return usual.trip ?? ShoppingTrip.own(Day.of(ref.watch(clockProvider)()));
}

/// The chosen recipes on [trip]'s list; null while loading.
List<ChosenRecipe>? _chosenOn(Ref ref, ShoppingTrip trip) {
  final home = _chosenTrip(ref);
  if (home == null) return null;
  return home == trip ? ref.watch(chosenRecipesProvider).value : const [];
}

/// The same, for the screen.
final tripChosenProvider = Provider.autoDispose
    .family<List<ChosenRecipe>?, ShoppingTrip>(_chosenOn);

/// The Shopping tab's own tabs (D-321): what to buy, what's at home, and
/// the cooked dishes left over (D-350).
enum ShoppingTab { list, pantry, leftovers }

/// The one shown, kept while the app runs; the app starts on List.
final shoppingTabProvider = NotifierProvider<ShoppingTabChoice, ShoppingTab>(
  ShoppingTabChoice.new,
);

class ShoppingTabChoice extends Notifier<ShoppingTab> {
  @override
  ShoppingTab build() => ShoppingTab.list;

  void set(ShoppingTab tab) {
    // What was picked to send belongs to the list.
    if (tab != state) ref.read(shoppingPickProvider.notifier).stop();
    state = tab;
  }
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
/// opened from its 🛒 on the calendar (D-038, D-040), your own when there's
/// no period but there are chosen recipes (D-300) or items added by hand
/// (D-390), then the shared plans with a list of their own (D-283), which
/// carry those items too. Empty when there are none; null while loading.
final tripChoicesProvider = Provider.autoDispose<List<ShoppingTrip>?>((ref) {
  final periods = ref.watch(periodsProvider).value;
  final trips = ref.watch(shoppingTripsProvider);
  final shared = ref.watch(sharedTripsProvider).value;
  final chosen = ref.watch(chosenRecipesProvider).value;
  if (periods == null || trips == null || shared == null || chosen == null) {
    return null;
  }
  final usual = [?trips.current, ?trips.next];
  final own = ShoppingTrip.own(Day.of(ref.watch(clockProvider)()));
  var showOwn = usual.isEmpty && chosen.isNotEmpty;
  if (usual.isEmpty && chosen.isEmpty && shared.isEmpty) {
    final items = ref.watch(shoppingItemsProvider(own)).value;
    if (items == null) return null;
    showOwn = items.any((i) => i.name != null);
  }
  final picked = ref.watch(pickedTripProvider)?.day;
  final other = picked == null || usual.any((p) => p.shoppingDay == picked)
      ? null
      : periods.where((p) => p.shoppingDay == picked).firstOrNull;
  final shown = [...usual, ?other]..sort((a, b) => a.start.compareTo(b.start));
  return [
    for (final p in shown) ShoppingTrip.period(p),
    if (showOwn) own,
    ...shared,
  ];
});

/// The list shown: the one picked; else the usual period's
/// ([_usualPeriod]). With no period under way, a shared plan's own
/// list comes before a period that starts later than its first dish
/// (D-283); with no period at all, your own (D-300, D-390) comes
/// first. Null while loading, and when there's no list
/// to show.
final shownTripProvider = Provider.autoDispose<ShoppingTrip?>((ref) {
  final trips = ref.watch(shoppingTripsProvider);
  final choices = ref.watch(tripChoicesProvider);
  if (trips == null || choices == null || choices.isEmpty) return null;
  final picked = ref.watch(pickedTripProvider);
  if (picked != null) {
    final chosenList = picked == (day: null, sharedPlanId: null)
        ? _chosenTrip(ref)
        : null;
    for (final t in choices) {
      if (switch (t) {
        _ when t == chosenList => true,
        ShoppingTrip(isOwn: true) => false,
        ShoppingTrip(:final sharedPlanId?) =>
          sharedPlanId == picked.sharedPlanId,
        _ => t.shoppingDay == picked.day,
      }) {
        return t;
      }
    }
  }
  final (:current, :next) = trips;
  if (current == null) {
    final shared = choices.where((t) => t.isShared).firstOrNull;
    if (next == null) {
      return choices.where((t) => t.isOwn).firstOrNull ?? shared;
    }
    return shared != null && shared.range.start.isBefore(next.start)
        ? shared
        : ShoppingTrip.period(next);
  }
  return _usualPeriod(ref)?.trip;
});

/// A list, ready to show; null while loading.
///
/// What the pantry has moves to "You probably have" (D-065): for a period
/// that starts after today, the meals before its shopping day use the
/// pantry first.
///
/// An item can be bought for some of what needs it and not the rest: the
/// planned meals' tick is the list's, and each chosen recipe has its own
/// (D-300). It's ticked once it's bought for all of them; till then the row
/// asks only for what's missing.
///
/// A meal that's made needs nothing any more (D-455): an item only made
/// meals needed is gone, unless it was ticked as bought.
final shoppingRowsProvider = Provider.autoDispose
    .family<ShoppingRows?, ShoppingTrip>((ref, trip) {
      final planned = ref.watch(tripSourcesProvider(trip)).value;
      final chosen = _chosenOn(ref, trip);
      final items = ref.watch(shoppingItemsProvider(trip)).value;
      final prefs = ref.watch(shoppingPrefsProvider).value;
      final pantry = ref.watch(pantryItemsProvider).value;
      final picks = ref.watch(pantryChoicesProvider).value;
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
      if (planned == null ||
          chosen == null ||
          items == null ||
          prefs == null ||
          pantry == null ||
          picks == null ||
          before == null) {
        return null;
      }
      final ticks = {
        for (final i in items)
          if (i.name == null && i.checkedAt != null) i.itemKey,
      };
      final buyOn = today.isAfter(trip.shoppingDay) ? today : trip.shoppingDay;
      final lines = buildShoppingLines([
        ...planned,
        for (final c in chosen) ...c.sources(buyOn),
      ], prefs: prefs);
      final bought = {for (final c in chosen) c.id: c.bought};
      bool has(ShoppingLine l, ShoppingSource s) => switch (s.chosenId) {
        null => ticks.contains(l.key),
        final id => bought[id]!.contains(l.key),
      };
      final cover = pantryCover(
        [
          for (final l in lines)
            if (!l.staple) l,
        ],
        pantry,
        before: before,
        // Each meal checks only the pantry its plan uses (D-279).
        uses: (s, i) => picks.forPlan(s.sharedPlanId).has(i),
      );
      return ShoppingRows([
        for (final line in lines)
          if (ticks.contains(line.key) || line.sources.any((s) => !s.made))
            ShoppingRow.planned(
              line,
              missing: [
                for (final s in line.sources)
                  if (!s.made && !has(line, s)) s,
              ],
              shoppingDay: trip.shoppingDay,
              cover: cover[line.key] ?? PantryCover.nothing,
            ),
        for (final i in items)
          if (i.name != null)
            ShoppingRow.added(
              i,
              aisle: prefs[i.itemKey]?.aisle ?? aisleFor(i.itemKey),
            ),
      ], allMade: planned.isNotEmpty && planned.every((s) => s.made));
    });

/// "Tue 15 – Sun 20" for a period's list, "Game night" for a shared
/// plan's, "Your list" for the one without a period.
String tripTitle(ShoppingTrip trip) => trip.name ?? periodRange(trip.range);

/// One row of the list: an item the planned meals and chosen recipes need
/// ([line]), or one the owner added by hand ([added]).
class ShoppingRow {
  /// The row for [whole], still to buy for [missing] of its sources: none,
  /// and it's ticked. Made meals are never missing any (D-455).
  factory ShoppingRow.planned(
    ShoppingLine whole, {
    required List<ShoppingSource> missing,
    required Day shoppingDay,
    PantryCover cover = PantryCover.nothing,
  }) => ShoppingRow._planned(
    _shownOf(whole, missing),
    whole: whole,
    ticked: missing.isEmpty,
    shoppingDay: shoppingDay,
    cover: cover,
  );

  /// What the row asks for: what's [missing]; once that's nothing, all of
  /// it but what made meals used, unless only they needed it.
  static ShoppingLine _shownOf(
    ShoppingLine whole,
    List<ShoppingSource> missing,
  ) {
    final open = missing.isNotEmpty
        ? missing
        : [
            for (final s in whole.sources)
              if (!s.made) s,
          ];
    return open.isEmpty || open.length == whole.sources.length
        ? whole
        : whole.only(open);
  }

  ShoppingRow._planned(
    ShoppingLine this.line, {
    required ShoppingLine this.whole,
    required this.ticked,
    required Day this.shoppingDay,
    required this.cover,
  }) : added = null,
       aisle = line.aisle,
       // Nothing to freeze when it's at home already.
       freezeDays = !line.staple && cover.kind == CoverKind.full
           ? const []
           : line.freezeDays(shoppingDay);

  ShoppingRow.added(ShoppingItem this.added, {required this.aisle})
    : line = null,
      whole = null,
      shoppingDay = null,
      freezeDays = const [],
      cover = PantryCover.nothing,
      ticked = added.checkedAt != null;

  /// What's still to buy; what was, once ticked.
  final ShoppingLine? line;

  /// Everything the item is for, bought already or not.
  final ShoppingLine? whole;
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

  /// Whether planned meals need it: their tick is the list's.
  bool get forMeals => line?.sources.any((s) => s.chosenId == null) ?? false;

  /// The chosen recipes that need it (D-300).
  Set<String> get chosenIds => {
    for (final s in whole?.sources ?? []) ?s.chosenId,
  };

  /// Bought for [s] already, while the item is still to buy for others.
  bool boughtFor(ShoppingSource s) => !ticked && !line!.sources.contains(s);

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

  /// "3 cloves", "4 slices + 1 cup", or "".
  String get amount => line?.amountText ?? '';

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
      ?haveText,
    ].join(' · '),
  };

  /// "You have 1 cup", when the pantry has some but not enough.
  String? get haveText =>
      cover.kind == CoverKind.part ? 'You have ${_have()}' : null;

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
  ShoppingRows(Iterable<ShoppingRow> rows, {this.allMade = false}) {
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

  /// There are meals planned, and every one is made (D-455).
  final bool allMade;

  late final List<ShoppingRow> toBuy;

  /// "You probably have": staples, and what the pantry has (D-065).
  late final List<ShoppingRow> staples;

  bool get isEmpty => toBuy.isEmpty && staples.isEmpty;

  /// Only items added by hand: no meals planned for the trip yet.
  bool get nothingPlanned =>
      !allMade &&
      !toBuy.any((r) => r.planned) &&
      !staples.any((r) => r.planned);

  /// Everything the chosen recipe [id] needs is bought (staples aside).
  bool allBoughtFor(String id) => !toBuy.any(
    (r) =>
        !r.ticked &&
        r.line != null &&
        r.line!.sources.any((s) => s.chosenId == id),
  );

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
