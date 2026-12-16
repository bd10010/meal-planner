import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/recipe_photo.dart';
import '../common/snack.dart';
import '../shopping/shopping_providers.dart';
import 'add_meal.dart';
import 'meal_sheet.dart';
import 'period_sheets.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// The Plan tab: one shopping period at a time (D-040). A bar under the
/// app bar switches periods; each day shows its dishes by meal, how many
/// people it feeds, and the shopping day (the period's first).
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  /// "Today" moves on when the app comes back the next day.
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        ref.invalidate(shownPeriodProvider);
        setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Day get _today => Day.of(ref.read(clockProvider)());

  @override
  Widget build(BuildContext context) {
    final today = Day.of(ref.watch(clockProvider)());
    final periods = ref.watch(periodsProvider).value;
    final shown = ref.watch(shownPeriodProvider);
    final meals = shown == null
        ? null
        : ref.watch(calendarProvider((shown.start, shown.end))).value;

    ShoppingPeriod? step(int by) {
      if (periods == null || shown == null) return null;
      final i = periods.indexWhere((p) => p.id == shown.id) + by;
      return i >= 0 && i < periods.length ? periods[i] : null;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meal plan'),
        actions: [
          if (shown != null)
            PopupMenuButton<void>(
              tooltip: 'Period options',
              itemBuilder: (_) => [
                PopupMenuItem(
                  onTap: () => _changeDates(shown, meals ?? const []),
                  child: const Text('Change dates'),
                ),
                PopupMenuItem(
                  enabled: meals != null && meals.isNotEmpty,
                  onTap: () => _clearMeals(shown, meals!),
                  child: const Text('Clear all meals'),
                ),
                PopupMenuItem(
                  onTap: () => _deletePeriod(shown, meals ?? const []),
                  child: const Text('Delete period'),
                ),
              ],
            ),
        ],
        bottom: shown == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: _PeriodBar(
                  shown: shown,
                  before: step(-1),
                  after: step(1),
                  onGo: (p) =>
                      ref.read(pickedPeriodProvider.notifier).pick(p.id),
                  onList: () => _choosePeriod(periods!, shown),
                ),
              ),
      ),
      body: periods == null
          ? const SizedBox.shrink()
          : shown == null
          ? _NoPeriods(onNew: _newPeriod)
          : meals == null
          ? const SizedBox.shrink()
          : _days(shown, meals, today),
    );
  }

  /// The period's days. In the period under way the list starts at today;
  /// the days before it are above, a scroll away.
  Widget _days(ShoppingPeriod shown, List<MealView> meals, Day today) {
    final byDay = <Day, List<MealView>>{};
    for (final m in meals) {
      byDay.putIfAbsent(m.meal.day, () => []).add(m);
    }
    final days = shown.days;
    final split = shown.contains(today) ? days.indexOf(today) : 0;
    final earlier = days.sublist(0, split).reversed.toList();
    final later = days.sublist(split);

    Widget section(Day day) => _DaySection(
      day: day,
      today: today,
      meals: byDay[day] ?? const [],
      shopping: day == shown.shoppingDay,
      // The list of what that day's shop buys (D-038).
      onShopping: () {
        ref.read(pickedTripProvider.notifier).pick(day);
        StatefulNavigationShell.of(context).goBranch(2);
      },
      onAdd: () => addMealInteractive(
        context,
        repo: ref.read(planRepositoryProvider),
        today: today,
        day: day,
      ),
      onMeal: (view) => showMealSheet(
        context,
        repo: ref.read(planRepositoryProvider),
        view: view,
        today: today,
      ),
    );

    const center = ValueKey('from-today');
    return CustomScrollView(
      key: ValueKey(shown.id),
      center: center,
      slivers: [
        // Grows upwards from today (slivers before the center are laid out
        // in reverse), so the nearest earlier day is just above today.
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: earlier.length,
            itemBuilder: (context, i) => section(earlier[i]),
          ),
        ),
        SliverPadding(
          key: center,
          // Room at the bottom for the "Plan a week" button.
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: SliverList.list(
            children: [
              if (shown.end.isBefore(today))
                _PastPeriod(onNew: _newPeriod)
              else if (meals.isEmpty)
                const _Intro(),
              for (final day in later) section(day),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _newPeriod() async {
    final period = await newPeriodInteractive(
      context,
      repo: ref.read(periodRepositoryProvider),
      today: _today,
    );
    if (period != null && mounted) {
      ref.read(pickedPeriodProvider.notifier).pick(period.id);
    }
  }

  Future<void> _choosePeriod(
    List<ShoppingPeriod> periods,
    ShoppingPeriod shown,
  ) async {
    final choice = await pickShownPeriod(
      context,
      periods: periods,
      shownId: shown.id,
      today: _today,
    );
    if (choice == null || !mounted) return;
    if (choice == newPeriodChoice) return _newPeriod();
    ref.read(pickedPeriodProvider.notifier).pick(choice);
  }

  Future<void> _changeDates(ShoppingPeriod p, List<MealView> meals) async {
    final repo = ref.read(periodRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final others = [
      for (final o in await repo.periods())
        if (o.id != p.id) o,
    ];
    if (!mounted) return;
    final dates = await pickPeriodDates(
      context,
      title: 'Change dates',
      action: 'Save',
      initial: p.range,
      others: others,
      today: _today,
      mealDays: [for (final m in meals) m.meal.day],
      // Moving the shopping day shouldn't drop the meals at the end.
      keepLastDay: true,
    );
    if (dates == null || dates == p.range) return;
    final PeriodEdit edit;
    try {
      edit = await repo.changeDates(p.id, dates.start, dates.end);
    } on PeriodOverlap catch (e) {
      showSnackOn(messenger, overlapMessage(e.other));
      return;
    }
    final lost = edit.mealIds.length;
    showSnackOn(
      messenger,
      [
        'Now ${periodRange(dates)}',
        if (lost > 0) 'deleted ${plural(lost, 'meal')}',
      ].join(' · '),
      actionLabel: 'Undo',
      onAction: () => _undo(repo, edit, messenger),
    );
  }

  Future<void> _deletePeriod(ShoppingPeriod p, List<MealView> meals) async {
    final repo = ref.read(periodRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final picked = ref.read(pickedPeriodProvider.notifier);
    final edit = await repo.deletePeriod(p.id);
    final n = edit.mealIds.length;
    showSnackOn(
      messenger,
      n == 0
          ? 'Deleted ${periodRange(p.range)}'
          : 'Deleted ${periodRange(p.range)} and ${plural(n, 'meal')}',
      actionLabel: 'Undo',
      onAction: () async {
        if (await _undo(repo, edit, messenger)) picked.pick(p.id);
      },
    );
  }

  /// Undo of a period's change; false (with a message) if another period
  /// took its days meanwhile.
  Future<bool> _undo(
    PeriodRepository repo,
    PeriodEdit edit,
    ScaffoldMessengerState messenger,
  ) async {
    try {
      await repo.undo(edit);
      return true;
    } on PeriodOverlap catch (e) {
      showSnackOn(messenger, "Couldn't undo. ${overlapMessage(e.other)}");
      return false;
    }
  }

  Future<void> _clearMeals(ShoppingPeriod p, List<MealView> meals) async {
    final plans = ref.read(planRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final ids = await plans.deleteMeals([for (final m in meals) m.meal.id]);
    showSnackOn(
      messenger,
      'Cleared ${plural(ids.length, 'meal')}',
      actionLabel: 'Undo',
      onAction: () => plans.restoreMeals(ids),
    );
  }
}

/// ‹ "Sun 20 – Sat 26" ›: the arrows go to the period before or after;
/// the dates list every period (and "New shopping period").
class _PeriodBar extends StatelessWidget {
  const _PeriodBar({
    required this.shown,
    required this.before,
    required this.after,
    required this.onGo,
    required this.onList,
  });

  final ShoppingPeriod shown;
  final ShoppingPeriod? before;
  final ShoppingPeriod? after;
  final ValueChanged<ShoppingPeriod> onGo;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = periodRange(shown.range);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous period',
            icon: const Icon(Icons.chevron_left),
            onPressed: before == null ? null : () => onGo(before!),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Shopping period $range. Show all',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onList,
                child: SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          range,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next period',
            icon: const Icon(Icons.chevron_right),
            onPressed: after == null ? null : () => onGo(after!),
          ),
        ],
      ),
    );
  }
}

/// No shopping periods at all: what they are, and the way to make one.
class _NoPeriods extends StatelessWidget {
  const _NoPeriods({required this.onNew});

  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Card.filled(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plan by shopping period',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'A shopping period is the days one shop is for: a few days, '
                  'a week or two. You shop on its first day. Make one, then '
                  'fill its days with meals.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onNew,
                  icon: const Icon(Icons.add),
                  label: const Text('New shopping period'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Above the days of a period that's over: the way to the next one.
class _PastPeriod extends StatelessWidget {
  const _PastPeriod({required this.onNew});

  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'This shopping period is over.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onNew, child: const Text('New period')),
        ],
      ),
    );
  }
}

/// Shown above the days while nothing is planned in the period.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nothing planned yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Tap Plan a week to fill the days from your recipes. Or add '
              'meals one at a time: + on a day, or Add to plan on a recipe.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.today,
    required this.meals,
    required this.shopping,
    required this.onShopping,
    required this.onAdd,
    required this.onMeal,
  });

  final Day day;
  final Day today;
  final List<MealView> meals;
  final bool shopping;
  final VoidCallback onShopping;
  final VoidCallback onAdd;
  final ValueChanged<MealView> onMeal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final isToday = day == today;
    // People fed that day: the most at any of its meals (D-033).
    var people = 0;
    for (final m in meals) {
      if (m.meal.status != MealStatus.skipped &&
          m.meal.mode != MealMode.skip &&
          m.meal.people > people) {
        people = m.meal.people;
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dayHeading(day, today),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isToday
                        ? theme.colorScheme.primary
                        : (day.isBefore(today) ? muted : null),
                  ),
                ),
              ),
              if (people > 0)
                _Badge(
                  icon: Icons.person_outline,
                  text: '$people',
                  label: 'Feeds ${plural(people, 'person', 'people')}',
                  color: muted,
                ),
              if (shopping)
                _Badge(
                  icon: Icons.shopping_cart_outlined,
                  text: 'Shopping',
                  label: 'Shopping day',
                  color: theme.colorScheme.primary,
                  onTap: onShopping,
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Add a meal on ${weekdayName(day.weekday)}',
                icon: const Icon(Icons.add),
                onPressed: onAdd,
              ),
            ],
          ),
          if (meals.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Nothing planned',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            )
          else
            for (final (slot, dishes) in _bySlot(meals))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 4),
                      child: Text(
                        slot.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                    Card.filled(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (final m in dishes)
                            _MealTile(view: m, onMenu: () => onMeal(m)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  /// The day's dishes by meal, in meal order (they come sorted).
  static List<(MealSlot, List<MealView>)> _bySlot(List<MealView> meals) {
    final groups = <MealSlot, List<MealView>>{};
    for (final m in meals) {
      groups.putIfAbsent(m.meal.slot, () => []).add(m);
    }
    return [
      for (final slot in MealSlot.values)
        if (groups[slot] case final dishes?) (slot, dishes),
    ];
  }
}

/// A small icon and text in a day's heading ("👤 2", "🛒 Shopping"),
/// tappable when [onTap] is given.
class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.text,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 2),
        Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: color),
        ),
      ],
    );
    return Semantics(
      label: label,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? Padding(padding: const EdgeInsets.only(left: 10), child: content)
          : Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: content,
                ),
              ),
            ),
    );
  }
}

/// A meal on the calendar. Tap opens its recipe; long press or ⋮ opens
/// its sheet.
class _MealTile extends StatelessWidget {
  const _MealTile({required this.view, required this.onMenu});

  final MealView view;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meal = view.meal;
    final made = meal.status == MealStatus.made;
    final skipped =
        meal.status == MealStatus.skipped || meal.mode == MealMode.skip;
    // The meal itself is the group's label above (D-040).
    final details = [
      if (meal.mode != MealMode.cook) meal.mode.label,
      ?view.variantName,
      if (meal.mode == MealMode.cook && meal.servings != meal.people)
        plural(meal.servings, 'serving'),
      if (made) 'Made',
      if (meal.status == MealStatus.skipped) 'Skipped',
    ];
    final recipe = view.recipe;

    return Opacity(
      opacity: skipped ? 0.6 : 1,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: SizedBox.square(
          dimension: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: recipe == null
                      ? ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Icon(switch (meal.mode) {
                            MealMode.eatOut => Icons.storefront_outlined,
                            MealMode.frozen => Icons.ac_unit,
                            MealMode.skip => Icons.do_not_disturb_on_outlined,
                            _ => Icons.restaurant,
                          }, color: theme.colorScheme.onSurfaceVariant),
                        )
                      : RecipePhoto(
                          path: recipe.coverPhoto,
                          title: view.title,
                          colorKey: view.cuisine,
                        ),
                ),
              ),
              if (made)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.surface,
                    ),
                    child: Icon(
                      Icons.check_circle,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        title: Text(
          view.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: skipped
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: details.isEmpty ? null : Text(details.join(' · ')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (meal.locked)
              Icon(
                Icons.lock_outline,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
                semanticLabel: 'Locked',
              ),
            IconButton(
              tooltip: 'Meal options',
              icon: const Icon(Icons.more_vert),
              onPressed: onMenu,
            ),
          ],
        ),
        onTap: recipe == null
            ? onMenu
            : () => context.push(Paths.recipe(recipe.id)),
        onLongPress: onMenu,
      ),
    );
  }
}
