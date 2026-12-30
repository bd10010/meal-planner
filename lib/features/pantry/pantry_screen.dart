import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/pantry/pantry_choice.dart';
import '../../domain/pantry/pantry_groups.dart';
import '../../domain/shopping/aisles.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../plan/shared/shared_format.dart';
import '../plan/shared/shared_providers.dart';
import '../shopping/shopping_tab_bar.dart';
import 'pantry_format.dart';
import 'pantry_providers.dart';
import 'shared_pantry.dart';

/// Shopping → Pantry (2a, D-065, D-321): what's at home, "Use soon" first, then by
/// place. Swipe right when it's used up, left when it's thrown out; a tap
/// opens its sheet. The "+" is `PantryFab`, in `HomeShell` (L-018).
///
/// At the top, as the Library: a search, and "Where ▾" and "Food group ▾"
/// chips that each open a sheet (D-089). The same food bought twice is one row;
/// a swipe takes the one to use first, a tap lists each.
///
/// It shows one pantry at a time: My pantry, or a shared one, picked with
/// the title once there is one (5c-3, `shared_pantry.dart`).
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
    // Another pantry: a search in the last one isn't meant for it.
    ref.listen(shownPantryProvider.select((p) => p?.id), (_, _) {
      if (!_filter.isEmpty || _search.text.isNotEmpty) _clearFilters();
    });
    final pantry = ref.watch(shownPantryProvider);
    final items = ref.watch(shownPantryItemsProvider);
    final all = [
      for (final i in items ?? <PantryItem>[])
        if (!_dismissed.contains(i.id)) i,
    ];
    final shown = [
      for (final i in all)
        if (_filter.matches(i)) i,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const PantryTitle(),
        actions: const [PantryMenu()],
        bottom: const ShoppingTabBar(),
      ),
      body: items == null
          ? const SizedBox.shrink()
          : all.isEmpty
          ? Column(
              children: [
                if (pantry != null) PantryStrip(pantry: pantry),
                const _Empty(),
              ],
            )
          // As the Library (D-089): the search, one row of chips that
          // open a sheet each, and a line with the count while filtering.
          : Column(
              children: [
                if (pantry != null) PantryStrip(pantry: pantry),
                _SearchField(
                  controller: _search,
                  onChanged: (t) =>
                      setState(() => _filter = _filter.copyWith(text: t)),
                  onClear: () {
                    _search.clear();
                    setState(() => _filter = _filter.copyWith(text: ''));
                  },
                ),
                _FilterChips(
                  filter: _filter,
                  groups: foodGroupsIn(all),
                  current: () => _filter,
                  onChanged: (f) => setState(() => _filter = f),
                ),
                if (!_filter.isEmpty)
                  _ResultsLine(count: shown.length, onClear: _clearFilters),
                Expanded(
                  child: shown.isEmpty
                      ? _NoMatch(onClear: _clearFilters)
                      : _refreshable(
                          pantry != null,
                          ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            // Room at the bottom for the "+".
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                            children: [
                              for (final (title, list) in pantrySections(
                                shown,
                                today,
                              ))
                                _Section(
                                  key: ValueKey(title),
                                  title: title,
                                  children: [
                                    for (final same in sameFoodTogether(list))
                                      _ItemRow(
                                        key: ValueKey(same.first.id),
                                        items: same,
                                        today: today,
                                        onGone: (reason) =>
                                            _gone(same.first, reason),
                                        onTap: () => same.length == 1
                                            ? _open(same.single, today)
                                            : _openSame(same, today),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  /// A shared pantry's list, pulled down to sync now.
  Widget _refreshable(bool shared, Widget list) => shared
      ? RefreshIndicator(
          onRefresh: () async => ref.read(syncServiceProvider)?.syncNow(),
          child: list,
        )
      : list;

  void _clearFilters() {
    _search.clear();
    setState(() => _filter = const PantryFilter());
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

  /// "Sam" for food someone else put in a shared pantry.
  String? _addedBy(PantryItem item) {
    final by = item.addedBy;
    if (by == null || by == ref.read(meIdProvider)) return null;
    final name = ref.read(profileNamesProvider).value?[by] ?? '';
    return name.isEmpty ? null : firstName(name);
  }

  /// The pantries [item] could move to, by name.
  List<(PantryChoice, String)> _otherPantries(PantryItem item) => [
    for (final (c, name) in [
      (PantryChoice.mine, myPantryName),
      for (final p in ref.read(sharedPantriesProvider).value ?? const [])
        (PantryChoice.shared(p.id), p.name),
    ])
      if (c.sharedId != item.pantryId) (c, name),
  ];

  /// Moves [item] to another pantry (asking which when there are more),
  /// with Undo.
  Future<void> _move(PantryItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(pantryRepositoryProvider);
    final others = _otherPantries(item);
    final to = others.length == 1
        ? others.single
        : await showAppSheet<(PantryChoice, String)>(
            context,
            scrollControlled: true,
            builder: (context) => SheetScaffold(
              title: 'Move ${item.name} to',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final o in others)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        o.$1.isMine
                            ? Icons.kitchen_outlined
                            : Icons.group_outlined,
                      ),
                      title: Text(o.$2),
                      onTap: () => Navigator.pop(context, o),
                    ),
                ],
              ),
            ),
          );
    if (to == null) return;
    final moved = await repo.move([item.id], to.$1.sharedId);
    showSnackOn(
      messenger,
      'Moved ${capitalized(item.name)} to ${to.$2}',
      actionLabel: 'Undo',
      onAction: () => repo.undoMove(moved),
    );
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
      builder: (_) => _ItemSheet(
        item: item,
        today: today,
        addedBy: _addedBy(item),
        others: _otherPantries(item),
      ),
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
      case _Move():
        await _move(item);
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

class _Move extends _Choice {
  const _Move();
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
  const _ItemSheet({
    required this.item,
    required this.today,
    this.addedBy,
    this.others = const [],
  });

  final PantryItem item;
  final Day today;

  /// Who put it in a shared pantry, if it wasn't you.
  final String? addedBy;

  /// The pantries it could move to.
  final List<(PantryChoice, String)> others;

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
              if (addedBy case final name?) 'added by $name',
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
          if (others.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.drive_file_move_outlined),
              title: Text(
                others.length == 1
                    ? 'Move to ${others.single.$2}'
                    : 'Move to another pantry',
              ),
              onTap: () => close(const _Move()),
            ),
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

/// The search box, as the Library's (D-089).
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search the pantry',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                ),
          filled: true,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// "Where ▾" and "Food group ▾", each opening a sheet to pick from (D-089),
/// as the Library's Cuisine and Method chips.
class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.filter,
    required this.groups,
    required this.current,
    required this.onChanged,
  });

  final PantryFilter filter;
  final List<Aisle> groups;

  /// The filter as it is now, read again after each tap in a sheet.
  final PantryFilter Function() current;
  final ValueChanged<PantryFilter> onChanged;

  /// "Where", "Fridge" (one picked), "Where · 2".
  static String _label(String name, List<String> picked) =>
      switch (picked.length) {
        0 => name,
        1 => picked.single,
        final n => '$name · $n',
      };

  @override
  Widget build(BuildContext context) {
    final places = [
      for (final p in PantryPlace.values)
        if (filter.places.contains(p)) p.label,
    ];
    final picked = [
      for (final g in Aisle.values)
        if (filter.groups.contains(g)) foodGroupLabel(g),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          _MenuChip(
            label: _label('Where', places),
            selected: places.isNotEmpty,
            onTap: () => _pick<PantryPlace>(
              context,
              title: 'Where',
              options: PantryPlace.values,
              labelOf: (p) => p.label,
              isPicked: (p) => current().places.contains(p),
              toggle: (p) {
                final now = {...current().places};
                if (!now.remove(p)) now.add(p);
                onChanged(current().copyWith(places: now));
              },
            ),
          ),
          const SizedBox(width: 8),
          _MenuChip(
            label: _label('Food group', picked),
            selected: picked.isNotEmpty,
            onTap: () => _pick<Aisle>(
              context,
              title: 'Food group',
              options: groups,
              labelOf: foodGroupLabel,
              isPicked: (g) => current().groups.contains(g),
              toggle: (g) {
                final now = {...current().groups};
                if (!now.remove(g)) now.add(g);
                onChanged(current().copyWith(groups: now));
              },
            ),
          ),
        ],
      ),
    );
  }

  /// A sheet of chips; each tap shows or hides at once, behind the sheet.
  static Future<void> _pick<T>(
    BuildContext context, {
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required bool Function(T) isPicked,
    required void Function(T) toggle,
  }) => showAppSheet<void>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SheetScaffold(
        title: title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in options)
                  FilterChip(
                    label: Text(labelOf(o)),
                    selected: isPicked(o),
                    onSelected: (_) {
                      toggle(o);
                      setSheet(() {});
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A filter chip that opens a sheet ("Where ▾"), as the Library's.
class _MenuChip extends StatelessWidget {
  const _MenuChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Text(label), const Icon(Icons.arrow_drop_down, size: 18)],
      ),
      showCheckmark: false,
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

/// "3 items · Clear filters" while anything is filtered, under the chips
/// so they never move under a finger (as the Library's).
class _ResultsLine extends StatelessWidget {
  const _ResultsLine({required this.count, required this.onClear});

  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              count == 1 ? '1 item' : '$count items',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onClear, child: const Text('Clear filters')),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'Nothing like that at home',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }
}
