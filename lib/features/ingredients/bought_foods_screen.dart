import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/seed/starter_bought.dart';
import '../../domain/nutrition/own_food.dart';
import '../common/money.dart';
import '../common/settings_parts.dart';
import '../common/snack.dart';
import 'foods_tab_bar.dart';
import 'own_food_sheet.dart';

/// "300 kcal · 15 g protein · 13 g fat · 32 g carbs · $2.79": one
/// serving of restaurant or store food (D-180).
String boughtSummary(OwnFood f) {
  return [
    ...ownNumberParts(f),
    if (f.isRestaurant ? f.servingCents : f.priceCents case final c?)
      formatCents(c),
    // The dot stays with what's before it, so a line never starts with one.
  ].join('\u00a0· ');
}

/// The heading a bought food is listed under: its place, else "Grocery
/// store" or "Other restaurants".
String boughtPlace(OwnFood f) => f.place.trim().isNotEmpty
    ? f.place.trim()
    : f.isRestaurant
    ? 'Other restaurants'
    : 'Grocery store';

/// More → Foods → Takeout & ready-made (D-180, D-375): food bought ready to eat, by
/// place, with its numbers per serving; a search, tap to change, swipe to
/// delete (with Undo), + to add.
class BoughtFoodsScreen extends ConsumerStatefulWidget {
  const BoughtFoodsScreen({super.key});

  @override
  ConsumerState<BoughtFoodsScreen> createState() => _BoughtFoodsScreenState();
}

class _BoughtFoodsScreenState extends ConsumerState<BoughtFoodsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final q = _search.text.trim().toLowerCase();
    final all = ref
        .watch(ownFoodsProvider)
        .value
        ?.where((f) => f.bought != null)
        .toList();
    final foods = [
      for (final f in all ?? const <OwnFood>[])
        if (boughtMatches(f, q)) f,
    ];
    // Restaurants by place, then the store food.
    final groups = <String, List<OwnFood>>{};
    foods.sort((a, b) {
      if (a.isRestaurant != b.isRestaurant) return a.isRestaurant ? -1 : 1;
      final p = boughtPlace(
        a,
      ).toLowerCase().compareTo(boughtPlace(b).toLowerCase());
      return p != 0 ? p : compareNames(a.name, b.name);
    });
    for (final f in foods) {
      groups.putIfAbsent(boughtPlace(f), () => []).add(f);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Foods'),
        actions: const [_BoughtMenu()],
        bottom: const FoodsTabBar(),
      ),
      floatingActionButton: FloatingActionButton(
        // As Ingredients' button.
        heroTag: null,
        tooltip: 'Add takeout or ready-made food',
        onPressed: () => showOwnFoodSheet(
          context,
          bought: BoughtFrom.restaurant,
          place: q.isEmpty ? '' : _exactPlace(all ?? const [], q),
        ),
        child: const Icon(Icons.add),
      ),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : all.isEmpty
          ? SingleChildScrollView(
              child: EmptyPage(
                icon: Icons.takeout_dining_outlined,
                title: 'No takeout or ready-made food yet',
                text:
                    'Add what you buy with +, and logging it is one tap. Or '
                    'start with popular fast food and frozen meals.',
                actions: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Add popular foods'),
                    onPressed: () => _addPopular(context, ref),
                  ),
                ],
              ),
            )
          : ListView(
              // Clear of the + button and the phone's buttons.
              padding: EdgeInsets.only(
                bottom: 88 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: TextField(
                    key: const Key('bought-search'),
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search food or places',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() => _search.clear()),
                            ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                if (foods.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Nothing matches “${_search.text.trim()}”.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                  ),
                for (final MapEntry(key: place, value: list)
                    in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      place,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  for (final f in list) _BoughtTile(food: f),
                ],
              ],
            ),
    );
  }

  /// The saved place whose name is [q] (any case), for a new food added
  /// while searching it; else ''.
  static String _exactPlace(List<OwnFood> foods, String q) =>
      foods
          .map((f) => f.place.trim())
          .where((p) => p.toLowerCase() == q)
          .firstOrNull ??
      '';
}

class _BoughtTile extends ConsumerWidget {
  const _BoughtTile({required this.food});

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
          'Deleted ${food.itemTitle}',
          actionLabel: 'Undo',
          onAction: () => repo.restore(food.id),
        );
      },
      child: ListTile(
        title: Text(food.name),
        subtitle: Text(
          [
            '${food.per.text}:\u00a0${boughtSummary(food)}',
            ?ownFoodMealsText(food),
          ].join('\n'),
        ),
        onTap: () => showOwnFoodSheet(context, food: food),
      ),
    );
  }
}

String _popularFoods(int n) => n == 1 ? '1 popular food' : '$n popular foods';

/// Adds the fast food and ready meals the app has ready (D-180).
Future<void> _addPopular(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(ownFoodRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final added = await addStarterBought(repo);
  showSnackOn(
    messenger,
    added == 0
        ? 'The popular foods are all here already'
        : 'Added ${_popularFoods(added)}',
  );
}

Future<void> _removePopular(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(ownFoodRepositoryProvider);
  final messenger = ScaffoldMessenger.of(context);
  final ids = await removeStarterBought(repo);
  showSnackOn(
    messenger,
    ids.isEmpty
        ? 'There are no popular foods to remove'
        : 'Removed ${_popularFoods(ids.length)}',
    actionLabel: ids.isEmpty ? null : 'Undo',
    onAction: () => repo.restoreAll(ids),
  );
}

/// The app bar's ⋮ menu: add or remove the popular foods (D-180, D-405),
/// as Ingredients' simple foods (D-130).
class _BoughtMenu extends ConsumerWidget {
  const _BoughtMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ReadyFoodsMenu(
    add: 'Add popular foods',
    examples: 'McDonald’s, Chipotle, frozen pizza',
    onAdd: () => _addPopular(context, ref),
    remove: 'Remove popular foods',
    onRemove: () => _removePopular(context, ref),
  );
}

/// [text] for matching a search: lower case, no apostrophes ("mcdonalds"
/// finds McDonald's).
String _plain(String text) =>
    text.toLowerCase().replaceAll(RegExp("['’`]"), '').trim();

/// Whether [f] is found by the search [query] (D-180): by its name, its
/// place, or both ("mcdonalds cheese").
bool boughtMatches(OwnFood f, String query) {
  final q = _plain(query);
  if (q.isEmpty) return true;
  final hay = _plain('${boughtPlace(f)} ${f.name}');
  return q.split(RegExp(r'\s+')).every(hay.contains);
}

/// The places [items] are listed under, restaurants first, each once.
List<String> boughtPlaces(Iterable<BoughtItem> items) {
  final sorted = [...items]
    ..sort((a, b) {
      if (a.food.isRestaurant != b.food.isRestaurant) {
        return a.food.isRestaurant ? -1 : 1;
      }
      return boughtPlace(
        a.food,
      ).toLowerCase().compareTo(boughtPlace(b.food).toLowerCase());
    });
  return {for (final i in sorted) boughtPlace(i.food)}.toList();
}
