import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/leftovers/leftovers.dart';
import '../../domain/log/day_log.dart' show servingsText;
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../pantry/pantry_format.dart';
import '../pantry/stored_parts.dart';
import '../plan/plan_format.dart';
import '../shopping/shopping_tab_bar.dart';
import 'leftover_parts.dart';
import 'leftover_providers.dart';

/// Shopping → Leftovers (3a, D-350): the cooked dishes nobody has eaten
/// yet, "Use soon" first. "Ate 1" takes a serving; swipe right when it's
/// all eaten, left when it's thrown out, as in the pantry; a tap opens its
/// sheet. The "+" is `LeftoversFab`, in `HomeShell` (L-018).
class LeftoversScreen extends ConsumerStatefulWidget {
  const LeftoversScreen({super.key});

  @override
  ConsumerState<LeftoversScreen> createState() => _LeftoversScreenState();
}

class _LeftoversScreenState extends ConsumerState<LeftoversScreen> {
  /// "Today" moves on when the app comes back the next day.
  late final AppLifecycleListener _life;

  /// Swiped away, until the list no longer has them: a dismissed row must
  /// leave at once, before the database answers.
  final _dismissed = <String>{};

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = Day.of(ref.watch(clockProvider)());
    ref.listen(leftoversProvider, (_, next) {
      final ids = {for (final d in next.value ?? <LeftoverDish>[]) d.id};
      _dismissed.removeWhere((id) => !ids.contains(id));
    });
    final dishes = ref.watch(leftoversProvider).value;
    final shown = [
      for (final d in dishes ?? <LeftoverDish>[])
        if (!_dismissed.contains(d.id)) d,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Leftovers'),
        bottom: const ShoppingTabBar(),
      ),
      body: dishes == null
          ? const SizedBox.shrink()
          : shown.isEmpty
          ? const _Empty()
          : ListView(
              // Room at the bottom for the "+".
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              children: [
                for (final (title, list) in leftoverSections(shown, today))
                  StoredSection(
                    key: ValueKey(title),
                    title: title,
                    children: [
                      for (final d in list)
                        _DishRow(
                          key: ValueKey(d.id),
                          dish: d,
                          today: today,
                          onAte: () => _ate(d, today),
                          onGone: (reason) => _gone(d, reason),
                          onTap: () => _open(d, today),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }

  /// One tap on "Ate 1".
  Future<void> _ate(LeftoverDish dish, Day today) async {
    final messenger = ScaffoldMessenger.of(context);
    final plans = ref.read(planRepositoryProvider);
    final bite = dish.bite(today);
    final left = dish.left - bite;
    final eaten = await plans.eatLeftover(dish);
    showSnackOn(
      messenger,
      left < finishedBelow
          ? '${dish.title}: all eaten'
          : 'Ate ${servingsText(bite)} of ${dish.title}, '
                '${formatQuantity(left)} left',
      actionLabel: 'Undo',
      onAction: () => plans.undoEat(eaten),
    );
  }

  /// All eaten or thrown out (a swipe or the sheet), with Undo.
  Future<void> _gone(LeftoverDish dish, LeftoverGone reason) async {
    final messenger = ScaffoldMessenger.of(context);
    final plans = ref.read(planRepositoryProvider);
    final repo = ref.read(leftoverRepositoryProvider);
    setState(() => _dismissed.add(dish.id));
    final Future<void> Function() undo;
    if (reason == LeftoverGone.eaten) {
      final eaten = await plans.eatLeftover(dish, all: true);
      undo = () => plans.undoEat(eaten);
    } else {
      final before = await repo.row(dish.id);
      await repo.markGone(dish.id, reason);
      undo = () => repo.putBack(before);
    }
    showSnackOn(
      messenger,
      reason == LeftoverGone.eaten
          ? '${dish.title}: all eaten'
          : '${dish.title} thrown out',
      actionLabel: 'Undo',
      onAction: () {
        if (mounted) setState(() => _dismissed.remove(dish.id));
        undo();
      },
    );
  }

  /// The dish's sheet. The servings change in place; every other choice
  /// closes it first, then acts, with a snack and Undo (D-031).
  Future<void> _open(LeftoverDish dish, Day today) async {
    final choice = await showAppSheet<_Choice>(
      context,
      scrollControlled: true,
      builder: (_) => _DishSheet(dish: dish, today: today),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(leftoverRepositoryProvider);
    final before = await repo.row(dish.id);
    if (!mounted) return;
    void undoable(String text) => showSnackOn(
      messenger,
      text,
      actionLabel: 'Undo',
      onAction: () => repo.putBack(before),
    );
    switch (choice) {
      case _OpenRecipe():
        context.push(Paths.recipe(dish.recipeId!));
      case _SetPlace(:final place):
        if (place == dish.place) return;
        await repo.setPlace(dish.id, place);
        undoable('Moved ${dish.title} to the ${place.label.toLowerCase()}');
      case _SetDate(:final day):
        if (day == dish.expiresOn) return;
        await repo.setExpiry(dish.id, day);
        undoable('${dish.title}: good until ${shortDate(day)}');
      case _Gone(:final reason):
        await _gone(dish, reason);
      case _Delete():
        await repo.delete(dish.id);
        undoable('Deleted ${dish.title}');
    }
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 96),
      child: Column(
        children: [
          Icon(Icons.takeout_dining_outlined, size: 48, color: muted),
          const SizedBox(height: 12),
          Text('No leftovers', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Mark a meal Made on the plan, and the servings nobody ate show '
            'up here with how long they keep. Tap + for anything else.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// One dish: its name, how much is left and how long it keeps, the meal
/// planned from it, and "Ate 1".
class _DishRow extends StatelessWidget {
  const _DishRow({
    super.key,
    required this.dish,
    required this.today,
    required this.onAte,
    required this.onGone,
    required this.onTap,
  });

  final LeftoverDish dish;
  final Day today;
  final VoidCallback onAte;
  final ValueChanged<LeftoverGone> onGone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final past = dish.expiresOn?.isBefore(today) ?? false;
    final next = dish.nextMeal(today);
    return Dismissible(
      key: ValueKey('swipe:${dish.id}'),
      background: const SwipeBack(
        color: usedGreen,
        onColor: Colors.white,
        icon: Icons.check_circle_outline,
        label: 'All eaten',
        start: true,
      ),
      secondaryBackground: SwipeBack(
        color: scheme.error,
        onColor: scheme.onError,
        icon: Icons.delete_outline,
        label: 'Thrown out',
        start: false,
      ),
      onDismissed: (direction) => onGone(
        direction == DismissDirection.startToEnd
            ? LeftoverGone.eaten
            : LeftoverGone.thrownOut,
      ),
      child: ListTile(
        title: Text(dish.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(servingsText(dish.left)),
            Text(
              leftoverKeepsText(dish, today),
              style: past ? TextStyle(color: scheme.error) : null,
            ),
            if (next != null)
              Text('Planned for ${mealName(next.day, next.slot, today)}'),
          ],
        ),
        trailing: FilledButton.tonal(
          onPressed: onAte,
          child: Text('Ate ${formatQuantity(dish.bite(today))}'),
        ),
        onTap: onTap,
      ),
    );
  }
}

/// What the owner chose in a dish's sheet.
sealed class _Choice {
  const _Choice();
}

class _OpenRecipe extends _Choice {
  const _OpenRecipe();
}

class _SetPlace extends _Choice {
  const _SetPlace(this.place);
  final PantryPlace place;
}

class _SetDate extends _Choice {
  const _SetDate(this.day);
  final Day day;
}

class _Gone extends _Choice {
  const _Gone(this.reason);
  final LeftoverGone reason;
}

class _Delete extends _Choice {
  const _Delete();
}

class _DishSheet extends ConsumerWidget {
  const _DishSheet({required this.dish, required this.today});

  /// As it was when the sheet opened.
  final LeftoverDish dish;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now =
        ref
            .watch(leftoversProvider)
            .value
            ?.where((d) => d.id == dish.id)
            .firstOrNull ??
        dish;
    final theme = Theme.of(context);
    void close(_Choice c) => Navigator.pop(context, c);
    final until = now.expiresOn;
    return SheetScaffold(
      title: now.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            leftoverKeepsText(now, today),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          ServingsCounter(
            label: 'Servings left',
            value: now.left,
            min: 1,
            onChanged: (n) =>
                ref.read(leftoverRepositoryProvider).setLeft(now.id, n),
          ),
          const SizedBox(height: 8),
          Text('Where', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final p in const [PantryPlace.fridge, PantryPlace.freezer])
                ChoiceChip(
                  label: Text(p.label),
                  selected: p == now.place,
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
          if (now.recipeId != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Open recipe'),
              onTap: () => close(const _OpenRecipe()),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_circle_outline),
            title: const Text('All eaten'),
            onTap: () => close(const _Gone(LeftoverGone.eaten)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_outline),
            title: const Text('Thrown out'),
            onTap: () => close(const _Gone(LeftoverGone.thrownOut)),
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
