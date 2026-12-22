import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/storage/shelf_life.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../recipe/versions_parts.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';

enum _MealAction { open, another, move, delete }

/// Moves a meal (by the sheet's Move, or by dragging it) and says where,
/// with Undo.
Future<void> moveMealInteractive(
  ScaffoldMessengerState messenger, {
  required PlanRepository repo,
  required PlannedMeal meal,
  required Day day,
  required MealSlot slot,
  required Day today,
}) async {
  final spots = await repo.moveMeal(meal.id, day, slot);
  showSnackOn(
    messenger,
    spots.length > 1
        ? 'Moved to ${mealName(day, slot, today)}, with its leftovers'
        : 'Moved to ${mealName(day, slot, today)}',
    actionLabel: 'Undo',
    onAction: () => repo.putBack(spots),
  );
}

/// A calendar meal's sheet (D-033): planned, made or skipped; people and
/// servings; lock; open the recipe, another recipe, move or delete it.
/// The first few change the meal in place (the sheet shows it live); the
/// rest close the sheet first.
Future<void> showMealSheet(
  BuildContext context, {
  required PlanRepository repo,
  required MealView view,
  required Day today,
}) async {
  final meal = view.meal;
  final action = await showAppSheet<_MealAction>(
    context,
    scrollControlled: true,
    builder: (ctx) => _MealSheet(id: meal.id),
  );
  if (action == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final name = mealName(meal.day, meal.slot, today);
  switch (action) {
    case _MealAction.open:
      if (view.recipe case final r?) context.push(Paths.recipe(r.id));
    case _MealAction.another:
      final card = await pickRecipe(
        context,
        title: meal.mode == MealMode.leftovers
            ? 'Cook something else'
            : 'Another recipe',
      );
      if (card == null) return;
      await repo.changeRecipe(meal.id, card.id);
    case _MealAction.move:
      final to = await pickMealTime(
        context,
        today: today,
        title: 'Move to',
        action: 'Move',
        day: meal.day,
        slot: meal.slot,
      );
      if (to == null || to == (meal.day, meal.slot)) return;
      await moveMealInteractive(
        messenger,
        repo: repo,
        meal: meal,
        day: to.$1,
        slot: to.$2,
        today: today,
      );
    case _MealAction.delete:
      final ids = await repo.deleteMeal(meal.id);
      showSnackOn(
        messenger,
        ids.length > 1
            ? 'Deleted $name and its leftovers'
            : 'Deleted ${view.title} from $name',
        actionLabel: 'Undo',
        onAction: () => repo.restoreMeals(ids),
      );
  }
}

class _MealSheet extends ConsumerWidget {
  const _MealSheet({required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(mealProvider(id)).value;
    if (view == null) return const SizedBox(height: 160);
    final meal = view.meal;
    final repo = ref.read(planRepositoryProvider);
    final theme = Theme.of(context);
    final details = [
      shortDay(meal.day),
      meal.slot.label,
      if (meal.mode != MealMode.cook) meal.mode.label,
      ?view.variantName,
    ];
    void close(_MealAction a) => Navigator.pop(context, a);
    const tilePadding = EdgeInsets.zero;

    // What keeping its fresh food takes, from the day it's bought: its
    // period's shopping day, or the day it was planned if later (D-048,
    // D-050). Only for a meal still to be cooked.
    final today = Day.of(ref.watch(clockProvider)());
    final shop = (ref.watch(periodsProvider).value ?? const [])
        .where((p) => p.contains(meal.day))
        .firstOrNull
        ?.shoppingDay;
    final bought = shop == null
        ? null
        : foodBoughtOn(shop, Day.of(meal.createdAt.toLocal()));
    final recipeId = meal.recipeId;
    // Chili A, B, C: switch which one is cooked (D-230). Not from
    // leftovers: they're the cooked meal's.
    final versions = recipeId == null || meal.mode != MealMode.cook
        ? const <RecipeVersion>[]
        : ref.watch(recipeVersionsProvider(recipeId)).value ?? const [];
    final versionsHint = versionHint(versions);
    final storage =
        bought == null ||
            recipeId == null ||
            meal.mode != MealMode.cook ||
            meal.status != MealStatus.planned
        ? const Storage()
        : storageFor(
            ref.watch(perishablesProvider).value?[recipeId] ?? const [],
            meal.day.difference(bought),
          );

    return SheetScaffold(
      title: view.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            details.join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final line in storageSentences(
            storage,
            day: meal.day,
            today: today,
            boughtOn: bought,
          ))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(line, style: theme.textTheme.bodyMedium),
            ),
          if (versions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Version', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in versions)
                  ChoiceChip(
                    label: Text(versionChipText(v)),
                    tooltip: v.title,
                    selected: v.id == recipeId,
                    // Never null: a chip without one looks greyed out.
                    onSelected: (_) {
                      if (v.id != recipeId) repo.changeRecipe(meal.id, v.id);
                    },
                  ),
              ],
            ),
            if (versionsHint != null) ...[
              const SizedBox(height: 6),
              Text(
                versionsHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
          const SizedBox(height: 16),
          SegmentedButton<MealStatus>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: MealStatus.planned, label: Text('Planned')),
              ButtonSegment(value: MealStatus.made, label: Text('Made')),
              ButtonSegment(value: MealStatus.skipped, label: Text('Skipped')),
            ],
            selected: {meal.status},
            onSelectionChanged: (s) => repo.setStatus(meal.id, s.single),
          ),
          const SizedBox(height: 8),
          _Counter(
            label: 'People eating',
            value: meal.people,
            fewer: 'Fewer people',
            more: 'More people',
            onChanged: (n) => repo.setPeople(meal.id, n),
          ),
          if (meal.mode == MealMode.cook)
            _Counter(
              label: 'Servings to cook',
              value: meal.servings,
              fewer: 'Fewer servings',
              more: 'More servings',
              onChanged: (n) => repo.setServings(meal.id, n),
            ),
          const Divider(height: 16),
          if (view.recipe != null)
            ListTile(
              contentPadding: tilePadding,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Open recipe'),
              onTap: () => close(_MealAction.open),
            ),
          ListTile(
            contentPadding: tilePadding,
            leading: Icon(meal.locked ? Icons.lock : Icons.lock_outline),
            title: Text(meal.locked ? 'Unlock' : 'Lock'),
            subtitle: Text(
              meal.locked
                  ? "Locked: Generate won't replace it"
                  : "Generate won't replace it",
            ),
            onTap: () => repo.setLocked(meal.id, !meal.locked),
          ),
          ListTile(
            contentPadding: tilePadding,
            leading: const Icon(Icons.swap_horiz),
            title: Text(
              meal.mode == MealMode.leftovers
                  ? 'Cook something else'
                  : 'Swap recipe',
            ),
            onTap: () => close(_MealAction.another),
          ),
          ListTile(
            contentPadding: tilePadding,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Move'),
            onTap: () => close(_MealAction.move),
          ),
          ListTile(
            contentPadding: tilePadding,
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete'),
            onTap: () => close(_MealAction.delete),
          ),
        ],
      ),
    );
  }
}

/// "People eating  (−) 2 (+)".
class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.fewer,
    required this.more,
    required this.onChanged,
  });

  final String label;
  final int value;
  final String fewer;
  final String more;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
        ),
        IconButton(
          tooltip: fewer,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: more,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < 99 ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
