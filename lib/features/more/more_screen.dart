import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../pantry/pantry_providers.dart';
import '../plan/plan_format.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(timersProvider);
    final countMade = ref.watch(autoMadeSinceProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          // Here for now; the owner may move every tab into a side menu
          // later (D-090).
          ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Calendar'),
            subtitle: const Text('What you ate each day, with calories'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.calendar),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Meal times'),
            subtitle: const Text(
              'When you eat, and reminders to start cooking',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.mealTimes),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Timers'),
            subtitle: Text(
              timers.isEmpty
                  ? 'Kitchen timers, several at once'
                  : plural(timers.length, 'timer'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openTimers(context),
          ),
          // The owner's setting (D-064, D-065): on from the day it's
          // turned on; meals before then are never touched.
          SwitchListTile(
            secondary: const Icon(Icons.task_alt),
            title: const Text('Count meals as made'),
            subtitle: const Text(
              "When a meal's day is over, it counts as made unless you mark "
              'it Skipped, and its food comes off the pantry. Only from today '
              'on.',
            ),
            value: countMade.value != null,
            onChanged: countMade.hasValue
                ? (on) => ref
                      .read(settingsRepositoryProvider)
                      .setAutoMadeSince(
                        on ? Day.of(ref.read(clockProvider)()) : null,
                      )
                : null,
          ),
          ListTile(
            enabled: false,
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Backup'),
            subtitle: Text('Coming in 1g', style: TextStyle(color: muted)),
          ),
        ],
      ),
    );
  }
}
