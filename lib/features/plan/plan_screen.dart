import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/recipe_photo.dart';
import '../shopping/shopping_providers.dart';
import 'add_meal.dart';
import 'meal_sheet.dart';
import 'plan_format.dart';
import 'plan_providers.dart';

/// The Plan tab: the calendar (D-033). Each day from today through next
/// week (or the last planned day) with its meals, how many people it
/// feeds, and the shopping day.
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
    final settings = ref.watch(startingSettingsProvider);
    final range = (today, today.add(59));
    final meals = ref.watch(calendarProvider(range)).value;
    final plans = ref.watch(plansProvider(range)).value ?? const [];

    var last = nextPeriod(today, settings.shoppingDay).end;
    if (meals != null &&
        meals.isNotEmpty &&
        meals.last.meal.day.isAfter(last)) {
      last = meals.last.meal.day;
    }
    final days = [for (var d = today; !d.isAfter(last); d = d.add(1)) d];
    final byDay = <Day, List<MealView>>{};
    for (final m in meals ?? const <MealView>[]) {
      byDay.putIfAbsent(m.meal.day, () => []).add(m);
    }
    final shopping = {for (final p in plans) p.shoppingDay};
    final intro = meals != null && meals.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Meal plan')),
      body: meals == null
          ? const SizedBox.shrink()
          : ListView.builder(
              // Room at the bottom for the "Plan a week" button.
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              itemCount: days.length + (intro ? 1 : 0),
              itemBuilder: (context, i) {
                if (intro && i == 0) return const _Intro();
                final day = days[intro ? i - 1 : i];
                return _DaySection(
                  day: day,
                  today: today,
                  meals: byDay[day] ?? const [],
                  shopping:
                      shopping.contains(day) ||
                      day.weekday == settings.shoppingDay,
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
              },
            ),
    );
  }
}

/// Shown above the days while nothing is planned at all.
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
                    color: isToday ? theme.colorScheme.primary : null,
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
            Card.filled(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final m in meals)
                    _MealTile(view: m, onMenu: () => onMeal(m)),
                ],
              ),
            ),
        ],
      ),
    );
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
    final details = [
      meal.slot.label,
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
        subtitle: Text(details.join(' · ')),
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
