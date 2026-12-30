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

/// The ⓘ next to "Added foods".
const _addedInfo =
    'Foods you added, and the simple ones the app starts with, like a banana '
    'or yogurt.\n'
    'Tap one to change it. Swipe left to delete it.';

/// More → Foods → Ingredients (D-104, D-375): the foods added, with their label's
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeading(
                'Added foods',
                first: true,
                info: _addedInfo,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.playlist_add),
                label: const Text('Add simple foods'),
                onPressed: () => _addSimpleFoods(context, ref),
              ),
            ],
          ),
        ),
      if (mine != null && mine.isNotEmpty) ...[
        () => const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SectionHeading('Added foods', first: true, info: _addedInfo),
        ),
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
            'Built-in foods, per 100 g',
            info:
                'Recipes, plans and the shopping list already use these. The '
                'numbers are from the USDA.\n'
                'Tap one to make your own copy to change. The app then uses '
                'yours.',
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

/// "1 cup = 140 g · 1 piece = 227 g · ≈ $0.91 per 100 g"; null with neither. A
/// price from receipts says whose (D-410): "… from your receipts".
String? tableFoodMeasures(Food f, {PriceSource? source}) {
  String g(double v) => '${v.round()}\u00a0g';
  final cents = (f.centsPerKg / 10).round();
  final parts = [
    if (f.gramsPerCup case final c?) '1 cup = ${g(c)}',
    if (f.gramsEach case final e?) '1 piece = ${g(e)}',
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

String _simpleFoods(int n) => n == 1 ? '1 simple food' : '$n simple foods';

/// Adds the simple foods the app has ready (D-130): the ones not there.
Future<void> _addSimpleFoods(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(ownFoodRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final added = await addStarterItems(repo);
  showSnackOn(
    messenger,
    added == 0
        ? 'The simple foods are all here already'
        : 'Added ${_simpleFoods(added)}',
  );
}

Future<void> _removeSimpleFoods(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(ownFoodRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final ids = await removeStarterItems(repo);
  showSnackOn(
    messenger,
    ids.isEmpty
        ? 'There are no simple foods to remove'
        : 'Removed ${_simpleFoods(ids.length)}',
    actionLabel: ids.isEmpty ? null : 'Undo',
    onAction: () => repo.restoreAll(ids),
  );
}

/// The app bar's ⋮ menu: add or remove the simple foods (D-130, D-405).
class _OwnFoodsMenu extends ConsumerWidget {
  const _OwnFoodsMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ReadyFoodsMenu(
    add: 'Add simple foods',
    examples: 'Fruit, nuts, chips, breads, drinks',
    onAdd: () => _addSimpleFoods(context, ref),
    remove: 'Remove simple foods',
    onRemove: () => _removeSimpleFoods(context, ref),
  );
}
