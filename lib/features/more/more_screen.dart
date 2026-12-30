import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/looks.dart';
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
    final user = ref.watch(accountUserProvider).value;
    final me = ref.watch(meProfileProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          // Signing in (5b, D-272): who, or "Not signed in".
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('Account'),
            subtitle: Text(
              user == null
                  ? 'Not signed in'
                  : [?me?.displayName, ?user.email].join(' · '),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.account),
          ),
          // The month calendar moved to the Plan tab's Month view (D-101).
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Meal times & reminders'),
            subtitle: const Text('When you eat, and when to start cooking'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.mealTimes),
          ),
          // Progress (3c, D-102, named in D-150): a page here.
          ListTile(
            leading: const Icon(Icons.show_chart),
            title: const Text('Progress'),
            subtitle: Text(
              weighIns == null || weighIns.isEmpty
                  ? 'Weight and nutrition over time'
                  : 'Last: ${weightText(weighIns.last.grams, unit)}, '
                        '${shortDay(weighIns.last.day)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.weight),
          ),
          // The owner's own foods (D-104) and food bought ready to eat
          // (D-180), as two tabs of one page (D-375).
          ListTile(
            leading: const Icon(Icons.egg_outlined),
            title: const Text('Foods'),
            subtitle: const Text(
              'Ingredients, takeout and ready-made food, with nutrition',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.foods),
          ),
          // Meals built from parts, for plans to fill in (D-105, D-415).
          ListTile(
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: const Text('Meal formulas'),
            subtitle: const Text(
              'Mix-and-match meals, like a sandwich and 3 sides',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.formulas),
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
          // How the app looks (D-430).
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Theme'),
            subtitle: Text(ref.watch(lookProvider).label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Paths.looks),
          ),
          // The owner's setting (D-064, D-065): on from the day it's
          // turned on; meals before then are never touched.
          SwitchListTile(
            secondary: const Icon(Icons.task_alt),
            title: const Text('Auto-mark meals as made'),
            subtitle: const Text(
              'After the day ends; also takes the food off the pantry',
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
            subtitle: Text('Coming soon', style: TextStyle(color: muted)),
          ),
        ],
      ),
    );
  }
}
