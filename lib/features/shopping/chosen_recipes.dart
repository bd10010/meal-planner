import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/pantry/pantry_use.dart';
import '../../domain/planner/day.dart';
import '../../domain/shopping/shopping_list.dart';
import '../../domain/shopping/shopping_trip.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../pantry/pantry_providers.dart';
import '../plan/plan_format.dart';
import '../recipe/recipe_parts.dart';
import 'shopping_providers.dart';

/// Shopping for recipes without planning them on days (1d2, D-300).

/// Puts [recipes] (id → servings; null: as many as it makes) on the
/// shopping list, and has the Shopping tab show the list they're on. Says
/// so, with Undo. [title] names a single one.
Future<void> shopForRecipes(
  BuildContext context,
  WidgetRef ref,
  Map<String, int?> recipes, {
  String? title,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(chosenRecipeRepositoryProvider);
  final pick = ref.read(pickedTripProvider.notifier);
  final undo = await repo.choose(recipes);
  pick.pickChosen();
  showSnackOn(
    messenger,
    'Added ${title ?? plural(recipes.length, 'recipe')} to the shopping list',
    actionLabel: 'Undo',
    onAction: () => repo.undoChoose(undo),
  );
}

/// The chosen recipes on [trip]'s list, under its header: a tap changes
/// the servings, × takes one off. One whose items are all bought is struck
/// through and stays until removed (the owner's choice, D-300).
class ChosenRecipesRow extends ConsumerWidget {
  const ChosenRecipesRow({super.key, required this.trip, required this.rows});

  final ShoppingTrip trip;
  final ShoppingRows? rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(tripChosenProvider(trip)) ?? const [];
    if (chosen.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trip.isChosen ? 'For' : 'Also for',
            style: theme.textTheme.titleSmall,
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final c in chosen)
                InputChip(
                  key: ValueKey(c.id),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(
                      '${c.title} · for ${c.servings}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: rows?.allBoughtFor(c.id) ?? false
                          ? TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: muted,
                            )
                          : null,
                    ),
                  ),
                  deleteButtonTooltipMessage: 'Take ${c.title} off the list',
                  onDeleted: () => _remove(context, ref, c),
                  onPressed: () => _open(context, ref, c),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ChosenRecipe c,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(chosenRecipeRepositoryProvider);
    await repo.remove(c.id);
    showSnackOn(
      messenger,
      'Took ${c.title} off the list',
      actionLabel: 'Undo',
      onAction: () => repo.restore(c.id),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, ChosenRecipe c) =>
      showAppSheet<void>(
        context,
        builder: (sheet) => _ChosenSheet(
          chosen: c,
          onOpen: () {
            Navigator.pop(sheet);
            context.push(Paths.recipe(c.recipe.id));
          },
          onRemove: () {
            Navigator.pop(sheet);
            _remove(context, ref, c);
          },
        ),
      );
}

/// A chosen recipe's sheet: how many servings to buy for, its page, and
/// taking it off the list.
class _ChosenSheet extends ConsumerStatefulWidget {
  const _ChosenSheet({
    required this.chosen,
    required this.onOpen,
    required this.onRemove,
  });

  final ChosenRecipe chosen;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  ConsumerState<_ChosenSheet> createState() => _ChosenSheetState();
}

class _ChosenSheetState extends ConsumerState<_ChosenSheet> {
  late int _servings = widget.chosen.servings;

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: widget.chosen.title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Shop for')),
            ServingsStepper(
              servings: _servings,
              onChanged: (n) {
                setState(() => _servings = n);
                ref
                    .read(chosenRecipeRepositoryProvider)
                    .setServings(widget.chosen.id, n);
              },
            ),
          ],
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.menu_book_outlined),
          title: const Text('Open the recipe'),
          onTap: widget.onOpen,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.remove_shopping_cart_outlined),
          title: const Text('Take it off the list'),
          onTap: widget.onRemove,
        ),
      ],
    ),
  );
}

/// The recipe page's "Shopping list" (D-053): what [servings] of it need,
/// by aisle, with what's at home set apart as on the Shopping tab, and
/// "Add to shopping list".
Future<void> showRecipeShoppingSheet(
  BuildContext context,
  RecipeDetail recipe,
  int servings,
) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _RecipeShoppingSheet(recipe: recipe, servings: servings),
);

class _RecipeShoppingSheet extends ConsumerWidget {
  const _RecipeShoppingSheet({required this.recipe, required this.servings});

  final RecipeDetail recipe;
  final int servings;

  ShoppingRows? _rows(WidgetRef ref) {
    final prefs = ref.watch(shoppingPrefsProvider).value;
    final pantry = ref.watch(pantryItemsProvider).value;
    final picks = ref.watch(pantryChoicesProvider).value;
    if (prefs == null || pantry == null || picks == null) return null;
    final today = Day.of(ref.watch(clockProvider)());
    final lines = buildShoppingLines(
      ChosenRecipe.sourcesOf(
        recipe.recipe,
        recipe.ingredients,
        servings: servings,
        day: today,
        id: recipe.recipe.id,
      ),
      prefs: prefs,
    );
    final cover = pantryCover(
      [
        for (final l in lines)
          if (!l.staple) l,
      ],
      pantry,
      // The pantry your own meals use, as on the list (D-279).
      uses: (_, i) => picks.own.has(i),
    );
    return ShoppingRows([
      for (final l in lines)
        ShoppingRow.planned(
          l,
          missing: l.sources,
          shoppingDay: today,
          cover: cover[l.key] ?? PantryCover.nothing,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final rows = _rows(ref);
    final chosen = ref.watch(chosenRecipesProvider).value;
    final there = chosen
        ?.where((c) => c.recipe.id == recipe.recipe.id)
        .firstOrNull;
    // Adding it again would change nothing.
    final same =
        there != null && there.servings == servings && there.bought.isEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SheetScaffold(
            title: 'Shopping list',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${recipe.recipe.title} · ${plural(servings, 'serving')}',
                  style: muted,
                ),
                if (rows != null) ...[
                  for (final (aisle, list) in rows.byAisle) ...[
                    const SizedBox(height: 16),
                    Text(
                      aisle.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    for (final r in list) _line(r, theme, muted),
                  ],
                  if (rows.toBuy.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text('Nothing to buy.', style: muted),
                    ),
                  if (rows.staples.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'You probably have',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rows.staples.map((r) => r.name).join(', '),
                      style: muted,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: FilledButton.icon(
            icon: Icon(same ? Icons.check : Icons.add_shopping_cart),
            label: Text(
              same ? 'On your shopping list' : 'Add to shopping list',
            ),
            onPressed: chosen == null || same
                ? null
                : () async {
                    // The sheet and its `ref` are gone once it closes.
                    final navigator = Navigator.of(context);
                    await shopForRecipes(context, ref, {
                      recipe.recipe.id: servings,
                    }, title: recipe.recipe.title);
                    navigator.pop();
                  },
          ),
        ),
      ],
    );
  }

  Widget _line(ShoppingRow r, ThemeData theme, TextStyle? muted) {
    final note = [if (r.line!.optional) 'Optional', ?r.haveText].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, style: theme.textTheme.bodyLarge),
                if (note.isNotEmpty) Text(note, style: muted),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(r.amount, textAlign: TextAlign.end),
          ),
        ],
      ),
    );
  }
}
