import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
import '../../domain/body/series.dart';
import '../../domain/body/targets.dart';
import '../../domain/body/trend.dart';
import '../../domain/body/weight.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/planner/day.dart';
import '../../domain/reminders/meal_reminders.dart' show clockText;
import '../calendar/calendar_providers.dart';
import '../calendar/meal_times_screen.dart' show pickMinutes;
import '../common/snack.dart';
import '../plan/plan_format.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';
import 'charts.dart';
import 'targets_sheet.dart';
import 'weight_providers.dart';
import 'weight_sheet.dart';

/// "the last 30 days", "the last year".
String rangePhrase(GraphRange r) => switch (r) {
  GraphRange.threeMonths => 'the last 3 months',
  GraphRange.year => 'the last year',
  _ => 'the last ${r.days} days',
};

/// "13–19 Dec", "29 Nov – 5 Dec": the days a week's point stands for.
String daySpan(Day first, Day last) {
  if (first == last) return shortDay(first);
  final end = DateFormat('d MMM').format(last.localMidnight);
  return first.month == last.month
      ? '${first.day}–$end'
      : '${DateFormat('d MMM').format(first.localMidnight)} – $end';
}

/// More → Weight and graphs (3c, D-102, D-103): one switch for how far
/// back every chart looks; line charts of the weight and its trend, and of
/// calories, protein, fat and carbs against the targets; the weigh-ins;
/// and the settings.
class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});

  @override
  ConsumerState<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends ConsumerState<WeightScreen> {
  GraphRange _range = GraphRange.month;
  int? _dot;

  /// The point picked on the food charts: the same day on each.
  Day? _picked;
  bool _allWeighIns = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(logTodayProvider);
    final unit = ref.watch(weightUnitProvider).value ?? WeightUnit.lb;
    final trend = ref.watch(weightTrendProvider);
    final targets = ref.watch(targetsProvider);
    final from = _range.from(today);
    final logs = ref.watch(rangeLogProvider((from, today)));

    Widget food(
      String title,
      double? Function(FoodNumbers) valueOf,
      String Function(double) text,
      int? target,
    ) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _FoodLineCard(
        title: title,
        range: _range,
        from: from,
        to: today,
        logs: logs,
        valueOf: valueOf,
        text: text,
        target: target?.toDouble(),
        selected: _picked,
        onSelect: (d) => setState(() => _picked = d),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<GraphRange>(
              segments: [
                for (final r in GraphRange.values)
                  ButtonSegment(value: r, label: Text(r.label)),
              ],
              selected: {_range},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _range = s.single;
                _dot = null;
                _picked = null;
              }),
            ),
          ),
          const SizedBox(height: 12),
          _weightCard(theme, today, unit, trend),
          food(
            'Calories',
            (t) => t.kcal,
            (v) =>
                '≈ ${NumberFormat.decimalPattern().format(roundKcal(v))} kcal',
            targets?.kcal,
          ),
          food(
            'Protein',
            (t) => t.protein,
            (v) => '${gramsText(v)} protein',
            targets?.protein,
          ),
          food('Fat', (t) => t.fat, (v) => '${gramsText(v)} fat', targets?.fat),
          food(
            'Carbs',
            (t) => t.carbs,
            (v) => '${gramsText(v)} carbs',
            targets?.carbs,
          ),
          const SizedBox(height: 16),
          ..._weighIns(theme, today, unit, trend),
          const SizedBox(height: 8),
          ..._settings(theme, unit, targets),
        ],
      ),
    );
  }

  Widget _weightCard(
    ThemeData theme,
    Day today,
    WeightUnit unit,
    List<TrendPoint>? trend,
  ) {
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final todays = ref.watch(weighInOnProvider(today));
    final Widget body;
    if (trend == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (trend.isEmpty) {
      final minutes = ref.watch(weighInMinutesProvider).value;
      body = Text(
        minutes == null
            ? 'No weigh-ins yet. Add today\'s weight below.'
            : 'No weigh-ins yet. Add today\'s weight below, or type it into '
                  'the ${clockText(minutes)} reminder.',
        style: muted,
      );
    } else {
      final last = trend.last;
      final from = _range.from(today);
      final shown = [
        for (final p in trend)
          if (!p.day.isBefore(from)) p,
      ];
      final change = weeklyChange([
        for (final p in trend) WeighIn(p.day, p.grams),
      ], today);
      final dot = _dot != null && _dot! < shown.length ? shown[_dot!] : null;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            weightText(last.trend.round(), unit),
            style: theme.textTheme.headlineMedium,
          ),
          Text(
            'Trend · last weigh-in ${weightText(last.grams, unit)}, '
            '${weighInDay(last.day, today)}',
            style: muted,
          ),
          const SizedBox(height: 4),
          Text(
            change == null
                ? 'The change a week shows after a week of weigh-ins.'
                : weeklyChangeText(change, unit),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            dot == null
                ? 'Dots: each weigh-in · line: the trend. Tap a dot.'
                : '${shortDay(dot.day)} · ${weightText(dot.grams, unit)} · '
                      'trend ${weightText(dot.trend.round(), unit)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          WeightChart(
            points: shown,
            from: from,
            to: today,
            unit: unit,
            selected: _dot,
            onSelect: (i) => setState(() => _dot = i),
          ),
        ],
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Weight', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            body,
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: todays == null
                  ? FilledButton.tonalIcon(
                      icon: const Icon(Icons.add),
                      label: const Text("Add today's weight"),
                      onPressed: () => editWeight(context, ref, today),
                    )
                  : TextButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: Text('Today: ${weightText(todays.grams, unit)}'),
                      onPressed: () => editWeight(context, ref, today),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _weighIns(
    ThemeData theme,
    Day today,
    WeightUnit unit,
    List<TrendPoint>? trend,
  ) {
    if (trend == null || trend.isEmpty) return const [];
    final newest = trend.reversed.toList();
    final shown = _allWeighIns ? newest : newest.take(7).toList();
    final repo = ref.read(weightRepositoryProvider);
    return [
      Text('Weigh-ins', style: theme.textTheme.titleMedium),
      for (final p in shown)
        Dismissible(
          key: ValueKey(p.day),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            color: theme.colorScheme.errorContainer,
            child: Icon(
              Icons.delete_outline,
              color: theme.colorScheme.onErrorContainer,
            ),
          ),
          onDismissed: (_) async {
            final messenger = ScaffoldMessenger.of(context);
            final change = await repo.delete(p.day);
            showSnackOn(
              messenger,
              'Deleted the weight for ${weighInDay(p.day, today)}',
              actionLabel: 'Undo',
              onAction: () => repo.undo(change),
            );
          },
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(weightText(p.grams, unit)),
            subtitle: Text(weighInHeading(p.day, today)),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => editWeight(context, ref, p.day),
          ),
        ),
      if (newest.length > shown.length)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _allWeighIns = true),
            child: Text('Show all ${newest.length}'),
          ),
        ),
    ];
  }

  List<Widget> _settings(ThemeData theme, WeightUnit unit, Targets? targets) {
    final minutes = ref.watch(weighInMinutesProvider);
    final on = minutes.value != null;
    final notificationsOn = ref.watch(notificationsOnProvider).value ?? true;
    final settings = ref.read(settingsRepositoryProvider);
    return [
      const Divider(height: 24),
      Text('Settings', style: theme.textTheme.titleMedium),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.straighten),
        title: const Text('Unit'),
        trailing: SegmentedButton<WeightUnit>(
          segments: [
            for (final u in WeightUnit.values)
              ButtonSegment(value: u, label: Text(u.label)),
          ],
          selected: {unit},
          showSelectedIcon: false,
          onSelectionChanged: (s) => settings.setWeightUnit(s.single),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: const Icon(Icons.notifications_outlined),
        title: const Text('Daily weigh-in reminder'),
        subtitle: const Text(
          'Type your weight right in the notification. None on a day you '
          'already weighed in.',
        ),
        value: on,
        onChanged: minutes.hasValue
            ? (v) =>
                  settings.setWeighInMinutes(v ? defaultWeighInMinutes : null)
            : null,
      ),
      if (on)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule),
          title: const Text('Reminder time'),
          trailing: Text(
            clockText(minutes.value!),
            style: theme.textTheme.titleMedium,
          ),
          onTap: () async {
            final m = await pickMinutes(context, minutes.value!);
            if (m != null) await settings.setWeighInMinutes(m);
          },
        ),
      if (on && !notificationsOn)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.notifications_off_outlined,
            color: theme.colorScheme.error,
          ),
          title: const Text('Notifications are off'),
          subtitle: const Text("The reminder can't show until they're on."),
          trailing: TextButton(
            onPressed: () async {
              final alerts = ref.read(timerAlertsProvider);
              if (!await alerts.requestPermission()) {
                await alerts.openSettings();
              }
              ref.invalidate(notificationsOnProvider);
            },
            child: const Text('Turn on'),
          ),
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.flag_outlined),
        title: const Text('Nutrition targets'),
        subtitle: Text(
          targets == null
              ? 'Not set: the app can work them out for you'
              : '${targetsText(targets)} a day'
                    '${targets.worked ? ', an estimate' : ', your own'}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => editTargets(context, ref),
      ),
    ];
  }
}

/// One number a day (calories, protein, fat or carbs), eaten, over the
/// chosen days as a line, against the target. Days with nothing eaten
/// break the line and don't count in the average.
class _FoodLineCard extends StatelessWidget {
  const _FoodLineCard({
    required this.title,
    required this.range,
    required this.from,
    required this.to,
    required this.logs,
    required this.valueOf,
    required this.text,
    required this.target,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final GraphRange range;
  final Day from;
  final Day to;
  final Map<Day, DayLog>? logs;
  final double? Function(FoodNumbers) valueOf;
  final String Function(double) text;
  final double? target;
  final Day? selected;
  final ValueChanged<Day> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final values = <Day, double>{
      for (final MapEntry(key: d, value: log) in (logs ?? const {}).entries)
        if (!log.future && log.counted > 0) d: ?valueOf(log.total),
    };
    final points = seriesPoints(
      values,
      from: from,
      to: to,
      weekly: range.weekly,
    );
    final average = averageOver(values, from: from, to: to);
    final pick = points.where((p) => p.day == selected).firstOrNull;
    final each = range.weekly ? 'week' : 'day';
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            Text(
              [
                average == null
                    ? 'Nothing logged in ${rangePhrase(range)}'
                    : 'Average ${text(average)} a day',
                if (target case final t?) 'target ${text(t)}',
              ].join(' · '),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(switch (pick) {
              null when points.isEmpty => ' ',
              null => 'Tap the line for a $each.',
              final p when range.weekly =>
                '${daySpan(p.first, p.last)} · ${text(p.value)} a day',
              final p => '${shortDay(p.day)} · ${text(p.value)}',
            }, style: muted),
            const SizedBox(height: 4),
            DayLineChart(
              points: points,
              from: from,
              to: to,
              target: target,
              selected: pick?.day,
              onSelect: onSelect,
              semanticLabel: '$title, a point a $each',
            ),
          ],
        ),
      ),
    );
  }
}
