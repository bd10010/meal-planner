import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../common/settings_parts.dart';
import '../plan/plan_format.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';
import 'calendar_providers.dart';
import 'reminder_providers.dart';

/// Asks for a time of day; null when cancelled.
Future<int?> pickMinutes(BuildContext context, int minutes) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: minutes ~/ 60 % 24, minute: minutes % 60),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

/// "Tue 22 Dec, 5:35 pm", "Today, 5:35 pm": when a reminder comes.
String reminderWhen(DateTime at, Day today) {
  final d = Day.of(at);
  final day = switch (d.difference(today)) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => shortDay(d),
  };
  return '$day, ${clockText(at.hour * 60 + at.minute)}';
}

/// More → Meal times (D-091): the usual time of each meal, whether
/// notifications are on, and the reminders coming up.
class MealTimesScreen extends ConsumerWidget {
  const MealTimesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final usual = ref.watch(usualMealTimesProvider).value;
    final reminders = ref.watch(mealRemindersProvider);
    final on = ref.watch(notificationsOnProvider).value ?? true;
    final today = ref.watch(logTodayProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Meal times & reminders')),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: InfoLine(
              'When you usually eat. Tap a time to change it.',
              title: 'Meal times & reminders',
              info:
                  'You get a reminder ${headsUp.inMinutes} minutes before '
                  "it's time to start cooking, and to prep ahead, thaw and "
                  'preheat.\n'
                  "To change one day's time, tap the calendar at the top of "
                  'Plan.',
            ),
          ),
          if (!on)
            ListTile(
              leading: Icon(
                Icons.notifications_off_outlined,
                color: theme.colorScheme.error,
              ),
              title: const Text('Notifications are off'),
              subtitle: const Text("Reminders can't show until they're on."),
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
          for (final slot in MealSlot.values)
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(slot.label),
              trailing: Text(
                usual == null ? '' : clockText(usual[slot]!),
                style: theme.textTheme.titleMedium,
              ),
              onTap: usual == null
                  ? null
                  : () async {
                      final m = await pickMinutes(context, usual[slot]!);
                      if (m == null) return;
                      await ref
                          .read(mealTimeRepositoryProvider)
                          .setUsual(slot, m);
                    },
            ),
          const Divider(height: 24),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text('Coming up', style: theme.textTheme.titleSmall),
          ),
          if (reminders != null && reminders.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'No reminders in the next $reminderDays days: nothing '
                'to cook on the plan.',
                style: muted,
              ),
            ),
          for (final r in reminders ?? const <MealReminder>[])
            ListTile(
              dense: true,
              leading: Icon(_iconOf(r.kind)),
              title: Text(r.title),
              subtitle: Text('${reminderWhen(r.at, today)} · ${r.body}'),
            ),
        ],
      ),
    );
  }
}

IconData _iconOf(ReminderKind k) => switch (k) {
  ReminderKind.start => Icons.soup_kitchen_outlined,
  ReminderKind.preheat => Icons.local_fire_department_outlined,
  ReminderKind.prepAhead => Icons.schedule_outlined,
  ReminderKind.thaw => Icons.ac_unit,
};

/// A meal's time on one day, from the Calendar: when it's eaten or when
/// cooking starts, reminders on or off, back to the usual time, and the
/// reminders it makes. Changes are saved as they're made.
class MealTimeSheet extends ConsumerWidget {
  const MealTimeSheet({
    super.key,
    required this.day,
    required this.slot,
    this.mealIds = const {},
  });

  final Day day;
  final MealSlot slot;

  /// The planned meals of [slot] on [day], whose reminders are listed.
  final Set<String> mealIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final usual = ref.watch(usualMealTimesProvider).value;
    final own = ref.watch(mealTimesProvider((day, day))).value;
    if (usual == null || own == null) {
      return const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final time = mealTimeOf(usual, own, day, slot);
    final repo = ref.read(mealTimeRepositoryProvider);
    final today = ref.watch(logTodayProvider);
    final reminders = [
      for (final r in ref.watch(mealRemindersProvider) ?? <MealReminder>[])
        if (mealIds.contains(r.mealId)) r,
    ];
    // When to start, from the recipes: also once the reminder has passed.
    final cook = cookMinutesOf(
      (ref.watch(dishesProvider((day, day))).value ?? const <ReminderDish>[])
          .where((d) => d.slot == slot && mealIds.contains(d.mealId)),
    );

    Future<void> save({MealTimeKind? kind, int? minutes, bool? remind}) =>
        repo.setTime(
          day,
          slot,
          kind: kind ?? time.kind,
          minutes: minutes ?? time.minutes,
          remind: remind ?? time.remind,
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${slot.label}, ${shortDay(day)}',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          SegmentedButton<MealTimeKind>(
            segments: const [
              ButtonSegment(value: MealTimeKind.eatAt, label: Text('Eat at')),
              ButtonSegment(
                value: MealTimeKind.startAt,
                label: Text('Start cooking at'),
              ),
            ],
            selected: {time.kind},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              final kind = s.single;
              if (kind == time.kind) return;
              // Keep the same meal: switching to "start at" starts the
              // recipe's time before eating; back to "eat at", the usual
              // time.
              final minutes = kind == MealTimeKind.startAt
                  ? max(0, time.minutes - cook)
                  : usual[slot]!;
              save(kind: kind, minutes: minutes);
            },
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(
              clockText(time.minutes),
              style: theme.textTheme.headlineSmall,
            ),
            subtitle: Text(time.usual ? 'Your usual time' : 'This day only'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () async {
              final m = await pickMinutes(context, time.minutes);
              if (m != null) await save(minutes: m);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me'),
            value: time.remind,
            onChanged: (on) => save(remind: on),
          ),
          if (!time.usual)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => repo.clearTime(day, slot),
                child: Text(
                  'Back to the usual time (${clockText(usual[slot]!)})',
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (reminders.isNotEmpty) ...[
            Text('Reminders', style: theme.textTheme.titleSmall),
            for (final r in reminders)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(_iconOf(r.kind)),
                title: Text(r.title),
                subtitle: Text('${reminderWhen(r.at, today)} · ${r.body}'),
              ),
          ] else if (mealIds.isNotEmpty && !day.isBefore(today))
            Text(
              time.remind
                  ? 'No reminders: nothing to cook here, or its time has '
                        'passed.'
                  : 'Reminders are off for this meal.',
              style: muted,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.tune),
              label: const Text('Usual meal times'),
              onPressed: () {
                Navigator.pop(context);
                context.push(Paths.mealTimes);
              },
            ),
          ),
        ],
      ),
    );
  }
}
