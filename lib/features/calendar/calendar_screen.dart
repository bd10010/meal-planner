import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/log/amount.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/amount_parts.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import '../plan/plan_format.dart';
import 'calendar_providers.dart';
import 'log_sheets.dart';
import 'meal_times_screen.dart';
import 'reminder_providers.dart';
import '../../data/providers.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../../domain/body/targets.dart';
import '../../domain/body/weight.dart';
import '../weight/targets_sheet.dart' show targetsText;
import '../weight/weight_providers.dart';
import '../weight/weight_sheet.dart';

/// The month calendar and food log (3b, D-090): a month's grid, and the
/// picked day's meals, eaten or planned, with their numbers. The Plan tab's
/// "Month" view (D-101).
class CalendarView extends ConsumerWidget {
  const CalendarView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(logTodayProvider);
    final picked = ref.watch(pickedDayProvider) ?? today;
    final month = ref.watch(shownMonthProvider) ?? Month.of(picked);
    final logs = ref.watch(monthLogProvider(month));

    void showMonth(Month m) {
      ref.read(shownMonthProvider.notifier).set(m);
      // Keep the picked day in the month shown: its first day, or today.
      ref
          .read(pickedDayProvider.notifier)
          .set(m.contains(today) ? today : Day(m.year, m.month, 1));
    }

    return ListView(
      padding: EdgeInsets.only(
        // Clears the navigation buttons wherever it's shown (L-100).
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _MonthBar(
          month: month,
          onPrevious: () => showMonth(month.add(-1)),
          onNext: () => showMonth(month.add(1)),
        ),
        GestureDetector(
          // A swipe across the grid changes the month.
          onHorizontalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() < 300) return;
            showMonth(month.add(v < 0 ? 1 : -1));
          },
          child: _MonthGrid(
            month: month,
            today: today,
            picked: picked,
            logs: logs,
            onPick: (d) {
              ref.read(pickedDayProvider.notifier).set(d);
              if (!month.contains(d)) {
                ref.read(shownMonthProvider.notifier).set(Month.of(d));
              }
            },
          ),
        ),
        const Divider(height: 24),
        if (logs?[picked] case final day?)
          _DayPanel(log: day, today: today)
        else
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

/// "Today" in the app bar while the calendar shows another day or month;
/// [shared]: the Shared tab's calendar.
class CalendarTodayButton extends ConsumerWidget {
  const CalendarTodayButton({super.key, this.shared = false});

  final bool shared;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pickedDay = shared ? sharedPickedDayProvider : pickedDayProvider;
    final shownMonth = shared ? sharedShownMonthProvider : shownMonthProvider;
    final today = ref.watch(logTodayProvider);
    final picked = ref.watch(pickedDay) ?? today;
    final month = ref.watch(shownMonth) ?? Month.of(picked);
    if (picked == today && month == Month.of(today)) {
      return const SizedBox.shrink();
    }
    return TodayButton(
      onPressed: () {
        ref.read(pickedDay.notifier).set(null);
        ref.read(shownMonth.notifier).set(null);
      },
    );
  }
}

/// The Plan tab's "Today", in its app bar while today isn't what's shown
/// (D-465).
class TodayButton extends StatelessWidget {
  const TodayButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    // As the app bar does to its title: at large text both still fit.
    maxScaleFactor: 1.34,
    child: TextButton(onPressed: onPressed, child: const Text('Today')),
  );
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final Month month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: onPrevious,
          ),
          Expanded(
            child: Text(
              DateFormat('MMMM y').format(DateTime(month.year, month.month)),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _MonthGrid extends ConsumerWidget {
  const _MonthGrid({
    required this.month,
    required this.today,
    required this.picked,
    required this.logs,
    required this.onPick,
  });

  final Month month;
  final Day today;
  final Day picked;
  final Map<Day, DayLog>? logs;
  final ValueChanged<Day> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shopping = ref.watch(shoppingDaysProvider);
    final grid = month.grid;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          Row(
            children: [
              for (final w in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var week = 0; week < grid.length ~/ 7; week++)
            Row(
              children: [
                for (final d in grid.sublist(week * 7, week * 7 + 7))
                  Expanded(
                    child: DayCell(
                      day: d,
                      log: logs?[d],
                      inMonth: month.contains(d),
                      today: d == today,
                      picked: d == picked,
                      shopping: shopping.contains(d),
                      onTap: () => onPick(d),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A day on the grid: its number, its calories (eaten, or planned for a
/// day to come), 🛒 on a shopping day and a dot for each meal.
@visibleForTesting
class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.day,
    required this.log,
    required this.inMonth,
    required this.today,
    required this.picked,
    required this.shopping,
    required this.onTap,
  });

  final Day day;
  final DayLog? log;
  final bool inMonth;
  final bool today;
  final bool picked;
  final bool shopping;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final faded = inMonth ? 1.0 : 0.4;
    final log = this.log;
    final kcal = log?.total.kcal;
    final slots = [
      for (final s in MealSlot.values)
        if (log != null &&
            log.inSlot(s).any((e) => e.state != EntryState.skipped))
          s,
    ];
    return Semantics(
      button: true,
      selected: picked,
      label: shortDay(day),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: faded,
          child: SizedBox(
            height: 62,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: picked ? c.primary : null,
                    border: today && !picked
                        ? Border.all(color: c.primary, width: 1.5)
                        : null,
                  ),
                  child: Text(
                    '${day.day}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: picked ? c.onPrimary : null,
                      fontWeight: today || picked ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                SizedBox(
                  height: 14,
                  child: kcal == null || kcal <= 0
                      ? null
                      : Text(
                          kcalNumber(kcal),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            color: log!.future
                                ? c.onSurfaceVariant
                                : c.onSurface,
                            fontStyle: log.future ? FontStyle.italic : null,
                          ),
                        ),
                ),
                SizedBox(
                  height: 10,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (shopping)
                        Icon(
                          Icons.shopping_cart,
                          size: 10,
                          color: c.tertiary,
                          semanticLabel: 'Shopping day',
                        ),
                      for (final _ in slots)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: log!.future ? null : c.primary,
                            border: log.future
                                ? Border.all(color: c.primary, width: 1)
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The picked day: its totals, then each meal's entries with "+".
class _DayPanel extends ConsumerWidget {
  const _DayPanel({required this.log, required this.today});

  final DayLog log;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            dayHeading(log.day, today),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          // Nothing eaten or planned: no totals, and no card saying so (D-425).
          if (log.counted > 0) ...[
            const SizedBox(height: 8),
            DayTotals(log: log, targets: ref.watch(targetsProvider)),
          ],
          if (!log.day.isAfter(today)) DayWeight(day: log.day),
          const SizedBox(height: 8),
          for (final slot in MealSlot.values)
            // Brunch only when something's in it (D-110): most days have
            // none.
            if (slot != MealSlot.brunch || log.inSlot(slot).isNotEmpty)
              _MealSection(log: log, slot: slot, today: today),
        ],
      ),
    );
  }
}

/// A day's totals: calories, then protein, fat and carbs, and cost. Only for
/// a day with something in it.
@visibleForTesting
class DayTotals extends StatelessWidget {
  const DayTotals({super.key, required this.log, this.targets});

  final DayLog log;

  /// The day's targets (D-102), shown as a quiet line; never a warning.
  final Targets? targets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final t = log.total;
    final missing = log.missingCalories;
    final what = log.future ? 'Planned' : 'Eaten';
    return Card(
      margin: EdgeInsets.zero,
      color: c.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              what,
              style: theme.textTheme.labelMedium?.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
            Text(
              t.kcal == null ? 'No calories yet' : '≈ ${kcalText(t.kcal!)}',
              style: theme.textTheme.headlineSmall,
            ),
            Text(
              [
                if (t.protein != null) '${gramsText(t.protein!)} protein',
                if (t.fat != null) '${gramsText(t.fat!)} fat',
                if (t.carbs != null) '${gramsText(t.carbs!)} carbs',
              ].join(' · '),
              style: theme.textTheme.bodyMedium,
            ),
            if (t.cents case final cents? when cents > 0)
              Text(
                '${approxMoney(cents)} of food',
                style: theme.textTheme.bodyMedium,
              ),
            if (targets case final t?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Target ${targetsText(t)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
            if (missing > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${plural(missing, 'item')} without calories',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MealSection extends ConsumerWidget {
  const _MealSection({
    required this.log,
    required this.slot,
    required this.today,
  });

  final DayLog log;
  final MealSlot slot;
  final Day today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final entries = log.inSlot(slot);
    final muted = theme.colorScheme.onSurfaceVariant;
    // Today and the days to come: the meal's time (D-091).
    final day = log.day;
    final usual = ref.watch(usualMealTimesProvider).value;
    final own = day.isBefore(today)
        ? null
        : ref.watch(mealTimesProvider((day, day))).value;
    final time = usual == null || own == null
        ? null
        : mealTimeOf(usual, own, day, slot);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                slot.label,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: entries.isEmpty ? muted : null,
                ),
              ),
            ),
            if (time != null)
              TextButton.icon(
                icon: Icon(
                  time.remind
                      ? Icons.schedule
                      : Icons.notifications_off_outlined,
                  size: 18,
                ),
                label: Text(
                  time.kind == MealTimeKind.startAt
                      ? 'Start ${clockText(time.minutes)}'
                      : clockText(time.minutes),
                ),
                onPressed: () => showAppSheet<void>(
                  context,
                  scrollControlled: true,
                  builder: (_) => MealTimeSheet(
                    day: day,
                    slot: slot,
                    mealIds: {for (final e in entries) ?e.mealId},
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Add to ${slot.label.toLowerCase()}',
              icon: const Icon(Icons.add),
              onPressed: () =>
                  showAddFoodSheet(context, day: log.day, slot: slot),
            ),
          ],
        ),
        for (final e in entries) _EntryTile(entry: e, day: log.day),
      ],
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const _EntryTile({required this.entry, required this.day});

  final LogEntry entry;
  final Day day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final skipped = entry.state == EntryState.skipped;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: c.surfaceContainerLow,
      child: ListTile(
        dense: true,
        leading: Icon(
          entry.fromPlan ? Icons.event_note : Icons.add_circle_outline,
          color: skipped ? c.outline : c.primary,
        ),
        title: Text(
          entry.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: skipped
              ? TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: c.onSurfaceVariant,
                )
              : null,
        ),
        subtitle: Text(
          entryLine(entry, measure: watchMeasure(ref, entry.recipeId)),
        ),
        onTap: () => showAppSheet<void>(
          context,
          scrollControlled: true,
          builder: (_) => EntrySheet(entry: entry, day: day),
        ),
      ),
    );
  }
}

/// An entry's line under its name: "Skipped"; "½ serving · 330 kcal ·
/// 20 g protein"; "Planned · 650 kcal"; "Tap to add calories". A single
/// item says its amount in its own words: "½ bag (227 g)" (D-260).
String entryLine(LogEntry e, {ServingMeasure? measure}) {
  if (e.state == EntryState.skipped) return 'Skipped';
  final t = e.total;
  return [
    if (e.state == EntryState.planned) 'Planned',
    // Leftovers, the freezer or eating out: no cooking, so no reminder.
    if (e.mode != null && e.mode != MealMode.cook) e.mode!.label,
    if (measure != null)
      amountText(e.servings, measure)
    else if (e.servings != 1 || e.fromPlan && e.recipeId != null)
      servingsText(e.servings),
    if (t.kcal != null) kcalText(t.kcal!) else 'Tap to add calories',
    if (t.protein != null) '${gramsText(t.protein!)} protein',
  ].join(' · ');
}

/// The day's weight on the Month view (D-102): tap to type or change it.
@visibleForTesting
class DayWeight extends ConsumerWidget {
  const DayWeight({super.key, required this.day});

  final Day day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(weighInOnProvider(day));
    final unit = ref.watch(weightUnitProvider).value ?? WeightUnit.lb;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.monitor_weight_outlined),
      title: Text(w == null ? 'Weight' : 'Weight ${weightText(w.grams, unit)}'),
      trailing: w == null
          ? const Icon(Icons.add)
          : const Icon(Icons.edit_outlined),
      onTap: () => editWeight(context, ref, day),
    );
  }
}
