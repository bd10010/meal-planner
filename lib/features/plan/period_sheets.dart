import 'package:flutter/material.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'plan_format.dart';

/// Asks for a shopping period's dates (D-040): the first day (the shopping
/// day) and the last, with quick lengths. It may not overlap [others]; it
/// says how many of the meals on [mealDays] a change would delete. A new
/// first day moves the whole period, or with [keepLastDay] only its start.
/// Null when closed.
Future<PlanPeriod?> pickPeriodDates(
  BuildContext context, {
  required String title,
  required String action,
  required PlanPeriod initial,
  required List<ShoppingPeriod> others,
  required Day today,
  List<Day> mealDays = const [],
  bool keepLastDay = false,
}) => showAppSheet<PlanPeriod>(
  context,
  scrollControlled: true,
  builder: (ctx) => _PeriodSheet(
    title: title,
    action: action,
    initial: initial,
    others: others,
    today: today,
    mealDays: mealDays,
    keepLastDay: keepLastDay,
  ),
);

/// Makes a new shopping period: its dates start the day after the last
/// period (or today), a week long. Null when closed.
Future<ShoppingPeriod?> newPeriodInteractive(
  BuildContext context, {
  required PeriodRepository repo,
  required Day today,
}) async {
  final periods = await repo.periods();
  if (!context.mounted) return null;
  final messenger = ScaffoldMessenger.of(context);
  final dates = await pickPeriodDates(
    context,
    title: 'New shopping period',
    action: 'Create',
    initial: defaultNewPeriod(periods, today),
    others: periods,
    today: today,
  );
  if (dates == null) return null;
  try {
    return await repo.addPeriod(dates.start, dates.end);
  } on PeriodOverlap catch (e) {
    showSnackOn(messenger, overlapMessage(e.other));
    return null;
  }
}

/// Change dates (D-042): asks for [period]'s new dates (a new first day
/// keeps the last), changes them and offers Undo. Meals on [mealDays] left
/// outside the new dates are deleted. Returns the new dates; null when
/// nothing changed.
Future<PlanPeriod?> changeDatesInteractive(
  BuildContext context, {
  required PeriodRepository repo,
  required ShoppingPeriod period,
  required List<Day> mealDays,
  required Day today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final others = [
    for (final o in await repo.periods())
      if (o.id != period.id) o,
  ];
  if (!context.mounted) return null;
  final dates = await pickPeriodDates(
    context,
    title: 'Change dates',
    action: 'Save',
    initial: period.range,
    others: others,
    today: today,
    mealDays: mealDays,
    // Moving the shopping day shouldn't drop the meals at the end.
    keepLastDay: true,
  );
  if (dates == null || dates == period.range) return null;
  final PeriodEdit edit;
  try {
    edit = await repo.changeDates(period.id, dates.start, dates.end);
  } on PeriodOverlap catch (e) {
    showSnackOn(messenger, overlapMessage(e.other));
    return null;
  }
  final lost = edit.mealIds.length;
  showSnackOn(
    messenger,
    [
      'Now ${periodRange(dates)}',
      if (lost > 0) 'deleted ${plural(lost, 'meal')}',
    ].join(' · '),
    actionLabel: 'Undo',
    onAction: () => undoPeriodEdit(repo, edit, messenger),
  );
  return dates;
}

/// Undo of a period's change; false (with a message) if another period
/// took its days meanwhile.
Future<bool> undoPeriodEdit(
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

/// "Overlaps Sun 20 – Sat 26: shopping periods can't share days."
String overlapMessage(ShoppingPeriod other) =>
    "Overlaps ${periodRange(other.range)}: shopping periods can't share days.";

class _PeriodSheet extends StatefulWidget {
  const _PeriodSheet({
    required this.title,
    required this.action,
    required this.initial,
    required this.others,
    required this.today,
    required this.mealDays,
    required this.keepLastDay,
  });

  final String title;
  final String action;
  final PlanPeriod initial;
  final List<ShoppingPeriod> others;
  final Day today;
  final List<Day> mealDays;
  final bool keepLastDay;

  @override
  State<_PeriodSheet> createState() => _PeriodSheetState();
}

class _PeriodSheetState extends State<_PeriodSheet> {
  late Day _start = widget.initial.start;
  late Day _end = widget.initial.end;

  static const _lengths = [(3, '3 days'), (7, '1 week'), (14, '2 weeks')];

  int get _length => _end.difference(_start) + 1;

  /// A new first day keeps the length (the period moves), or with
  /// `keepLastDay` the last day, while that still makes a period.
  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start.localMidnight,
      firstDate: widget.today.add(-60).localMidnight,
      lastDate: widget.today.add(365).localMidnight,
      helpText: 'First day (you shop)',
    );
    if (picked == null || !mounted) return;
    final length = _length;
    final start = Day.of(picked);
    final keepEnd =
        widget.keepLastDay &&
        !_end.isBefore(start) &&
        _end.difference(start) < maxPeriodDays;
    setState(() {
      _start = start;
      if (!keepEnd) _end = start.add(length - 1);
    });
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end.localMidnight,
      firstDate: _start.localMidnight,
      lastDate: _start.add(maxPeriodDays - 1).localMidnight,
      helpText: 'Last day',
    );
    if (picked == null || !mounted) return;
    setState(() => _end = Day.of(picked));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final clash = overlapping(widget.others, _start, _end);
    final lost = widget.mealDays
        .where((d) => d.isBefore(_start) || d.isAfter(_end))
        .length;
    return SheetScaffold(
      title: widget.title,
      actions: [
        FilledButton(
          onPressed: clash == null
              ? () => Navigator.pop(context, PlanPeriod(_start, _end))
              : null,
          child: Text(widget.action),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DateRow(
            label: 'First day',
            hint: 'You shop on this day',
            day: _start,
            onTap: _pickStart,
          ),
          DateRow(label: 'Last day', day: _end, onTap: _pickEnd),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (days, label) in _lengths)
                ChoiceChip(
                  label: Text(label),
                  selected: _length == days,
                  onSelected: (_) =>
                      setState(() => _end = _start.add(days - 1)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${plural(_length, 'day')}: ${periodRange(PlanPeriod(_start, _end))}',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          if (clash != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                overlapMessage(clash),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (lost > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${plural(lost, 'meal')} on the days left out will be '
                'deleted.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "First day · You shop on this day … Sun 20 Dec", tap to pick.
class DateRow extends StatelessWidget {
  const DateRow({
    super.key,
    required this.label,
    required this.day,
    required this.onTap,
    this.hint,
  });

  final String label;
  final String? hint;
  final Day day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_outlined),
      title: Text(label),
      subtitle: hint == null ? null : Text(hint!),
      trailing: Text(
        shortDay(day),
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
      onTap: onTap,
    );
  }
}

/// What the owner picked in the list of periods ([pickShownPeriod]).
sealed class PeriodChoice {
  const PeriodChoice();
}

/// Show the period [id].
class ShowPeriod extends PeriodChoice {
  const ShowPeriod(this.id);
  final String id;
}

/// "New shopping period".
class NewPeriod extends PeriodChoice {
  const NewPeriod();
}

/// A row's ⋮ → Change dates (D-056).
class ChangePeriodDates extends PeriodChoice {
  const ChangePeriodDates(this.period);
  final ShoppingPeriod period;
}

/// A row's ⋮ → Delete period (D-056).
class DeletePeriod extends PeriodChoice {
  const DeletePeriod(this.period);
  final ShoppingPeriod period;
}

/// Every shopping period, to show one, or "New shopping period". Today's
/// and later ones first, then earlier ones, most recent first. Each row's
/// ⋮ changes its dates or deletes it (D-056): the sheet closes first, so
/// the caller's snack with Undo isn't hidden behind it. Null when closed.
Future<PeriodChoice?> pickShownPeriod(
  BuildContext context, {
  required List<ShoppingPeriod> periods,
  required String? shownId,
  required Day today,
}) {
  final theme = Theme.of(context);
  final coming = [
    for (final p in periods)
      if (!p.end.isBefore(today)) p,
  ];
  final earlier = [
    for (final p in periods.reversed)
      if (p.end.isBefore(today)) p,
  ];
  Widget tile(BuildContext ctx, ShoppingPeriod p) {
    final shop = p.shoppingDay == today
        ? 'shopping today'
        : '${p.shoppingDay.isBefore(today) ? 'shopped' : 'shopping'} '
              '${shortDay(p.shoppingDay)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(periodRange(p.range)),
      subtitle: Text(
        [
          if (p.contains(today)) 'Now',
          plural(p.length, 'day'),
          shop,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (p.id == shownId)
            Icon(
              Icons.check,
              color: theme.colorScheme.primary,
              semanticLabel: 'Shown',
            ),
          PopupMenuButton<PeriodChoice>(
            tooltip: 'Options for ${periodRange(p.range)}',
            onSelected: (choice) => Navigator.pop(ctx, choice),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ChangePeriodDates(p),
                child: const Text('Change dates'),
              ),
              PopupMenuItem(
                value: DeletePeriod(p),
                child: const Text('Delete period'),
              ),
            ],
          ),
        ],
      ),
      onTap: () => Navigator.pop(ctx, ShowPeriod(p.id)),
    );
  }

  return showAppSheet<PeriodChoice>(
    context,
    scrollControlled: true,
    builder: (ctx) => SheetScaffold(
      title: 'Shopping periods',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.add),
            title: const Text('New shopping period'),
            onTap: () => Navigator.pop(ctx, const NewPeriod()),
          ),
          for (final p in coming) tile(ctx, p),
          if (earlier.isNotEmpty) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('Earlier', style: theme.textTheme.titleSmall),
            ),
            for (final p in earlier) tile(ctx, p),
          ],
        ],
      ),
    ),
  );
}
