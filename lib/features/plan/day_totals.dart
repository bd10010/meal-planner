import 'package:flutter/material.dart';

import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/shown_nutrition.dart' show andList;
import '../../domain/planner/aim.dart';
import '../../domain/planner/day.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import 'plan_format.dart';

/// One of a day's numbers (D-304): calories, protein, fat, carbs or cost.
class DayNumber {
  const DayNumber(
    this.label, {
    this.value,
    this.target,
    required this.format,
    this.unit = '',
    this.missing = const [],
  });

  /// "Calories".
  final String label;

  /// Null when no food that day has this number.
  final double? value;
  final double? target;
  final String Function(double) format;

  /// After the number in the sheet: " g".
  final String unit;

  /// The food that day without this number, so [value] is too low.
  final List<String> missing;

  /// "2,380", "116 g"; "\$10.00+", "116+ g" when some food that day has no
  /// price or protein; "–" for nothing known.
  String get short => switch (value) {
    null => '–',
    final v => '${format(v)}${missing.isEmpty ? '' : '+'}$unit',
  };

  /// "2,380 of 2,450", "116 of 95 g".
  String get full => switch ((value, target)) {
    (null, _) => '–',
    (final v?, null) => '${format(v)}$unit',
    (final v?, final t?) => '${format(v)} of ${format(t)}$unit',
  };

  /// How far along to the target, 0 to 1; null without one. Past it, the
  /// bar is just full: never a warning (D-102).
  double? get share {
    final t = target;
    return t == null || t <= 0 ? null : ((value ?? 0) / t).clamp(0.0, 1.0);
  }
}

/// [log]'s five numbers in their fixed order, each against [targets] where
/// there's one. The cost is left out when no food has a price.
List<DayNumber> dayNumbers(DayLog log, PlanTargets? targets) {
  final counted = countedOn(log);
  final t = log.total;
  List<String> without(double? Function(FoodNumbers) of) => {
    for (final e in counted)
      if (of(e.perServing) == null) e.title,
  }.toList();
  String grams(double g) => gramsText(g).replaceFirst(' g', '');
  return [
    DayNumber(
      'Calories',
      value: t.kcal,
      target: targets?.kcal,
      format: wholeKcal,
      missing: without((n) => n.kcal),
    ),
    DayNumber(
      'Protein',
      value: t.protein,
      target: targets?.protein,
      format: grams,
      unit: ' g',
      missing: without((n) => n.protein),
    ),
    DayNumber(
      'Fat',
      value: t.fat,
      target: targets?.fat,
      format: grams,
      unit: ' g',
      missing: without((n) => n.fat),
    ),
    DayNumber(
      'Carbs',
      value: t.carbs,
      target: targets?.carbs,
      format: grams,
      unit: ' g',
      missing: without((n) => n.carbs),
    ),
    if (t.cents case final c? when c > 0)
      DayNumber(
        'Cost',
        value: c,
        format: (c) => approxMoney(c).replaceFirst('≈ ', ''),
        missing: without((n) => n.cents),
      ),
  ];
}

/// What a day's food comes to, under its heading on the Plan tab (D-240,
/// D-304): the numbers side by side, each with a thin bar towards its
/// target. Always five columns wide, so they line up from day to day. A
/// tap shows the targets and what isn't counted. Nothing on a day with no
/// food; a plain line when none of it has a number.
class DayTotalsRow extends StatelessWidget {
  const DayTotalsRow({
    super.key,
    required this.log,
    required this.targets,
    required this.today,
    this.enabled = true,
  });

  final DayLog log;
  final PlanTargets? targets;
  final Day today;

  /// Off while selecting dishes.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final spoken = dayTotalsText(log, targets);
    if (spoken == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final isToday = log.day == today;
    final quiet = isToday ? c.onPrimaryContainer : c.onSurfaceVariant;
    final strong = isToday
        ? c.onPrimaryContainer
        : (log.day.isBefore(today) ? c.onSurfaceVariant : c.onSurface);
    final numbers = dayNumbers(log, targets);

    if (numbers.every((n) => n.value == null)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
        child: Text(
          '${spoken[0].toUpperCase()}${spoken.substring(1)}',
          style: theme.textTheme.bodySmall?.copyWith(color: quiet),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      // The day's block is painted by a plain box: the tap's ripple needs
      // a Material of its own above it.
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          button: enabled,
          label: spoken,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: enabled
                ? () => showDayTotals(
                    context,
                    log: log,
                    targets: targets,
                    today: today,
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 0, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: i >= numbers.length
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: _Number(
                                numbers[i],
                                quiet: quiet,
                                strong: strong,
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Protein" over "116 g" over its bar.
class _Number extends StatelessWidget {
  const _Number(this.number, {required this.quiet, required this.strong});

  final DayNumber number;
  final Color quiet;
  final Color strong;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // A big font size shrinks to its column instead of being cut off.
    Widget line(String s, TextStyle? style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(s, maxLines: 1, style: style),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line(number.label, text.labelSmall?.copyWith(color: quiet)),
        line(
          number.short,
          text.titleSmall?.copyWith(color: strong, fontWeight: FontWeight.w700),
        ),
        if (number.share case final share?)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: _TargetBar(share, height: 3, track: quiet),
          ),
      ],
    );
  }
}

class _TargetBar extends StatelessWidget {
  const _TargetBar(this.share, {required this.height, required this.track});

  final double share;
  final double height;

  /// The empty part's color, shown faintly.
  final Color track;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: share,
    minHeight: height,
    borderRadius: BorderRadius.circular(height / 2),
    color: Theme.of(context).colorScheme.primary,
    backgroundColor: track.withValues(alpha: 0.18),
    // The dot Material puts at the end of the track.
    stopIndicatorColor: Colors.transparent,
    stopIndicatorRadius: 0,
  );
}

/// A day's numbers written out against their targets, and the food that
/// isn't in them.
Future<void> showDayTotals(
  BuildContext context, {
  required DayLog log,
  required PlanTargets? targets,
  required Day today,
}) => showAppSheet<void>(
  context,
  scrollControlled: true,
  builder: (_) => _DayTotalsSheet(log: log, targets: targets, today: today),
);

class _DayTotalsSheet extends StatelessWidget {
  const _DayTotalsSheet({
    required this.log,
    required this.targets,
    required this.today,
  });

  final DayLog log;
  final PlanTargets? targets;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final numbers = dayNumbers(log, targets);
    final noKcal = numbers.first.missing;
    final noPrice = numbers.last.label == 'Cost'
        ? numbers.last.missing
        : const <String>[];
    return SheetScaffold(
      title: dayHeading(log.day, today),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your portions, estimated',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          for (final n in numbers)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // A big font size puts the number on a line of its own.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(n.label, style: theme.textTheme.bodyLarge),
                      Text(n.full, style: theme.textTheme.titleMedium),
                    ],
                  ),
                  if (n.share case final share?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _TargetBar(share, height: 6, track: muted),
                    ),
                ],
              ),
            ),
          for (final (what, names) in [
            ('calories', noKcal),
            ('price', noPrice),
          ])
            if (names.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  'No $what for ${andList(names)}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ),
        ],
      ),
    );
  }
}
