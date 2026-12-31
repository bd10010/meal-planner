import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/looks.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/usual_serving.dart';
import '../common/recipe_photo.dart';
import '../ingredients/bought_foods_screen.dart';
import '../ingredients/own_food_sheet.dart';
import '../common/sheets.dart';
import 'plan_providers.dart';

/// A dish the picker put in a meal: the planned meal's id and its name.
/// [madeFoodId]: the simple food saved for it, when it's one of the app's
/// foods added for the first time (D-445); it goes when the dish is taken
/// back.
typedef AddedDish = ({
  String mealId,
  String recipeId,
  String title,
  String? madeFoodId,
});

/// Adds dishes to [day]'s [slot] (D-121): recipes and single items, as
/// many as wanted; a search also finds the app's own foods, and a food
/// that's nowhere can be typed in (D-445). Each tap adds one at once (a second tap takes it out
/// again), so closing the sheet any way keeps them. With [sidesFirst]
/// (the meal has a dish already) the Library's sides come first. Returns
/// what was added, in order.
Future<List<AddedDish>> pickDishes(
  BuildContext context, {
  required PlanRepository repo,
  required Day day,
  required MealSlot slot,
  required String title,
  bool sidesFirst = false,
}) async {
  final added = <AddedDish>[];
  await showAppSheet<void>(
    context,
    scrollControlled: true,
    builder: (ctx) => _DishPickerSheet(
      repo: repo,
      day: day,
      slot: slot,
      title: title,
      sidesFirst: sidesFirst,
      added: added,
    ),
  );
  return added;
}

class _DishPickerSheet extends ConsumerStatefulWidget {
  const _DishPickerSheet({
    required this.repo,
    required this.day,
    required this.slot,
    required this.title,
    required this.sidesFirst,
    required this.added,
  });

  final PlanRepository repo;
  final Day day;
  final MealSlot slot;
  final String title;
  final bool sidesFirst;

  /// Filled in as dishes are added and taken out; read after the sheet
  /// closes.
  final List<AddedDish> added;

  @override
  ConsumerState<_DishPickerSheet> createState() => _DishPickerSheetState();
}

class _DishPickerSheetState extends ConsumerState<_DishPickerSheet> {
  final _search = TextEditingController();

  /// Recipes being added or taken out: a second tap waits for the first.
  final _busy = <String>{};
  late final Future<int> _people = widget.repo.startingSettings().then(
    (s) => s.people,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AddedDish? _addedOf(String recipeId) {
    for (final a in widget.added) {
      if (a.recipeId == recipeId) return a;
    }
    return null;
  }

  /// The app's foods added here (D-445): their recipes by name. Their rows
  /// stay where they were tapped, though they're simple foods by now.
  final _builtIn = <String, String>{};

  /// Every food of the app's a search found is listed, not only the best.
  bool _allBuiltIn = false;

  Future<void> _once(String key, Future<void> Function() change) async {
    if (!_busy.add(key)) return;
    try {
      await change();
    } finally {
      _busy.remove(key);
      if (mounted) setState(() {});
    }
  }

  Future<void> _put(String recipeId, String title, {String? madeFoodId}) async {
    final people = await _people;
    final mealId = await widget.repo.addMeal(
      day: widget.day,
      slot: widget.slot,
      recipeId: recipeId,
      servings: people,
      people: people,
    );
    widget.added.add((
      mealId: mealId,
      recipeId: recipeId,
      title: title,
      madeFoodId: madeFoodId,
    ));
  }

  Future<void> _takeOut(AddedDish dish) async {
    final foods = ref.read(ownFoodRepositoryProvider);
    await widget.repo.deleteMeal(dish.mealId);
    widget.added.remove(dish);
    if (dish.madeFoodId case final id?) await foods.delete(id);
  }

  Future<void> _toggle(String recipeId, String title) =>
      _once(recipeId, () async {
        final had = _addedOf(recipeId);
        if (had != null) {
          await _takeOut(had);
          _builtIn.removeWhere((_, id) => id == recipeId);
        } else {
          await _put(recipeId, title);
        }
      });

  /// One of the app's foods: a tap saves it as a simple food and adds it.
  Future<void> _toggleBuiltIn(BuiltInHit hit) => _once(hit.name, () async {
    if (_builtIn[hit.name] case final recipeId?) {
      if (_addedOf(recipeId) case final had?) await _takeOut(had);
      _builtIn.remove(hit.name);
      return;
    }
    final item = await ref
        .read(ownFoodRepositoryProvider)
        .addBuiltIn(hit.food, name: hit.name);
    await _put(item.recipeId, hit.name, madeFoodId: item.madeFoodId);
    _builtIn[hit.name] = item.recipeId;
  });

  /// A food that's nowhere: its page opens with the name typed, and once
  /// saved it's added.
  Future<void> _newFood(String name) => _once('new food', () async {
    final foods = ref.read(ownFoodRepositoryProvider);
    final id = await showOwnFoodSheet(context, name: name);
    if (id == null) return;
    final item = await foods.sideItemOf(id);
    if (item == null) return;
    await _put(item.id, item.title);
    if (mounted) _search.clear();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final query = _search.text.trim();
    final cards = ref.watch(recipeSearchProvider(query)).value;
    final choices = ref.watch(sideChoicesProvider).value;
    final lower = query.toLowerCase();
    // Restaurant and store food (D-180): its places as chips while
    // nothing is typed; the foods a search finds.
    final bought = ref.watch(boughtItemsProvider).value ?? const [];
    final boughtIds = {for (final b in bought) b.recipeId};
    final boughtFound = [
      if (query.isNotEmpty)
        for (final b in bought)
          if (boughtMatches(b.food, query)) b,
    ];
    final places = query.isEmpty ? boughtPlaces(bought) : const <String>[];
    // Every simple food, drinks too (D-445).
    final own = [
      for (final MapEntry(key: id, value: food)
          in (ref.watch(itemFoodsProvider).value ?? const <String, OwnFood>{})
              .entries)
        if (!boughtIds.contains(id) && food.bought == null)
          (id: id, food: food),
    ]..sort((a, b) => compareNames(a.food.name, b.food.name));
    // The app's own foods the search finds, but those that are simple foods
    // already. One added here stays in its place.
    final here = {for (final name in _builtIn.keys) sameNameKey(name)};
    final builtIn = findBuiltIn(
      query,
      have: {
        for (final i in own)
          if (!here.contains(sameNameKey(i.food.name)))
            sameNameKey(i.food.name),
      },
    );
    final inPlace = {for (final h in builtIn) ?_builtIn[h.name]};
    final items = [
      for (final i in own)
        if (!inPlace.contains(i.id) &&
            (i.food.name.toLowerCase().contains(lower) ||
                foodNameFound(i.food.name, query)))
          i,
    ];
    final builtInShown = _allBuiltIn || builtIn.length <= _fewBuiltIn + 1
        ? builtIn
        : builtIn.take(_fewBuiltIn).toList();
    final sideIds = {for (final s in choices?.recipes ?? const []) s.id};
    final showSides = widget.sidesFirst && query.isEmpty;
    final sides = [
      if (showSides)
        for (final c in cards ?? const <RecipeCard>[])
          if (sideIds.contains(c.id)) c,
    ];
    final media = MediaQuery.of(context);

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(color: muted),
      ),
    );

    Widget mark(String id) {
      final on = _addedOf(id) != null;
      return Icon(
        on ? Icons.check_circle : Icons.add_circle_outline,
        color: on ? theme.colorScheme.primary : muted,
      );
    }

    Widget recipeRow(RecipeCard c) => ListTile(
      key: ValueKey('dish-${c.id}'),
      leading: SizedBox.square(
        dimension: 40,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: RecipePhoto(
            path: c.coverPhoto,
            title: c.title,
            colorKey: c.cuisine,
          ),
        ),
      ),
      title: Text(c.title),
      subtitle: c.totalMinutes == null
          ? null
          : Text(formatMinutes(c.totalMinutes!)),
      trailing: mark(c.id),
      selected: _addedOf(c.id) != null,
      onTap: () => _toggle(c.id, c.title),
    );

    Icon foodIcon({required bool drink}) =>
        Icon(drink ? Icons.local_drink_outlined : Icons.egg_outlined);

    Widget itemRow(({String id, OwnFood food}) i) => ListTile(
      key: ValueKey('dish-${i.id}'),
      leading: SizedBox.square(
        dimension: 40,
        child: foodIcon(drink: i.food.isDrink),
      ),
      title: Text(i.food.itemTitle),
      subtitle: Text(_serving(i.food)),
      trailing: mark(i.id),
      selected: _addedOf(i.id) != null,
      onTap: () => _toggle(i.id, i.food.itemTitle),
    );

    Widget builtInRow(BuiltInHit h) {
      final food = simpleFoodOf(h.food, name: h.name);
      final id = _builtIn[h.name] ?? '';
      return ListTile(
        key: ValueKey('food-${h.name}'),
        leading: SizedBox.square(
          dimension: 40,
          child: foodIcon(drink: food.isDrink),
        ),
        title: Text(h.name),
        subtitle: Text(_serving(food)),
        trailing: mark(id),
        selected: _addedOf(id) != null,
        onTap: () => _toggleBuiltIn(h),
      );
    }

    Widget boughtRow(BoughtItem b) => ListTile(
      key: ValueKey('dish-${b.recipeId}'),
      leading: const SizedBox.square(
        dimension: 40,
        child: Icon(Icons.storefront_outlined),
      ),
      title: Text(b.food.name),
      subtitle: Text(
        '${boughtPlace(b.food)} · ${b.food.kcal == null ? 'no calories yet' : kcalText(b.food.kcal!)}',
      ),
      trailing: mark(b.recipeId),
      selected: _addedOf(b.recipeId) != null,
      onTap: () => _toggle(b.recipeId, b.food.itemTitle),
    );

    final rows = <Widget>[
      if (sides.isNotEmpty) ...[
        heading('Sides'),
        for (final c in sides) recipeRow(c),
      ],
      if (places.isNotEmpty) ...[
        heading('Takeout & ready-made'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in places)
                ActionChip(
                  avatar: const Icon(Icons.storefront_outlined, size: 18),
                  label: Text(p),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    _search.text = p;
                    _search.selection = TextSelection.collapsed(
                      offset: p.length,
                    );
                  }),
                ),
            ],
          ),
        ),
      ],
      if (boughtFound.isNotEmpty) ...[
        heading('Takeout & ready-made'),
        for (final b in boughtFound) boughtRow(b),
      ],
      if (items.isNotEmpty) ...[
        heading('Simple foods'),
        for (final i in items) itemRow(i),
      ],
      if (builtIn.isNotEmpty) ...[
        heading(items.isEmpty ? 'Foods' : 'More foods'),
        for (final h in builtInShown) builtInRow(h),
        if (builtInShown.length < builtIn.length)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton(
                onPressed: () => setState(() => _allBuiltIn = true),
                child: Text(
                  'Show ${builtIn.length - builtInShown.length} more',
                ),
              ),
            ),
          ),
      ],
      if (cards != null && cards.isNotEmpty) ...[
        heading(sides.isEmpty && places.isEmpty ? 'Recipes' : 'All recipes'),
        for (final c in cards) recipeRow(c),
      ],
      if (query.isNotEmpty)
        ListTile(
          key: const Key('dish-new-food'),
          leading: const SizedBox.square(dimension: 40, child: Icon(Icons.add)),
          title: Text('Add “$query” as a new food'),
          subtitle: const Text('If it isn’t in the list'),
          onTap: () => _newFood(query),
        ),
    ];

    return Padding(
      // Above the keyboard while searching.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Tap everything this meal has.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() => _allBuiltIn = false),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search any food, recipe or place',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                ).borderless,
              ),
            ),
            Expanded(
              child: cards == null
                  ? const SizedBox.shrink()
                  : rows.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No recipes yet. Search for any food above.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                    )
                  : ListView(children: rows),
            ),
          ],
        ),
      ),
    );
  }
}

/// How many of the app's foods a search lists at first, so the recipes it
/// finds aren't far down.
const _fewBuiltIn = 4;

/// "1 tbsp (14 g) · 100 kcal".
String _serving(OwnFood f) =>
    '${f.per.text} · ${f.kcal == null ? 'no calories yet' : kcalText(f.kcal!)}';

/// "Added Granola bar to today's breakfast", "… Granola bar and Yogurt
/// …", "Added 3 dishes to …".
String addedText(List<AddedDish> added, String meal) => switch (added) {
  [final a] => 'Added ${a.title} to $meal',
  [final a, final b] => 'Added ${a.title} and ${b.title} to $meal',
  _ => 'Added ${added.length} dishes to $meal',
};
