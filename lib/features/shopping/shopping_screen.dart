import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/share_receiver.dart';
import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/shopping_trip.dart';
import '../common/money.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../pantry/pantry_format.dart';
import '../pantry/pantry_providers.dart';
import '../pantry/shared_pantry.dart';
import '../plan/plan_format.dart';
import '../plan/plan_providers.dart';
import 'chosen_recipes.dart';
import 'shopping_providers.dart';
import 'shopping_tab_bar.dart';
import 'ticked_to_pantry.dart';

/// Shopping → List (D-036): everything the next shopping period's meals
/// need (D-040), by aisle, worked out from the plan each time. A tap ticks an item; press
/// and hold opens its sheet. Staples wait, folded, at the bottom. ⋮ →
/// "Send some items" turns taps into picking what to send (D-284).
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  /// "Today", and with it the trips, moves on when the app comes back the
  /// next day.
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        ref.invalidate(shoppingTripsProvider);
        ref.invalidate(sharedTripsProvider);
        // The pantry's dates count from today (D-065).
        ref.invalidate(shoppingRowsProvider);
        setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = Day.of(ref.watch(clockProvider)());
    final trips = ref.watch(tripChoicesProvider);
    final trip = ref.watch(shownTripProvider);
    final rows = trip == null ? null : ref.watch(shoppingRowsProvider(trip));
    final picks = ref.watch(shoppingPickProvider);
    final hasSharedPantry =
        ref.watch(sharedPantriesProvider).value?.isNotEmpty ?? false;
    // Another list ends picking, so nothing off screen is sent.
    ref.listen(
      shownTripProvider,
      (_, _) => ref.read(shoppingPickProvider.notifier).stop(),
    );

    return Scaffold(
      appBar: picks != null && rows != null
          ? _pickBar(rows, picks)
          : AppBar(
              title: const Text('Shopping list'),
              actions: [
                IconButton(
                  tooltip: 'Share the list',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: trip == null || rows == null || rows.left == 0
                      ? null
                      : () => _share(trip, rows),
                ),
                PopupMenuButton<void>(
                  tooltip: 'More options',
                  enabled: trip != null && rows != null,
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      enabled: rows != null && !rows.isEmpty,
                      onTap: ref.read(shoppingPickProvider.notifier).start,
                      child: const Text('Send some items'),
                    ),
                    PopupMenuItem(
                      onTap: _refresh,
                      child: const Text('Refresh list'),
                    ),
                    PopupMenuItem(
                      enabled: rows != null && rows.ticked > 0,
                      onTap: () => _untickAll(trip!, rows!),
                      child: const Text('Untick all'),
                    ),
                    if (trip != null && (trip.isShared || hasSharedPantry))
                      PopupMenuItem(
                        onTap: () => pickPantryFor(
                          context,
                          sharedPlanId: trip.sharedPlanId,
                          // The chosen recipes' list has a name too (D-300),
                          // but checks the pantry of your own meals.
                          planName: trip.isShared ? trip.name : null,
                        ),
                        child: const Text('Choose pantry'),
                      ),
                  ],
                ),
              ],
              bottom: const ShoppingTabBar(),
            ),
      body: trips != null && trips.isEmpty
          ? const _NoPeriods()
          : trip == null || trips == null
          ? const SizedBox.shrink()
          : RefreshIndicator(
              onRefresh: _refresh,
              child: _list(trips, trip, today, rows, picks),
            ),
    );
  }

  /// While picking what to send: ✕, how many, all that's left to buy, and
  /// Send.
  AppBar _pickBar(ShoppingRows rows, Set<String> picks) {
    final notifier = ref.read(shoppingPickProvider.notifier);
    final picked = rows.picked(picks);
    final left = [
      for (final r in rows.toBuy)
        if (!r.ticked) r.id,
    ];
    return AppBar(
      leading: IconButton(
        tooltip: 'Cancel selection',
        icon: const Icon(Icons.close),
        onPressed: notifier.stop,
      ),
      title: Text(picked.isEmpty ? 'Pick items' : '${picked.length} selected'),
      actions: [
        if (!left.every(picks.contains))
          IconButton(
            tooltip: 'Select all',
            icon: const Icon(Icons.select_all),
            onPressed: () => notifier.addAll(left),
          ),
        IconButton(
          tooltip: 'Send',
          icon: const Icon(Icons.send_outlined),
          onPressed: picked.isEmpty ? null : () => _sendPicked(picked),
        ),
      ],
      bottom: const ShoppingTabBar(),
    );
  }

  Widget _list(
    List<ShoppingTrip> trips,
    ShoppingTrip trip,
    Day today,
    ShoppingRows? rows,
    Set<String>? picks,
  ) {
    // While picking, a tap or a press picks the item instead.
    void pick(ShoppingRow r) =>
        ref.read(shoppingPickProvider.notifier).toggle(r.id);
    final onTap = picks != null ? pick : (ShoppingRow r) => _toggle(trip, r);
    final onHold = picks != null
        ? pick
        : (ShoppingRow r) => _openItem(r, today);
    return ListView(
      // Pull down to refresh even when the list is short.
      physics: const AlwaysScrollableScrollPhysics(),
      // Room at the bottom for the "+".
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        _Header(trips: trips, shown: trip, today: today, rows: rows),
        if (rows == null)
          const SizedBox.shrink()
        else if (rows.isEmpty)
          _Empty(trip: trip, allMade: rows.allMade)
        else ...[
          if (rows.nothingPlanned && !trip.isOwn) const _NoMeals(),
          for (final (aisle, list) in rows.byAisle)
            _AisleSection(
              key: ValueKey(aisle),
              title: aisle.label,
              rows: list,
              picks: picks,
              onTap: onTap,
              onHold: onHold,
            ),
          if (rows.toBuy.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Nothing else to buy.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (picks == null) TickedToPantryButton(trip: trip, rows: rows),
          if (rows.staples.isNotEmpty)
            _Staples(
              key: const ValueKey('staples'),
              rows: rows.staples,
              picks: picks,
              onTap: onTap,
              onHold: onHold,
            ),
        ],
      ],
    );
  }

  /// Reads the periods, today's date and the plan again (D-052 item 7,
  /// D-054). The list follows the plan by itself (D-036); this is for
  /// peace of mind, and for a day that turned over while the app was open.
  Future<void> _refresh() async {
    final messenger = ScaffoldMessenger.of(context);
    ref.invalidate(periodsProvider);
    ref.invalidate(shoppingTripsProvider);
    ref.invalidate(sharedTripsProvider);
    ref.invalidate(shoppingSourcesProvider);
    ref.invalidate(tripSourcesProvider);
    ref.invalidate(shoppingItemsProvider);
    ref.invalidate(shoppingPrefsProvider);
    ref.invalidate(chosenRecipesProvider);
    setState(() {});
    final trip = ref.read(shownTripProvider);
    if (trip != null) {
      await Future.wait([
        ref.read(tripSourcesProvider(trip).future),
        ref.read(shoppingItemsProvider(trip).future),
      ]);
    }
    showSnackOn(messenger, 'The list matches the plan');
  }

  void _toggle(ShoppingTrip trip, ShoppingRow row) {
    final repo = ref.read(shoppingRepositoryProvider);
    final end = trip.end;
    if (row.added case final item?) {
      repo.setItemTicked(item.id, !row.ticked, tripEnd: end);
    } else {
      repo.tick(
        end,
        row.key,
        !row.ticked,
        sharedPlanId: trip.sharedPlanId,
        planned: row.forMeals,
        chosen: row.chosenIds,
      );
    }
  }

  /// The item's sheet. Every choice closes it first, then acts, with a
  /// snack and Undo (a snack would show behind the sheet, D-031).
  Future<void> _openItem(ShoppingRow row, Day today) async {
    final choice = await showAppSheet<_Choice>(
      context,
      scrollControlled: true,
      builder: (_) => _ItemSheet(row: row, today: today),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(shoppingRepositoryProvider);
    final before = ref.read(shoppingPrefsProvider).value?[row.key];
    switch (choice) {
      case _SetStaple(:final on):
        if (on == row.staple) return;
        // Back to the default rather than storing what it says anyway.
        final keep = on == defaultStaples.contains(row.key) ? null : on;
        await repo.setStaple(row.key, keep);
        showSnackOn(
          messenger,
          on
              ? 'Moved ${row.name} to You probably have'
              : '${row.name} is back on the list',
          actionLabel: 'Undo',
          onAction: () => repo.setStaple(row.key, before?.staple),
        );
      case _MoveTo(:final aisle):
        if (aisle == row.aisle) return;
        await repo.setAisle(row.key, aisle == row.guessedAisle ? null : aisle);
        showSnackOn(
          messenger,
          'Moved ${row.name} to ${aisle.label}',
          actionLabel: 'Undo',
          onAction: () => repo.setAisle(row.key, before?.aisle),
        );
      case _Delete():
        final id = row.added!.id;
        await repo.deleteItem(id);
        showSnackOn(
          messenger,
          'Deleted ${row.name}',
          actionLabel: 'Undo',
          onAction: () => repo.restoreItem(id),
        );
      case _OutOfIt():
        // What the pantry said it had is gone: used up (D-065).
        final pantry = ref.read(pantryRepositoryProvider);
        final ids = [for (final i in row.cover.items) i.id];
        await pantry.markGone(ids, PantryGone.used);
        showSnackOn(
          messenger,
          row.atHome
              ? '${row.name} is back on the list'
              : '${row.name} is out of the pantry',
          actionLabel: 'Undo',
          onAction: () => pantry.restoreGone(ids),
        );
    }
  }

  /// Android's share sheet with what's left to buy; without one, the
  /// clipboard.
  Future<void> _share(ShoppingTrip trip, ShoppingRows rows) => _sendText(
    rows.shareText(trip),
    subject: 'Shopping list · ${tripTitle(trip)}',
    copied: 'Copied the list',
  );

  /// The same with only the picked items (D-284), and picking ends. They
  /// stay unticked: sending isn't buying.
  Future<void> _sendPicked(List<ShoppingRow> picked) {
    ref.read(shoppingPickProvider.notifier).stop();
    return _sendText(
      ShoppingRows.sendText(picked),
      subject: 'Shopping list',
      copied: 'Copied ${plural(picked.length, 'item')}',
    );
  }

  Future<void> _sendText(
    String text, {
    required String subject,
    required String copied,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (await ShareReceiver.shareText(text, subject: subject)) return;
    await Clipboard.setData(ClipboardData(text: text));
    showSnackOn(messenger, copied);
  }

  Future<void> _untickAll(ShoppingTrip trip, ShoppingRows rows) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(shoppingRepositoryProvider);
    final count = rows.ticked;
    final chosen = ref.read(chosenRecipeRepositoryProvider);
    final onList = ref.read(tripChosenProvider(trip)) ?? const [];
    final ids = await repo.untickAll(trip.end, sharedPlanId: trip.sharedPlanId);
    final bought = await chosen.clearBought([for (final c in onList) c.id]);
    showSnackOn(
      messenger,
      'Unticked ${plural(count, 'item')}',
      actionLabel: 'Undo',
      onAction: () async {
        await repo.retick(ids);
        await chosen.restoreBought(bought);
      },
    );
  }
}

/// The list's "+", in `HomeShell`'s Scaffold (L-018): adds an item
/// by hand to the trip on screen, or with none to your own list, which it
/// starts (D-390).
class ShoppingFab extends ConsumerWidget {
  const ShoppingFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Null while loading only: with no list at all, it's your own.
    final trip = ref.watch(tripChoicesProvider)?.isEmpty ?? false
        ? ShoppingTrip.own(Day.of(ref.watch(clockProvider)()))
        : ref.watch(shownTripProvider);
    return FloatingActionButton(
      tooltip: 'Add an item',
      onPressed: trip == null
          ? null
          : () => _addItem(context, ref.read(shoppingRepositoryProvider), trip),
      child: const Icon(Icons.add),
    );
  }
}

Future<void> _addItem(
  BuildContext context,
  ShoppingRepository repo,
  ShoppingTrip trip,
) async {
  final text = await askText(
    context,
    title: 'Add to the list',
    hint: '2 lemons, paper towels…',
  );
  if (text == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final id = await repo.addItem(trip.end, text);
  if (id == null) return;
  showSnackOn(
    messenger,
    'Added $text',
    actionLabel: 'Undo',
    onAction: () => repo.deleteItem(id),
  );
}

/// The trip's days (chips to switch when there's another to offer), its
/// shopping day and how much is left.
class _Header extends ConsumerWidget {
  const _Header({
    required this.trips,
    required this.shown,
    required this.today,
    required this.rows,
  });

  /// The trips to offer, [shown] among them.
  final List<ShoppingTrip> trips;
  final ShoppingTrip shown;
  final Day today;
  final ShoppingRows? rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final shop = shown.shoppingDay;
    final day = switch (shop.difference(today)) {
      _ when shown.isOwn => 'No shopping period yet',
      // No period says when you shop (D-283): the days it's for.
      _ when shown.isShared =>
        'For ${switch (shown.range) {
              PlanPeriod(length: > 1) => periodRange(shown.range),
              PlanPeriod(:final start) when start == today => 'today',
              PlanPeriod(:final start) when start == today.add(1) => 'tomorrow',
              PlanPeriod(:final start) => dayChip(start, today),
            }}'
            ' · no shopping period yet',
      0 => 'Shopping day: today',
      1 => 'Shopping day: tomorrow',
      < 0 => 'Shopping day was ${dayChip(shop, today)}',
      _ => 'Shopping day: ${dayChip(shop, today)}',
    };
    final rows = this.rows;
    final summary = [
      day,
      if (rows != null && rows.toBuy.isNotEmpty)
        rows.left == 0 ? 'all ticked' : '${rows.left} to buy',
    ].join(' · ');
    final cost = rows == null ? null : costSummary(rows);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (trips.length < 2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(tripTitle(shown), style: theme.textTheme.titleMedium),
          )
        else
          Wrap(
            spacing: 8,
            children: [
              for (final t in trips)
                ChoiceChip(
                  label: Text(tripTitle(t)),
                  selected: t == shown,
                  onSelected: (_) =>
                      ref.read(pickedTripProvider.notifier).pickTrip(t),
                ),
            ],
          ),
        const SizedBox(height: 4),
        Text(summary, style: muted),
        if (cost != null) Text(cost, style: muted),
        ChosenRecipesRow(trip: shown, rows: rows),
      ],
    );
  }
}

/// What's left to buy costs (1h, D-086): "≈ \$34 in all · 2 items not
/// priced", or "≈ \$21 for what's left" once some are ticked. Null when
/// nothing left could be priced.
String? costSummary(ShoppingRows rows) {
  if (rows.left == 0) return null;
  final cost = rows.leftCost;
  if (cost.cents <= 0) return null;
  final money = approxTotal(cost.cents);
  return [
    rows.left == rows.toBuy.length ? '$money in all' : "$money for what's left",
    if (cost.notPriced > 0) '${plural(cost.notPriced, 'item')} not priced',
  ].join(' · ');
}

/// Nothing planned for the trip, or only meals made already ([allMade]),
/// and nothing added by hand.
class _Empty extends StatelessWidget {
  const _Empty({required this.trip, required this.allMade});

  final ShoppingTrip trip;
  final bool allMade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 0),
      child: Column(
        children: [
          Icon(Icons.shopping_cart_outlined, size: 48, color: muted),
          const SizedBox(height: 12),
          Text(
            allMade ? 'Nothing to buy' : 'Nothing to buy yet',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            trip.isOwn
                ? "The recipes you picked don't list any ingredients."
                : allMade
                ? 'Every meal planned for ${periodRange(trip.range)} is made.'
                : 'Plan the meals for ${periodRange(trip.range)} and '
                      'everything they need shows up here, by aisle.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => context.go(Paths.plan),
            child: const Text('Go to the plan'),
          ),
        ],
      ),
    );
  }
}

/// No shopping period from today on (D-040): the way to make one.
class _NoPeriods extends StatelessWidget {
  const _NoPeriods();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: EmptyPage(
        icon: Icons.shopping_cart_outlined,
        title: 'No shopping period yet',
        text:
            'Plan some meals, and everything they need shows up here, by '
            'aisle.',
        infoTitle: 'Shopping without a plan',
        info:
            'For a few recipes: under My recipes, press and hold one, then '
            'tap the cart.\n'
            'For anything else: tap +.',
        actions: [
          FilledButton.tonal(
            onPressed: () => context.go(Paths.plan),
            child: const Text('Go to the plan'),
          ),
        ],
      ),
    );
  }
}

/// Above a list of hand-added items only (carried over, D-036): no meals
/// planned for the trip yet, and the way to plan them (D-038).
class _NoMeals extends StatelessWidget {
  const _NoMeals();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'No meals planned for these days yet.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.go(Paths.plan),
            child: const Text('Go to the plan'),
          ),
        ],
      ),
    );
  }
}

/// An aisle's heading and its rows.
class _AisleSection extends StatelessWidget {
  const _AisleSection({
    super.key,
    required this.title,
    required this.rows,
    required this.picks,
    required this.onTap,
    required this.onHold,
  });

  final String title;
  final List<ShoppingRow> rows;
  final Set<String>? picks;
  final ValueChanged<ShoppingRow> onTap;
  final ValueChanged<ShoppingRow> onHold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          Card.filled(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final r in rows)
                  _ItemTile(
                    key: ValueKey(r.id),
                    row: r,
                    picked: picks?.contains(r.id),
                    onTap: () => onTap(r),
                    onHold: () => onHold(r),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Staples, folded: "You probably have · 4" and their names.
class _Staples extends StatelessWidget {
  const _Staples({
    super.key,
    required this.rows,
    required this.picks,
    required this.onTap,
    required this.onHold,
  });

  final List<ShoppingRow> rows;
  final Set<String>? picks;
  final ValueChanged<ShoppingRow> onTap;
  final ValueChanged<ShoppingRow> onHold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Card.filled(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          // Stays open or closed while the list changes.
          key: const PageStorageKey('staples'),
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text('You probably have · ${rows.length}'),
          subtitle: Text(
            rows.map((r) => r.name).join(', '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          children: [
            for (final r in rows)
              _ItemTile(
                key: ValueKey(r.id),
                row: r,
                picked: picks?.contains(r.id),
                onTap: () => onTap(r),
                onHold: () => onHold(r),
              ),
          ],
        ),
      ),
    );
  }
}

/// One item: a tick box, its name, the recipes that need it, and how much.
class _ItemTile extends StatelessWidget {
  const _ItemTile({
    super.key,
    required this.row,
    required this.picked,
    required this.onTap,
    required this.onHold,
  });

  final ShoppingRow row;

  /// Whether it's picked to be sent; null when not picking (D-284).
  final bool? picked;
  final VoidCallback onTap;
  final VoidCallback onHold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final ticked = row.ticked;
    final picked = this.picked;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 16),
      selected: picked ?? false,
      selectedTileColor: theme.colorScheme.secondaryContainer,
      selectedColor: theme.colorScheme.onSecondaryContainer,
      // Round while picking, so it doesn't look like ticking off. As wide
      // as the tick box, so the names don't move.
      leading: picked == null
          ? Checkbox(value: ticked, onChanged: (_) => onTap())
          : SizedBox.square(
              dimension: 48,
              child: Icon(
                picked ? Icons.check_circle : Icons.circle_outlined,
                color: picked ? theme.colorScheme.primary : muted,
                semanticLabel: picked ? 'Selected' : 'Not selected',
              ),
            ),
      title: Text(
        row.name,
        style: ticked
            ? TextStyle(decoration: TextDecoration.lineThrough, color: muted)
            : null,
      ),
      subtitle: Text(row.detail, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: row.amount.isEmpty
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: Text(
                row.amount,
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: ticked ? muted : null,
                ),
              ),
            ),
      onTap: onTap,
      onLongPress: onHold,
    );
  }
}

/// What the owner chose in an item's sheet.
sealed class _Choice {
  const _Choice();
}

class _SetStaple extends _Choice {
  const _SetStaple(this.on);
  final bool on;
}

class _MoveTo extends _Choice {
  const _MoveTo(this.aisle);
  final Aisle aisle;
}

class _Delete extends _Choice {
  const _Delete();
}

class _OutOfIt extends _Choice {
  const _OutOfIt();
}

/// An item's sheet: which meals need it and how much, what the pantry has
/// of it with "I'm out of it" (D-065), "I always have this", its aisle;
/// Delete for an item added by hand.
class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.row, required this.today});

  final ShoppingRow row;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final heading = theme.textTheme.titleSmall;
    void close(_Choice c) => Navigator.pop(context, c);
    final whole = row.whole;

    return SheetScaffold(
      title: row.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (whole == null)
            Text('Added by you', style: muted)
          else ...[
            // Every meal below, made ones too (the row may leave them out).
            if (whole.sources.length > 1 && whole.amountText.isNotEmpty)
              Text(
                '${whole.amountText} in all',
                style: theme.textTheme.bodyLarge,
              ),
            const SizedBox(height: 8),
            Text('For', style: heading),
            const SizedBox(height: 4),
            for (final s in whole.sources)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(_sourceText(s), style: muted),
              ),
            if (row.cover.items.isNotEmpty) ...[
              const Divider(height: 24),
              Text('At home', style: heading),
              const SizedBox(height: 4),
              for (final i in row.cover.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(_atHome(i), style: muted),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.remove_shopping_cart_outlined),
                title: const Text("I'm out of it"),
                subtitle: Text(
                  row.atHome
                      ? 'Takes it off the pantry and puts it back on the list'
                      : 'Takes it off the pantry',
                ),
                onTap: () => close(const _OutOfIt()),
              ),
            ],
            const Divider(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('I always have this'),
              subtitle: const Text('Keep it under You probably have'),
              value: row.staple,
              onChanged: (on) => close(_SetStaple(on)),
            ),
          ],
          const SizedBox(height: 8),
          Text('Aisle', style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in Aisle.values)
                ChoiceChip(
                  label: Text(a.label),
                  selected: a == row.aisle,
                  onSelected: (_) => close(_MoveTo(a)),
                ),
            ],
          ),
          if (whole == null) ...[
            const Divider(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () => close(const _Delete()),
            ),
          ],
        ],
      ),
    );
  }

  /// "Milk · 1 gal · in the fridge · Keeps until about Fri 25", "Rice ·
  /// in the cupboard · Added today".
  String _atHome(PantryItem i) => [
    capitalized(i.name),
    if (leftText(i) case final t when t.isNotEmpty) t,
    i.place.inThe,
    keepsText(i, today),
  ].join(' · ');

  /// "Mon 21 · Chili · 2 cups", "Today · Tacos · 1 (optional)", "Sat 26 ·
  /// Salmon · 2 · freeze it", "Today · Fried rice · 2 · made"; a chosen
  /// recipe has no day (D-300): "Chili · 2 cups · bought".
  String _sourceText(ShoppingSource s) {
    final amount = s.amountText;
    final text = [
      if (s.chosenId == null) dayChip(s.day, today),
      s.recipeTitle,
      if (amount.isNotEmpty) amount,
    ].join(' · ');
    final optional = s.optional ? '$text (optional)' : text;
    if (s.made) return '$optional · made';
    if (row.boughtFor(s)) return '$optional · bought';
    return row.freezes(s) ? '$optional · freeze it' : optional;
  }
}
