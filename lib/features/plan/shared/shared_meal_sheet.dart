import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../data/providers.dart';
import '../../../domain/log/day_log.dart';
import '../../../domain/planner/day.dart';
import '../../../domain/planner/plan_enums.dart';
import '../../common/sheets.dart';
import '../../common/snack.dart';
import '../../leftovers/leftover_parts.dart';
import '../../library/share_made_sheet.dart';
import '../meal_sheet.dart';
import '../plan_format.dart';
import '../plan_pickers.dart';
import '../plan_providers.dart';
import 'shared_format.dart';
import 'shared_parts.dart';
import 'shared_providers.dart';

enum _SharedAction { open, shareMade, another, move, justMe, delete, notEating }

/// The sheet of a dish on a shared plan (PLAN_5c1): who's making it,
/// who's eating, guests, servings to cook (worked out, D-281), how much
/// you eat, planned/made/skipped, and open, swap, move, just me, delete.
/// [onShared]: opened on the Shared tab, where Delete is for everyone; on
/// Mine it's "Not eating it" instead. No Lock: Generate never touches
/// shared dishes.
Future<void> showSharedMealSheet(
  BuildContext context, {
  required PlanRepository plans,
  required MealView view,
  required Day today,
  required bool onShared,
}) async {
  final container = ProviderScope.containerOf(context);
  final picked = await showAppSheet<Object>(
    context,
    scrollControlled: true,
    builder: (ctx) => _SharedMealSheet(id: view.meal.id, onShared: onShared),
  );
  if (picked == null || !context.mounted) return;
  if (picked is LogEntry) {
    await showDishAmount(context, view: view, entry: picked, today: today);
    return;
  }
  final meal = view.meal;
  final messenger = ScaffoldMessenger.of(context);
  final repo = container.read(sharedPlanRepositoryProvider);
  final plan = (container.read(sharedPlansProvider).value ?? const [])
      .where((p) => p.id == meal.sharedPlanId)
      .firstOrNull;
  switch (picked as _SharedAction) {
    case _SharedAction.open:
      if (view.recipe case final r?) context.push(Paths.recipe(r.id));
    case _SharedAction.shareMade:
      if (view.recipe case final r?) {
        await showShareMade(context, recipeId: r.id);
      }
    case _SharedAction.another:
      final card = await pickRecipe(context, title: 'Another recipe');
      if (card == null) return;
      await plans.changeRecipe(meal.id, card.id);
    case _SharedAction.move:
      if (plan == null) return;
      final to = await pickMealTime(
        context,
        today: today,
        title: 'Move to',
        action: 'Move',
        day: meal.day,
        slot: meal.slot,
        days: PlanPeriod(plan.startDay, plan.endDay).days,
      );
      if (to == null || to == (meal.day, meal.slot)) return;
      await moveMealInteractive(
        messenger,
        repo: plans,
        meal: meal,
        day: to.$1,
        slot: to.$2,
        today: today,
      );
    case _SharedAction.justMe:
      if (repo == null) return;
      final copy = await repo.justMe(meal.id);
      showSnackOn(
        messenger,
        '${view.title} is just yours now',
        actionLabel: 'Undo',
        onAction: () => repo.undoJustMe(meal.id, copy),
      );
    case _SharedAction.delete:
      if (repo == null) return;
      final ids = await repo.deleteDishes([meal.id]);
      showSnackOn(
        messenger,
        'Deleted ${view.title} for everyone',
        actionLabel: 'Undo',
        onAction: () => repo.restoreDishes(ids),
      );
    case _SharedAction.notEating:
      final ids = await plans.deleteMeal(meal.id);
      showSnackOn(
        messenger,
        "You're not eating ${view.title}",
        actionLabel: 'Undo',
        onAction: () => plans.restoreMeals(ids),
      );
  }
}

class _SharedMealSheet extends ConsumerWidget {
  const _SharedMealSheet({required this.id, required this.onShared});

  final String id;
  final bool onShared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(mealProvider(id)).value;
    final planId = view?.meal.sharedPlanId;
    if (view == null || planId == null) return const SizedBox(height: 160);
    final meal = view.meal;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final plans = ref.read(planRepositoryProvider);
    final repo = ref.watch(sharedPlanRepositoryProvider);
    final plan = (ref.watch(sharedPlansProvider).value ?? const [])
        .where((p) => p.id == planId)
        .firstOrNull;
    final people = ref.watch(sharedPeopleProvider(planId)).value ?? const [];
    final off = ref.watch(sharedOffProvider(planId)).value?[meal.id] ?? {};
    final names = ref.watch(profileNamesProvider).value ?? const {};
    final meId = ref.watch(meIdProvider);
    final today = Day.of(ref.watch(clockProvider)());
    final eating = meId != null && !off.contains(meId);
    void close(Object a) => Navigator.pop(context, a);
    const tilePadding = EdgeInsets.zero;
    final others = [
      for (final p in people)
        if (!p.isMe) firstName(p.name),
    ];

    return SheetScaffold(
      title: view.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              ?plan?.name,
              shortDay(meal.day),
              meal.slot.label,
              if (meal.mode != MealMode.cook) meal.mode.label,
              ?view.variantName,
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 12),
          _ClaimCard(
            claimedBy: meal.claimedBy,
            meId: meId,
            names: names,
            onClaim: repo == null ? null : () => repo.claim([meal.id]),
            onUnclaim: repo == null ? null : () => repo.unclaim(meal.id),
          ),
          if (repo == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Sign in (More → Account) to change it.',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          const SizedBox(height: 16),
          Text("Who's eating", style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in people)
                FilterChip(
                  avatar: PersonAvatar(
                    profileId: p.profileId,
                    name: p.name,
                    size: 24,
                  ),
                  label: Text(p.isMe ? 'You' : firstName(p.name)),
                  selected: !off.contains(p.profileId),
                  showCheckmark: true,
                  onSelected: repo == null
                      ? null
                      : (v) => repo.setEating(meal.id, p.profileId, v),
                ),
            ],
          ),
          const SizedBox(height: 8),
          MealCounter(
            label: 'Guests',
            value: meal.guests,
            min: 0,
            fewer: 'Fewer guests',
            more: 'More guests',
            onChanged: repo == null ? null : (n) => repo.setGuests(meal.id, n),
          ),
          if (meal.mode == MealMode.cook)
            MealCounter(
              label: 'Servings to cook',
              value: meal.servings,
              fewer: 'Fewer servings',
              more: 'More servings',
              onChanged: repo == null
                  ? null
                  : (n) => repo.setExtraServings(
                      meal.id,
                      meal.extraServings + n - meal.servings,
                    ),
            ),
          Text(
            'Everyone eating counts 1 serving, and so do the leftovers\' '
            'eaters.',
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
          if (eating && meal.mode != MealMode.skip)
            mealAmountTile(ref, view, today, (e) => Navigator.pop(context, e)),
          const SizedBox(height: 8),
          SegmentedButton<MealStatus>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: MealStatus.planned, label: Text('Planned')),
              ButtonSegment(value: MealStatus.made, label: Text('Made')),
              ButtonSegment(value: MealStatus.skipped, label: Text('Skipped')),
            ],
            selected: {meal.status},
            onSelectionChanged: (s) => plans.setStatus(meal.id, s.single),
          ),
          LeftoverCounter(mealId: meal.id),
          if (canShareMade(ref, view))
            ShareMadeTile(onTap: () => close(_SharedAction.shareMade)),
          const Divider(height: 24),
          if (view.recipe != null)
            ListTile(
              contentPadding: tilePadding,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Open recipe'),
              onTap: () => close(_SharedAction.open),
            ),
          ListTile(
            contentPadding: tilePadding,
            leading: const Icon(Icons.swap_horiz),
            title: const Text('Swap recipe'),
            onTap: () => close(_SharedAction.another),
          ),
          ListTile(
            contentPadding: tilePadding,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Move'),
            onTap: () => close(_SharedAction.move),
          ),
          if (repo != null)
            ListTile(
              contentPadding: tilePadding,
              leading: const Icon(Icons.person_outline),
              title: const Text('Just me'),
              subtitle: Text(
                others.isEmpty
                    ? 'Takes it off ${plan?.name ?? 'the shared plan'}'
                    : 'Leaves ${_possessive(others)}',
              ),
              onTap: () => close(_SharedAction.justMe),
            ),
          if (onShared && repo != null)
            ListTile(
              contentPadding: tilePadding,
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete for everyone'),
              onTap: () => close(_SharedAction.delete),
            )
          else if (!onShared && eating)
            ListTile(
              contentPadding: tilePadding,
              leading: const Icon(Icons.remove_circle_outline),
              title: const Text('Not eating it'),
              subtitle: const Text('It stays on the shared plan'),
              onTap: () => close(_SharedAction.notEating),
            ),
        ],
      ),
    );
  }
}

/// "Sam's", "Sam's and Alex's", "Sam's, Alex's and Jo's".
String _possessive(List<String> names) {
  final p = [for (final n in names) "$n's"];
  if (p.length == 1) return p.single;
  return '${p.sublist(0, p.length - 1).join(', ')} and ${p.last}';
}

/// Who's making it, and the button to change that: "Not claimed yet
/// [I'll make it]", "You're making it · on your list [Not me]", "Sam's
/// making it [I'll make it]".
class _ClaimCard extends StatelessWidget {
  const _ClaimCard({
    required this.claimedBy,
    required this.meId,
    required this.names,
    required this.onClaim,
    required this.onUnclaim,
  });

  final String? claimedBy;
  final String? meId;
  final Map<String, String> names;
  final VoidCallback? onClaim;
  final VoidCallback? onUnclaim;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = claimedBy != null && claimedBy == meId;
    final text = switch (claimedBy) {
      null => 'Not claimed yet',
      _ when mine => "You're making it · on your list",
      _ => claimText(claimedBy, meId, names),
    };
    return Card.filled(
      margin: EdgeInsets.zero,
      color: claimedBy == null
          ? theme.colorScheme.tertiaryContainer
          : theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: claimedBy == null
                      ? theme.colorScheme.onTertiaryContainer
                      : null,
                ),
              ),
            ),
            if (mine)
              TextButton(onPressed: onUnclaim, child: const Text('Not me'))
            else
              FilledButton.tonal(
                onPressed: onClaim,
                child: const Text("I'll make it"),
              ),
          ],
        ),
      ),
    );
  }
}
