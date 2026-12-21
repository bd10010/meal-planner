import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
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

/// How far back the weight chart looks.
enum WeightRange {
  month('Month', 30),
  threeMonths('3 months', 91),
  year('Year', 365),
  all('All', null);

  const WeightRange(this.label, this.days);
  final String label;
  final int? days;
}

/// The Sunday on or before [d]: weeks run Sunday to Saturday, as the
/// calendar's (D-090).
Day weekStart(Day d) => d.add(-(d.weekday % 7));

/// More → Weight and graphs (3c, D-102): the weight and its trend, a week
/// of calories and protein against the targets, the weigh-ins, and the
/// settings.
class WeightScreen extends ConsumerStatefulWidget {
  const WeightScreen({super.key});

  @override
  ConsumerState<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends ConsumerState<WeightScreen> {
  WeightRange _range = WeightRange.month;
  int? _dot;

  /// Weeks back from this one.
  int _weeksBack = 0;
  int? _kcalBar;
  int? _proteinBar;
  bool _allWeighIns = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(logTodayProvider);
    final unit = ref.watch(weightUnitProvider).value ?? WeightUnit.lb;
    final trend = ref.watch(weightTrendProvider);
    final targets = ref.watch(targetsProvider);
    final week = weekStart(today).add(-7 * _weeksBack);
    final weekDays = [for (var i = 0; i < 7; i++) week.add(i)];
    final logs = ref.watch(rangeLogProvider((week, week.add(6))));

    return Scaffold(
      appBar: AppBar(title: const Text('Weight and graphs')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _weightCard(theme, today, unit, trend),
          const SizedBox(height: 16),
          _WeekBar(
            week: week,
            canGoOn: _weeksBack > 0,
            onPrevious: () => setState(() {
              _weeksBack++;
              _kcalBar = _proteinBar = null;
            }),
            onNext: () => setState(() {
              _weeksBack--;
              _kcalBar = _proteinBar = null;
            }),
          ),
          _DayBarsCard(
            title: 'Calories',
            days: weekDays,
            today: today,
            logs: logs,
            valueOf: (t) => t.kcal,
            text: (v) =>
                '≈ ${NumberFormat.decimalPattern().format(roundKcal(v))} kcal',
            target: targets?.kcal?.toDouble(),
            selected: _kcalBar,
            onSelect: (i) => setState(() => _kcalBar = i),
          ),
          const SizedBox(height: 12),
          _DayBarsCard(
            title: 'Protein',
            days: weekDays,
            today: today,
            logs: logs,
            valueOf: (t) => t.protein,
            text: (v) => '${gramsText(v)} protein',
            target: targets?.protein?.toDouble(),
            selected: _proteinBar,
            onSelect: (i) => setState(() => _proteinBar = i),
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
      final from = _range.days == null
          ? trend.first.day
          : today.add(-(_range.days! - 1));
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
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<WeightRange>(
              segments: [
                for (final r in WeightRange.values)
                  ButtonSegment(value: r, label: Text(r.label)),
              ],
              selected: {_range},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _range = s.single;
                _dot = null;
              }),
            ),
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
            from: from.isBefore(today) ? from : today.add(-1),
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
        title: const Text('Targets'),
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

/// "‹ Sun 13 – Sat 19 Dec ›" above the calories and protein.
class _WeekBar extends StatelessWidget {
  const _WeekBar({
    required this.week,
    required this.canGoOn,
    required this.onPrevious,
    required this.onNext,
  });

  final Day week;
  final bool canGoOn;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final end = week.add(6);
    final first = DateFormat(
      end.month == week.month ? 'EEE d' : 'EEE d MMM',
    ).format(week.localMidnight);
    return Row(
      children: [
        IconButton(
          tooltip: 'Week before',
          icon: const Icon(Icons.chevron_left),
          onPressed: onPrevious,
        ),
        Expanded(
          child: Text(
            '$first – ${shortDay(end)}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        IconButton(
          tooltip: 'Week after',
          icon: const Icon(Icons.chevron_right),
          onPressed: canGoOn ? onNext : null,
        ),
      ],
    );
  }
}

/// A week of one number a day (calories or protein), eaten, against the
/// target. Days still to come and days with nothing eaten have no bar.
class _DayBarsCard extends StatelessWidget {
  const _DayBarsCard({
    required this.title,
    required this.days,
    required this.today,
    required this.logs,
    required this.valueOf,
    required this.text,
    required this.target,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final List<Day> days;
  final Day today;
  final Map<Day, DayLog>? logs;
  final double? Function(FoodNumbers) valueOf;
  final String Function(double) text;
  final double? target;
  final int? selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final values = [
      for (final d in days)
        switch (logs?[d]) {
          final log? when !log.future && log.counted > 0 => valueOf(log.total),
          _ => null,
        },
    ];
    final known = values.whereType<double>().toList();
    final average = known.isEmpty
        ? null
        : known.reduce((a, b) => a + b) / known.length;
    final pick = selected != null && values[selected!] != null
        ? selected
        : null;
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
                    ? 'Nothing eaten this week yet'
                    : 'Average ${text(average)} a day',
                if (target case final t?) 'target ${text(t)}',
              ].join(' · '),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              pick == null
                  ? (known.isEmpty ? ' ' : 'Tap a bar for its day.')
                  : '${shortDay(days[pick])} · ${text(values[pick]!)}',
              style: muted,
            ),
            const SizedBox(height: 4),
            DayBarChart(
              days: days,
              values: values,
              today: today,
              target: target,
              selected: pick,
              onSelect: onSelect,
              semanticLabel: '$title, a bar a day',
            ),
          ],
        ),
      ),
    );
  }
}
