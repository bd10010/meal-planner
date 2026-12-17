import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../plan/plan_format.dart';
import '../timers/timer_providers.dart';
import '../timers/timer_widgets.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(timersProvider);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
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
