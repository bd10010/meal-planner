import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_groups.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'pantry_format.dart';
import 'pantry_providers.dart';

/// The Pantry tab (2a, D-065): what's at home, "Use soon" first, then by
/// place. Swipe right when it's used up, left when it's thrown out; a tap
/// opens its sheet. The "+" is `PantryFab`, in `HomeShell` (L-018).
///
/// Chips at the top show only a place or a food group, and the search
/// button finds by name (D-089). The same food bought twice is one row;
/// a swipe takes the one to use first, a tap lists each.
class PantryScreen extends ConsumerStatefulWidget {
  const PantryScreen({super.key});

  @override
  ConsumerState<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends ConsumerState<PantryScreen> {
  /// "Today" moves on when the app comes back the next day.
  late final AppLifecycleListener _life;

  /// Swiped away, until the pantry no longer has them: a dismissed row
  /// must leave the list at once, before the database answers.
  final _dismissed = <String>{};

  var _filter = const PantryFilter();

  /// The title bar is a search box.
  var _searching = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onResume: () {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = Day.of(ref.watch(clockProvider)());
    ref.listen(pantryItemsProvider, (_, next) {
      final ids = {for (final i in next.value ?? <PantryItem>[]) i.id};
      _dismissed.removeWhere((id) => !ids.contains(id));
    });
    final items = ref.watch(pantryItemsProvider).value;
    final all = [
      for (final i in items ?? <PantryItem>[])
        if (!_dismissed.contains(i.id)) i,
    ];
    final shown = [
      for (final i in all)
        if (_filter.matches(i)) i,
    ];

    return PopScope(
      // Back first closes the search.
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stopSearching();
      },
      child: Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  controller: _search,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Find in the pantry',
                    border: InputBorder.none,
                  ),
                  onChanged: (t) =>
                      setState(() => _filter = _filter.copyWith(text: t)),
                )
              : const Text('Pantry'),
          actions: [
            if (_searching)
              IconButton(
                tooltip: 'Close search',
                icon: const Icon(Icons.close),
                onPressed: _stopSearching,
              )
            else if (all.isNotEmpty)
              IconButton(
                tooltip: 'Search',
                icon: const Icon(Icons.search),
                onPressed: () => setState(() => _searching = true),
              ),
          ],
        ),
        body: items == null
            ? const SizedBox.shrink()
            : all.isEmpty
            ? const _Empty()
            : ListView(
                // Room at the bottom for the "+".
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  _FilterChips(
                    filter: _filter,
                    groups: foodGroupsIn(all),
                    onChanged: (f) => setState(() => _filter = f),
                  ),
                  if (shown.isEmpty)
                    _NoMatch(
                      onClear: () {
                        _search.clear();
                        setState(() => _filter = const PantryFilter());
                      },
                    ),
                  for (final (title, list) in pantrySections(shown, today))
                    _Section(
                      key: ValueKey(title),
                      title: title,
                      children: [
                        for (final same in sameFoodTogether(list))
                          _ItemRow(
                            key: ValueKey(same.first.id),
                            items: same,
                            today: today,
                            onGone: (reason) => _gone(same.first, reason),
                            onTap: () => same.length == 1
                                ? _open(same.single, today)
                                : _openSame(same, today),
                          ),
                      ],
                    ),
                ],
              ),
      ),
    );
  }

  void _stopSearching() {
    _search.clear();
    setState(() {
      _searching = false;
      _filter = _filter.copyWith(text: '');
    });
  }

  /// The same food bought more than once: each one, to open its sheet.
  Future<void> _openSame(List<PantryItem> same, Day today) async {
    final picked = await showAppSheet<PantryItem>(
      context,
      scrollControlled: true,
      builder: (context) => SheetScaffold(
        title: capitalized(same.first.name),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final i in same)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  [
                    if (leftText(i) case final t when t.isNotEmpty)
                      capitalized(t)
                    else
                      'Some',
                    'added ${shortDate(i.addedOn)}',
                  ].join(' · '),
                ),
                subtitle: Text(keepsText(i, today)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, i),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _open(picked, today);
  }

  /// Used up or thrown out (a swipe or the sheet), with Undo.
  Future<void> _gone(PantryItem item, PantryGone reason) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(pantryRepositoryProvider);
    setState(() => _dismissed.add(item.id));
    await repo.markGone([item.id], reason);
    final name = capitalized(item.name);
    showSnackOn(
      messenger,
      reason == PantryGone.used ? '$name used up' : '$name thrown out',
      actionLabel: 'Undo',
      onAction: () {
        if (mounted) setState(() => _dismissed.remove(item.id));
        repo.restoreGone([item.id]);
      },
    );
  }

  /// The item's sheet. Every choice closes it first, then acts, with a
  /// snack and Undo (D-031).
  Future<void> _open(PantryItem item, Day today) async {
    final choice = await showAppSheet<_Choice>(
      context,
      scrollControlled: true,
      builder: (_) => _ItemSheet(item: item, today: today),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(pantryRepositoryProvider);
    final name = capitalized(item.name);
    void undoable(String text) => showSnackOn(
      messenger,
      text,
      actionLabel: 'Undo',
      onAction: () => repo.revert(item),
    );
    switch (choice) {
      case _SetLeft(:final left):
        if (left == item.left) return;
        await repo.setLeft(item.id, left);
        undoable(leftChangedText(item.copyWith(left: left)));
      case _SetPlace(:final place):
        if (place == item.place) return;
        await repo.setPlace(item.id, place);
        undoable('Moved $name to the ${place.label.toLowerCase()}');
      case _SetDate(:final day):
        if (day == item.expiresOn) return;
        await repo.setExpiry(item.id, day);
        undoable(
          day == null
              ? '$name has no date now'
              : '$name: good until ${shortDate(day)}',
        );
      case _Gone(:final reason):
        await _gone(item, reason);
      case _Delete():
        await repo.delete(item.id);
        showSnackOn(
          messenger,
          'Deleted $name',
          actionLabel: 'Undo',
          onAction: () => repo.restore(item.id),
        );
    }
  }
}

/// The tab's sections: "Use soon" (past its date or nearly, by date), then
/// Fridge, Freezer and Cupboard (by date, then name); empty ones left out.
@visibleForTesting
List<(String, List<PantryItem>)> pantrySections(
  List<PantryItem> items,
  Day today,
) {
  int byDate(PantryItem a, PantryItem b) {
    final ea = a.expiresOn, eb = b.expiresOn;
    if (ea != eb) {
      if (ea == null) return 1;
      if (eb == null) return -1;
      final c = ea.compareTo(eb);
      if (c != 0) return c;
    }
    final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return n != 0 ? n : a.id.compareTo(b.id);
  }

  final soon = [
    for (final i in items)
      if (i.useSoon(today)) i,
  ]..sort(byDate);
  return [
    if (soon.isNotEmpty) ('Use soon', soon),
    for (final p in PantryPlace.values)
      if ([
            for (final i in items)
              if (i.place == p && !i.useSoon(today)) i,
          ]
          case final list when list.isNotEmpty)
        (p.label, list..sort(byDate)),
  ];
}

/// Nothing at home yet.
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
      child: Column(
        children: [
          Icon(Icons.kitchen_outlined, size: 48, color: muted),
          const SizedBox(height: 12),
          Text('Nothing here yet', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Tap + to add what you have at home, or to scan a receipt. The '
            'shopping list then leaves out what you have, and marking a meal '
            'Made takes what it used.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// A section's heading and its rows, as the shopping list's aisles.
class _Section extends StatelessWidget {
  const _Section({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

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
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

/// The green of "Used up" behind a row swiped right.
const _usedGreen = Color(0xFF2E7D32);

/// One food: its name, how long it keeps, how much is left. Swipe right:
/// used up; left: thrown out. The same food bought more than once is one
/// row: the dates are the first one's, a swipe takes the first one.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.items,
    required this.today,
    required this.onGone,
    required this.onTap,
  });

  final List<PantryItem> items;
  final Day today;
  final ValueChanged<PantryGone> onGone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = items.first;
    final past = (item.daysLeft(today) ?? 0) < 0;
    final left = leftTogetherText(items);
    final keeps = keepsText(item, today);
    return Dismissible(
      key: ValueKey('swipe:${item.id}'),
      background: _SwipeBack(
        color: _usedGreen,
        onColor: Colors.white,
        icon: Icons.check_circle_outline,
        label: 'Used up',
        start: true,
      ),
      secondaryBackground: _SwipeBack(
        color: scheme.error,
        onColor: scheme.onError,
        icon: Icons.delete_outline,
        label: 'Thrown out',
        start: false,
      ),
      onDismissed: (direction) => onGone(
        direction == DismissDirection.startToEnd
            ? PantryGone.used
            : PantryGone.thrownOut,
      ),
      child: ListTile(
        title: Text(capitalized(item.name)),
        subtitle: Text(
          items.length == 1 ? keeps : '$keeps · first of ${items.length}',
          style: past ? TextStyle(color: scheme.error) : null,
        ),
        trailing: left.isEmpty
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Text(
                  left,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
        onTap: onTap,
      ),
    );
  }
}

/// What shows behind a row while it's swiped.
class _SwipeBack extends StatelessWidget {
  const _SwipeBack({
    required this.color,
    required this.onColor,
    required this.icon,
    required this.label,
    required this.start,
  });

  final Color color;
  final Color onColor;
  final IconData icon;
  final String label;

  /// Shown at the start (left) edge: the row is swiped right.
  final bool start;

  @override
  Widget build(BuildContext context) {
    final parts = [
      Icon(icon, color: onColor),
      const SizedBox(width: 8),
      Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: onColor),
      ),
    ];
    return ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisAlignment: start
              ? MainAxisAlignment.start
              : MainAxisAlignment.end,
          children: start ? parts : parts.reversed.toList(),
        ),
      ),
    );
  }
}

/// What the owner chose in an item's sheet.
sealed class _Choice {
  const _Choice();
}

class _SetLeft extends _Choice {
  const _SetLeft(this.left);
  final double left;
}

class _SetPlace extends _Choice {
  const _SetPlace(this.place);
  final PantryPlace place;
}

class _SetDate extends _Choice {
  const _SetDate(this.day);
  final Day? day;
}

class _Gone extends _Choice {
  const _Gone(this.reason);
  final PantryGone reason;
}

class _Delete extends _Choice {
  const _Delete();
}

/// How much is left, as the sheet's chips: one tap each (D-065 said a
/// slider; chips are quicker).
const leftChoices = [
  ('All', 1.0),
  ('¾', 0.75),
  ('½', 0.5),
  ('¼', 0.25),
  ('A little', 0.1),
];

/// The chip nearest to [left].
double nearestLeftChoice(double left) => leftChoices
    .map((c) => c.$2)
    .reduce((a, b) => (a - left).abs() <= (b - left).abs() ? a : b);

/// An item's sheet: how much is left, where it is, its date; used up,
/// thrown out, or deleted (added by mistake).
class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.item, required this.today});

  final PantryItem item;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final heading = theme.textTheme.titleSmall;
    void close(_Choice c) => Navigator.pop(context, c);
    final q = item.quantity;
    final nearest = nearestLeftChoice(item.left);
    final until = item.expiresOn;

    return SheetScaffold(
      title: capitalized(item.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              if (q != null) leftText(item.copyWith(left: 1)),
              item.place.inThe,
              keepsText(item, today),
            ].join(' · '),
            style: muted,
          ),
          const SizedBox(height: 16),
          Text('How much is left', style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (label, left) in leftChoices)
                ChoiceChip(
                  label: Text(label),
                  selected: left == nearest,
                  onSelected: (_) => close(_SetLeft(left)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Where', style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in PantryPlace.values)
                ChoiceChip(
                  label: Text(p.label),
                  selected: p == item.place,
                  onSelected: (_) => close(_SetPlace(p)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(
              until == null ? 'No date' : 'Good until ${shortDate(until)}',
            ),
            subtitle: const Text('Change the date'),
            trailing: until == null
                ? null
                : TextButton(
                    onPressed: () => close(const _SetDate(null)),
                    child: const Text('No date'),
                  ),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: (until ?? today).localMidnight,
                firstDate: today.add(-365).localMidnight,
                lastDate: today.add(3650).localMidnight,
              );
              if (picked == null || !context.mounted) return;
              close(_SetDate(Day.of(picked)));
            },
          ),
          const Divider(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_circle_outline),
            title: const Text('Used up'),
            onTap: () => close(const _Gone(PantryGone.used)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline),
            title: const Text('Thrown out'),
            onTap: () => close(const _Gone(PantryGone.thrownOut)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.remove_circle_outline),
            title: const Text('Delete'),
            subtitle: const Text('Added by mistake'),
            onTap: () => close(const _Delete()),
          ),
        ],
      ),
    );
  }
}

/// Chips to show only some places or food groups (D-089). None picked:
/// everything.
class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.filter,
    required this.groups,
    required this.onChanged,
  });

  final PantryFilter filter;
  final List<Aisle> groups;
  final ValueChanged<PantryFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> chips) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final c in chips)
            Padding(padding: const EdgeInsets.only(right: 8), child: c),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row([
            for (final p in PantryPlace.values)
              FilterChip(
                label: Text(p.label),
                selected: filter.places.contains(p),
                onSelected: (on) => onChanged(
                  filter.copyWith(
                    places: on
                        ? {...filter.places, p}
                        : ({...filter.places}..remove(p)),
                  ),
                ),
              ),
          ]),
          if (groups.length > 1)
            row([
              for (final g in groups)
                FilterChip(
                  label: Text(foodGroupLabel(g)),
                  selected: filter.groups.contains(g),
                  onSelected: (on) => onChanged(
                    filter.copyWith(
                      groups: on
                          ? {...filter.groups, g}
                          : ({...filter.groups}..remove(g)),
                    ),
                  ),
                ),
            ]),
        ],
      ),
    );
  }
}

/// Nothing at home is what the chips and the search ask for.
class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        children: [
          Text('Nothing like that at home', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextButton(onPressed: onClear, child: const Text('Show everything')),
        ],
      ),
    );
  }
}
