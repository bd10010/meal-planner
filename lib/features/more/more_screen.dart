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
import '../../domain/body/weight.dart';
import '../weight/weight_providers.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(timersProvider);
    final countMade = ref.watch(autoMadeSinceProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final weighIns = ref.watch(weighInsProvider).value;
    final unit = ref.watch(weightUnitProvider).value ?? WeightUnit.lb;
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          // The month calendar moved to the Plan tab's Month view (D-101).
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Meal times'),
            subtitle: const Text(
              'When you eat, and reminders to start cooking',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.mealTimes),
          ),
          // Weight and graphs (3c, D-102): a page here, the owner's choice.
          ListTile(
            leading: const Icon(Icons.monitor_weight_outlined),
            title: const Text('Weight and graphs'),
            subtitle: Text(
              weighIns == null || weighIns.isEmpty
                  ? 'Your weight, calories and protein over time'
                  : 'Last: ${weightText(weighIns.last.grams, unit)}, '
                        '${shortDay(weighIns.last.day)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.weight),
          ),
          // The owner's own ingredients and their labels' numbers (D-104).
          ListTile(
            leading: const Icon(Icons.egg_alt_outlined),
            title: const Text('My ingredients'),
            subtitle: const Text('Your own foods, with their nutrition'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.ownFoods),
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
