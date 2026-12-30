import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/seed/starter_items.dart';
import '../../domain/nutrition/food.dart';
import '../../domain/nutrition/food_list.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/receipt_prices.dart';
import '../common/money.dart';
import '../common/settings_parts.dart';
import '../common/snack.dart';
import 'foods_tab_bar.dart';
import 'own_food_sheet.dart';

/// More → Foods → My foods (D-104, D-375): the owner's own foods with their label's
/// numbers (tap to change, swipe to delete with Undo, + to add), then the
/// app's own foods in their groups, to look up or copy (D-250). One
/// search goes through both.
class OwnFoodsScreen extends ConsumerStatefulWidget {
  const OwnFoodsScreen({super.key});

  @override
  ConsumerState<OwnFoodsScreen> createState() => _OwnFoodsScreenState();
}

class _OwnFoodsScreenState extends ConsumerState<OwnFoodsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final q = _search.text.trim();
    final words = searchWords(q);
    // Restaurant and store food has its own tab (D-180, D-375).
    final all = ref
        .watch(ownFoodsProvider)
        .value
        ?.where((f) => f.bought == null)
        .toList();
    final mine = all
        ?.where((f) => words.isEmpty || nameMatches(f.name, words))
        .toList();
    final groups = searchTableFoods(q);

    // Always in sight, above the list: 600-odd foods to scroll.
    final search = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextField(
        key: const Key('own-foods-search'),
        controller: _search,
        onChanged: (_) => _searched(),
        decoration: InputDecoration(
          hintText: 'Search foods',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: q.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _search.clear();
                    _searched();
                  },
                ),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );

    // The list's rows, built as they scroll into view.
    final rows = <Widget Function()>[
      if (all != null && all.isEmpty && q.isEmpty)
        () => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Foods you add with their nutrition show here, above the '
            'app’s own. Add one with +, or from a recipe’s “Add '
            'ingredient”. The ⋮ menu adds common single items: fruit, '
            'nuts, canned goods, chips and breads.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
      if (mine != null && mine.isNotEmpty) ...[
        () => _groupHeading(context, 'Yours'),
        for (final f in mine) () => _OwnFoodTile(food: f),
      ],
      if (q.isNotEmpty && (mine?.isEmpty ?? true) && groups.isEmpty)
        () => Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Nothing matches “$q”. Add it with +.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
      if (groups.isNotEmpty)
        () => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: SectionHeading(
            'Built into the app',
            info:
                'Numbers from the USDA, for 100 g. Recipes, plans and '
                'the shopping list use them without you typing anything. '
                'Tap one to make your own copy to change: yours is used '
                'in its place.',
          ),
        ),
      if (groups.isNotEmpty)
        () => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            'Nutrition for 100 g of each.',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
      for (final g in groups) ...[
        () => _groupHeading(context, g.name),
        for (final hit in g.foods)
          () => _TableFoodTile(hit: hit, onCopied: _showCopy),
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Foods'),
        actions: const [_OwnFoodsMenu()],
        bottom: const FoodsTabBar(),
      ),
      floatingActionButton: FloatingActionButton(
        // Both tabs' buttons are there while one fades into the other.
        heroTag: null,
        tooltip: 'Add an ingredient',
        onPressed: () => showOwnFoodSheet(context),
        child: const Icon(Icons.add),
      ),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                search,
                Expanded(
                  child: ListView.builder(
                    key: const Key('own-foods-list'),
                    controller: _scroll,
                    // Clear of the + button and the phone's buttons.
                    padding: EdgeInsets.only(
                      bottom: 88 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: rows.length,
                    itemBuilder: (_, i) => rows[i](),
                  ),
                ),
              ],
            ),
    );
  }

  /// What's found shows from its top.
  void _searched() {
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// After a copy is saved: the whole list from the top, where it is.
  void _showCopy() {
    _search.clear();
    _searched();
  }

  static Widget _groupHeading(BuildContext context, String name) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Text(
        name,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// "120 kcal · 22.5 g protein · 2.6 g fat · 0 g carbs": for 100 g, as the
/// list says once above them (on one line at the phone's width).
String tableFoodSummary(Food f) {
  String n(double v) {
    final r = double.parse(v.toStringAsFixed(1));
    return r == r.roundToDouble() ? '${r.round()}' : '$r';
  }

  return '${n(f.kcal)}\u00a0kcal · ${n(f.protein)}\u00a0g protein · '
      '${n(f.fat)}\u00a0g fat · ${n(f.carbs)}\u00a0g carbs';
}

/// "1 cup = 140 g · 1 = 227 g · ≈ $0.91 per 100 g"; null with neither. A
/// price from receipts says whose (D-410): "… from your receipts".
String? tableFoodMeasures(Food f, {PriceSource? source}) {
  String g(double v) => '${v.round()}\u00a0g';
  final cents = (f.centsPerKg / 10).round();
  final parts = [
    if (f.gramsPerCup case final c?) '1 cup = ${g(c)}',
    if (f.gramsEach case final e?) '1 = ${g(e)}',
    if (f.priced && cents > 0)
      '≈\u00a0${formatCents(cents)} per 100\u00a0g${switch (source) {
        PriceSource.yours => ' from your receipts',
        PriceSource.others => ' from people’s receipts',
        null => '',
      }}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// One of the app's foods (D-250): tap to make the owner's own copy.
class _TableFoodTile extends ConsumerWidget {
  const _TableFoodTile({required this.hit, required this.onCopied});

  final TableFoodHit hit;

  /// Called once the copy is saved.
  final VoidCallback onCopied;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final price = ref.watch(pricesNowProvider).value?[hit.food.id];
    final f = price == null ? hit.food : hit.food.withPrice(price.centsPerKg);
    return ListTile(
      title: Text(foodName(f.id)),
      subtitle: Text(
        [
          if (hit.via case final via?) 'Also for “$via”',
          tableFoodSummary(f),
          ?tableFoodMeasures(f, source: price?.source),
        ].join('\n'),
      ),
      onTap: () async {
        if (await showOwnFoodSheet(context, copyOf: f) != null) onCopied();
      },
    );
  }
}

class _OwnFoodTile extends ConsumerWidget {
  const _OwnFoodTile({required this.food});

  final OwnFood food;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey(food.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) async {
        final repo = ref.read(ownFoodRepositoryProvider);
        final messenger = ScaffoldMessenger.of(context);
        await repo.delete(food.id);
        showSnackOn(
          messenger,
          'Deleted ${food.name}',
          actionLabel: 'Undo',
          onAction: () => repo.restore(food.id),
        );
      },
      child: ListTile(
        title: Text(food.name),
        subtitle: Text(
          [ownFoodSummary(food), ?ownFoodMealsText(food)].join('\n'),
        ),
        onTap: () => showOwnFoodSheet(context, food: food),
      ),
    );
  }
}

enum _MenuAction { addStarters, removeStarters }

String _items(int n) => n == 1 ? 'item' : 'items';

/// The app bar's ⋮ menu: add or remove the common single items (D-130).
class _OwnFoodsMenu extends ConsumerWidget {
  const _OwnFoodsMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<_MenuAction>(
      onSelected: (action) async {
        final repo = ref.read(ownFoodRepositoryProvider);
        final messenger = ScaffoldMessenger.of(context);
        switch (action) {
          case _MenuAction.addStarters:
            final added = await addStarterItems(repo);
            showSnackOn(
              messenger,
              added == 0
                  ? 'The common single items are all here already'
                  : 'Added $added common single ${_items(added)}',
            );
          case _MenuAction.removeStarters:
            final ids = await removeStarterItems(repo);
            showSnackOn(
              messenger,
              ids.isEmpty
                  ? 'There are no common single items to remove'
                  : 'Removed ${ids.length} common single ${_items(ids.length)}',
              actionLabel: ids.isEmpty ? null : 'Undo',
              onAction: () => repo.restoreAll(ids),
            );
        }
      },
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: _MenuAction.addStarters,
          child: Text('Add common single items'),
        ),
        PopupMenuItem(
          value: _MenuAction.removeStarters,
          child: Text('Remove common single items'),
        ),
      ],
    );
  }
}
