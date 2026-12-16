import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/timers/cook_timer.dart';
import '../common/snack.dart';
import 'timer_providers.dart';
import 'timer_widgets.dart';

/// Every timer, the one finishing next on top (D-010): pause or resume,
/// +1 min, reset, cancel (with Undo); a ringing one turns red with Stop.
/// "New timer" starts a named or quick one.
class TimersScreen extends ConsumerStatefulWidget {
  const TimersScreen({super.key});

  @override
  ConsumerState<TimersScreen> createState() => _TimersScreenState();
}

class _TimersScreenState extends ConsumerState<TimersScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Notifications may have been turned on in Android's settings meanwhile.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(notificationsOnProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _newTimer() async {
    final choice = await pickTimer(context);
    if (choice == null || !mounted) return;
    await startTimerInteractive(
      context,
      label: choice.label,
      seconds: choice.seconds,
    );
  }

  void _cancel(CookTimer t) {
    final timers = ref.read(timersProvider.notifier);
    final removed = timers.remove(t.id);
    if (removed == null) return;
    showSnack(
      context,
      'Cancelled ${t.label}',
      actionLabel: 'Undo',
      onAction: () => timers.restore(removed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timers = ref.watch(timersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Timers')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newTimer,
        icon: const Icon(Icons.add),
        label: const Text('New timer'),
      ),
      body: Column(
        children: [
          const _NotificationsOff(),
          Expanded(
            child: timers.isEmpty
                ? const _Empty()
                : TimerTicker(
                    active: timers.any((t) => t.isRunning),
                    builder: (context, now) => ListView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        8,
                        16,
                        // Room for the button, and the phone's bar.
                        96 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        for (final t in soonestFirst(timers, now))
                          _TimerCard(
                            key: ValueKey(t.id),
                            timer: t,
                            now: now,
                            onCancel: () => _cancel(t),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TimerCard extends ConsumerWidget {
  const _TimerCard({
    super.key,
    required this.timer,
    required this.now,
    required this.onCancel,
  });

  final CookTimer timer;
  final DateTime now;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = timer;
    final timers = ref.read(timersProvider.notifier);
    final done = t.isDone(now);
    final fg = done ? scheme.onErrorContainer : scheme.onSurface;
    final muted = done ? scheme.onErrorContainer : scheme.onSurfaceVariant;
    final atStart = t.isPaused && t.leftMs == t.seconds * 1000;

    return Card(
      color: done ? scheme.errorContainer : null,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.label,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: fg,
                          ),
                        ),
                        if (t.detail case final d?)
                          Text(
                            d,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!done)
                  IconButton(
                    tooltip: 'Cancel timer',
                    icon: const Icon(Icons.close),
                    onPressed: onCancel,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      done ? timesUp : formatCountdown(t.leftAt(now)),
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: done
                            ? fg
                            : t.isPaused
                            ? scheme.onSurfaceVariant
                            : scheme.primary,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                  if (done)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.error,
                        foregroundColor: scheme.onError,
                      ),
                      onPressed: () => timers.remove(t.id),
                      child: const Text('Stop'),
                    )
                  else if (t.isPaused)
                    IconButton.filled(
                      tooltip: 'Resume',
                      iconSize: 32,
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => timers.resume(t.id),
                    )
                  else
                    IconButton.filledTonal(
                      tooltip: 'Pause',
                      iconSize: 32,
                      icon: const Icon(Icons.pause),
                      onPressed: () => timers.pause(t.id),
                    ),
                ],
              ),
            ),
            if (t.isPaused && !done)
              Text(
                'Paused',
                style: theme.textTheme.labelMedium?.copyWith(color: muted),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 12),
              child: LinearProgressIndicator(
                value: t.progressAt(now),
                color: done ? scheme.error : null,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('1 min'),
                  style: TextButton.styleFrom(
                    foregroundColor: done ? fg : null,
                  ),
                  onPressed: () => timers.plusMinute(t.id),
                ),
                if (!done && !atStart)
                  TextButton.icon(
                    icon: const Icon(Icons.replay),
                    label: const Text('Reset'),
                    onPressed: () => timers.reset(t.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text('No timers running', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              "Start one with New timer, or tap a step's time on a recipe. "
              'Several can run at once.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Notifications are off, so timers can't ring." with Turn on, while
/// Android doesn't let the app notify.
class _NotificationsOff extends ConsumerWidget {
  const _NotificationsOff();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(notificationsOnProvider).value != false) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              Icons.notifications_off_outlined,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Notifications are off, so timers can't ring.",
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            TextButton(
              onPressed: () async {
                final container = ProviderScope.containerOf(context);
                final alerts = container.read(timerAlertsProvider);
                if (!container.read(notificationsAskedProvider)) {
                  container.read(notificationsAskedProvider.notifier).mark();
                  if (await alerts.requestPermission()) {
                    container.invalidate(notificationsOnProvider);
                    await container.read(timerRepositoryProvider).syncAlerts();
                    return;
                  }
                }
                await alerts.openSettings();
              },
              child: const Text('Turn on'),
            ),
          ],
        ),
      ),
    );
  }
}
