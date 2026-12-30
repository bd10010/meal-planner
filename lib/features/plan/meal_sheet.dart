import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/log/amount.dart';
import '../../domain/log/day_log.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/storage/shelf_life.dart';
import '../calendar/calendar_providers.dart' show rangeLogProvider;
import '../common/amount_parts.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../leftovers/leftover_parts.dart';
import '../leftovers/leftover_providers.dart';
import '../library/share_made_sheet.dart';
import '../recipe/versions_parts.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';
import 'plan_providers.dart';
import 'shared/shared_meal_sheet.dart';
import 'shared/shared_providers.dart';

enum _MealAction { open, shareMade, another, move, delete }

/// A planned dish as the log has it ([log], its day's, D-240): how much
/// the owner eats of it, its numbers and its row. While the log loads, or
/// when the dish isn't in it, one built from the meal itself.
LogEntry entryOfMeal(MealView view, DayLog? log, Day today) {
  final meal = view.meal;
  final found = log?.entries.where((e) => e.mealId == meal.id).firstOrNull;
  if (found != null) return found;
  return LogEntry(
    slot: meal.slot,
    title: view.title,
    state: meal.status == MealStatus.skipped
        ? EntryState.skipped
        : meal.day.isAfter(today)
        ? EntryState.planned
        : EntryState.eaten,
    servings: meal.portion,
    mealId: meal.id,
    recipeId: meal.recipeId,
    mode: meal.mode,
    mealStatus: meal.status,
  );
}

/// "Today's breakfast" for the top of a sheet.
String mealTitle(Day day, MealSlot slot, Day today) {
  final s = mealName(day, slot, today);
  return s[0].toUpperCase() + s.substring(1);
}

/// A dish's "How much" sheet (D-260), opened from the Plan tab.
Future<void> showDishAmount(
  BuildContext context, {
  required MealView view,
  required LogEntry entry,
  required Day today,
}) {
  final meal = view.meal;
  final recipe = view.recipe;
  return showAmountSheet(
    context,
    entry: entry,
    day: meal.day,
    when: mealTitle(meal.day, meal.slot, today),
    openLabel: recipe?.ownFoodId == null ? 'Open recipe' : 'Open its page',
    onOpen: recipe == null ? null : () => context.push(Paths.recipe(recipe.id)),
  );
}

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
  if (meal.sharedPlanId != null) {
    return showSharedMealSheet(
      context,
      plans: repo,
      view: view,
      today: today,
      onShared: false,
    );
  }
  // An action, the dish's log entry for its How much (D-260), or the
  // shared plan to put it on (5c-1).
  final picked = await showAppSheet<Object>(
    context,
    scrollControlled: true,
    builder: (ctx) => _MealSheet(id: meal.id),
  );
  if (picked == null || !context.mounted) return;
  if (picked is LogEntry) {
    await showDishAmount(context, view: view, entry: picked, today: today);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  if (picked is SharedPlanRow) {
    final shared = ProviderScope.containerOf(
      context,
    ).read(sharedPlanRepositoryProvider);
    if (shared == null) return;
    final id = await shared.putOn(meal.id, picked.id);
    showSnackOn(
      messenger,
      'Put ${view.title} on ${picked.name}',
      actionLabel: 'Undo',
      onAction: () => shared.undoPutOn(meal.id, id),
    );
    return;
  }
  final action = picked as _MealAction;
  final name = mealName(meal.day, meal.slot, today);
  switch (action) {
    case _MealAction.open:
      if (view.recipe case final r?) context.push(Paths.recipe(r.id));
    case _MealAction.shareMade:
      if (view.recipe case final r?) {
        await showShareMade(context, recipeId: r.id);
      }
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
    final leaves = ref.watch(leftOfMealProvider(id)).value != null;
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
          if (canShareMade(ref, view))
            ShareMadeTile(onTap: () => close(_MealAction.shareMade)),
          const SizedBox(height: 8),
          MealCounter(
            label: 'People eating',
            value: meal.people,
            fewer: 'Fewer people',
            more: 'More people',
            onChanged: (n) => repo.setPeople(meal.id, n),
          ),
          // Once it's cooked, what's left over takes its place (D-350).
          if (leaves)
            LeftoverCounter(mealId: meal.id)
          else if (meal.mode == MealMode.cook)
            MealCounter(
              label: 'Servings to cook',
              value: meal.servings,
              fewer: 'Fewer servings',
              more: 'More servings',
              onChanged: (n) => repo.setServings(meal.id, n),
            ),
          if (meal.mode != MealMode.skip)
            mealAmountTile(ref, view, today, (e) => Navigator.pop(context, e)),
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
          // A shared plan covering its day (5c-1): it goes there unclaimed.
          for (final plan in ref.watch(sharedPlansProvider).value ?? const [])
            if (!meal.day.isBefore(plan.startDay) &&
                !meal.day.isAfter(plan.endDay))
              ListTile(
                contentPadding: tilePadding,
                leading: const Icon(Icons.group_add_outlined),
                title: Text('Put on ${plan.name}'),
                subtitle: const Text("Shared, and nobody's making it yet"),
                onTap: () => Navigator.pop(context, plan),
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

/// Whether a dish can be shared as made (5e, D-312): cooked, from a
/// recipe that isn't a single item, and signed in. Only offered: nothing
/// is posted by itself, a meal counted as made for you least of all.
bool canShareMade(WidgetRef ref, MealView view) =>
    view.meal.status == MealStatus.made &&
    view.meal.mode == MealMode.cook &&
    view.recipe != null &&
    view.recipe!.ownFoodId == null &&
    ref.watch(socialRepositoryProvider) != null;

class ShareMadeTile extends StatelessWidget {
  const ShareMadeTile({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.celebration_outlined),
    title: const Text('Make a post'),
    subtitle: const Text('Show your friends what you made'),
    onTap: onTap,
  );
}

/// "How much you eat: ½ bag (227 g)" (D-260): opens the dish's How much.
Widget mealAmountTile(
  WidgetRef ref,
  MealView view,
  Day today,
  ValueChanged<LogEntry> open,
) {
  final meal = view.meal;
  final log = ref.watch(rangeLogProvider((meal.day, meal.day)))?[meal.day];
  final entry = entryOfMeal(view, log, today);
  final measure = watchMeasure(ref, meal.recipeId);
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.scale_outlined),
    title: const Text('How much you eat'),
    subtitle: Text(
      [
        amountText(entry.servings, measure),
        amountNumbers(entry.perServing, entry.servings),
      ].where((t) => t.isNotEmpty).join(' · '),
    ),
    onTap: () => open(entry),
  );
}

/// "People eating  (−) 2 (+)", from [min] to 99. Null [onChanged]: shown
/// but greyed out.
class MealCounter extends StatelessWidget {
  const MealCounter({
    super.key,
    required this.label,
    required this.value,
    required this.fewer,
    required this.more,
    required this.onChanged,
    this.min = 1,
    this.info,
  });

  final String label;

  /// Behind an ⓘ after the label.
  final String? info;
  final int value;
  final String fewer;
  final String more;
  final ValueChanged<int>? onChanged;
  final int min;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              if (info case final text?) InfoButton(title: label, info: text),
            ],
          ),
        ),
        IconButton(
          tooltip: fewer,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > min && onChanged != null
              ? () => onChanged!(value - 1)
              : null,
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
          onPressed: value < 99 && onChanged != null
              ? () => onChanged!(value + 1)
              : null,
        ),
      ],
    );
  }
}
