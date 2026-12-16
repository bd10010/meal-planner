import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/timers/cook_timer.dart';
import '../../domain/timers/step_times.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'timer_providers.dart';

/// Digits that don't shift as a countdown runs.
const tabularFigures = [FontFeature.tabularFigures()];

/// Rebuilds [builder] with the time now, several times a second while
/// [active] (a timer is running), so countdowns move. It only rebuilds when
/// the clock has moved: a widget test's fixed clock leaves it still.
class TimerTicker extends ConsumerStatefulWidget {
  const TimerTicker({super.key, required this.active, required this.builder});

  final bool active;
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  ConsumerState<TimerTicker> createState() => _TimerTickerState();
}

class _TimerTickerState extends ConsumerState<TimerTicker> {
  Timer? _tick;
  DateTime? _shown;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(TimerTicker old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    if (widget.active) {
      _tick ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (ref.read(clockProvider)() != _shown) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    _shown = now;
    return widget.builder(context, now);
  }
}

/// What a timer shows instead of its time once it's up.
const timesUp = "Time's up";

/// Starts a timer, says so with Undo, then makes sure it can ring: the
/// first time in a run of the app, Android is asked to allow notifications
/// (D-070). The timer starts first, since the time matters more.
Future<void> startTimerInteractive(
  BuildContext context, {
  required String label,
  required int seconds,
  String? detail,
  String? recipeId,
  String? stepId,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  final timers = container.read(timersProvider.notifier);
  final t = timers.start(
    label: label,
    seconds: seconds,
    detail: detail,
    recipeId: recipeId,
    stepId: stepId,
  );
  showSnackOn(
    messenger,
    'Started ${t.label} · ${formatSeconds(seconds)}',
    actionLabel: 'Undo',
    onAction: () => timers.remove(t.id),
  );
  await makeTimersRing(container, messenger);
}

/// Asks for notifications once per run of the app; after that (or if
/// Android won't ask), says they're off, with a way to turn them on.
Future<void> makeTimersRing(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
) async {
  final alerts = container.read(timerAlertsProvider);
  if (await alerts.enabled()) return;
  if (!container.read(notificationsAskedProvider)) {
    container.read(notificationsAskedProvider.notifier).mark();
    final allowed = await alerts.requestPermission();
    container.invalidate(notificationsOnProvider);
    if (allowed) {
      // The countdowns couldn't show until now.
      await container.read(timerRepositoryProvider).syncAlerts();
      return;
    }
  }
  showSnackOn(
    messenger,
    "Notifications are off, so timers can't ring",
    actionLabel: 'Turn on',
    onAction: alerts.openSettings,
  );
}

/// Whether Android lets timers notify (and so ring).
final notificationsOnProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(timerAlertsProvider).enabled(),
);

/// Whether Android has been asked to allow notifications in this run.
final notificationsAskedProvider = NotifierProvider<NotificationsAsked, bool>(
  NotificationsAsked.new,
);

class NotificationsAsked extends Notifier<bool> {
  @override
  bool build() => false;

  void mark() => state = true;
}

/// Opens the timers screen, unless it's already on top.
void openTimers(BuildContext context) => openTimersOn(GoRouter.of(context));

/// [openTimers] with the router itself (a notification's tap, `app.dart`).
/// The top page is read from the last match: a pushed page leaves the
/// match list's `uri` at the page under it, so a check on `uri` let a
/// second tap push Timers again (L-073).
void openTimersOn(GoRouter router) {
  final top = router.routerDelegate.currentConfiguration.lastOrNull;
  if (top?.matchedLocation != Paths.timers) router.push(Paths.timers);
}

/// The bar above the bottom tabs (and at the foot of the recipe page and
/// cook mode) while any timer exists: the one that finishes next, with
/// its time left; red with Stop when it's ringing. A tap opens the timers
/// screen (D-010, D-070).
class TimerBar extends ConsumerWidget {
  const TimerBar({super.key, this.bottomSafe = false});

  /// Keep clear of the phone's navigation bar (when nothing below does).
  final bool bottomSafe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(timersProvider);
    if (timers.isEmpty) return const SizedBox.shrink();
    return TimerTicker(
      active: timers.any((t) => t.isRunning),
      builder: (context, now) {
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final next = soonestFirst(timers, now).first;
        final done = next.isDone(now);
        final others = timers.length - 1;
        final fg = done ? scheme.onErrorContainer : scheme.onSecondaryContainer;
        return Material(
          color: done ? scheme.errorContainer : scheme.secondaryContainer,
          child: InkWell(
            onTap: () => openTimers(context),
            child: SafeArea(
              top: false,
              bottom: bottomSafe,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Row(
                    children: [
                      Icon(
                        done
                            ? Icons.alarm
                            : next.isPaused
                            ? Icons.pause_circle_outline
                            : Icons.timer_outlined,
                        color: fg,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          next.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyLarge?.copyWith(color: fg),
                        ),
                      ),
                      if (others > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            '+$others',
                            style: text.labelLarge?.copyWith(color: fg),
                          ),
                        ),
                      const SizedBox(width: 12),
                      Text(
                        done ? timesUp : formatCountdown(next.leftAt(now)),
                        style: text.titleMedium?.copyWith(
                          color: fg,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      if (done)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () => ref
                                .read(timersProvider.notifier)
                                .remove(next.id),
                            child: const Text('Stop'),
                          ),
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The times a recipe step offers: its own timer, else the times in its
/// text ("Simmer 20 to 25 minutes" → 20 min), each a chip. A tap starts
/// "Chili · step 3"; while that timer exists, its chip shows it counting
/// down and opens the timers screen instead (D-070).
class StepTimerChips extends ConsumerWidget {
  const StepTimerChips({
    super.key,
    required this.recipeId,
    required this.recipeTitle,
    required this.stepId,
    required this.number,
    required this.text,
    this.timerSeconds,
  });

  final String recipeId;
  final String recipeTitle;
  final String stepId;

  /// The step's number on the page (1-based).
  final int number;
  final String text;

  /// The step's own timer, if it has one.
  final int? timerSeconds;

  /// What the step offers.
  static List<int> timesOf(String text, int? timerSeconds) => [
    if (timerSeconds case final s?)
      s
    else
      for (final t in stepTimes(text)) t.seconds,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final times = timesOf(text, timerSeconds);
    if (times.isEmpty) return const SizedBox.shrink();
    final timers = ref.watch(timersProvider);
    final live = [
      for (final s in times)
        timers
            .where(
              (t) =>
                  t.recipeId == recipeId &&
                  t.stepId == stepId &&
                  t.seconds == s,
            )
            .firstOrNull,
    ];
    return TimerTicker(
      active: live.any((t) => t != null && t.isRunning),
      builder: (context, now) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (i, s) in times.indexed)
            live[i] == null
                ? ActionChip(
                    avatar: const Icon(Icons.timer_outlined),
                    label: Text(formatSeconds(s)),
                    tooltip: 'Start a ${formatSeconds(s)} timer',
                    onPressed: () => startTimerInteractive(
                      context,
                      label: '$recipeTitle · step $number',
                      seconds: s,
                      detail: text,
                      recipeId: recipeId,
                      stepId: stepId,
                    ),
                  )
                : _LiveChip(timer: live[i]!, now: now),
        ],
      ),
    );
  }
}

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.timer, required this.now});

  final CookTimer timer;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = timer.isDone(now);
    final left = formatCountdown(timer.leftAt(now));
    return ActionChip(
      avatar: Icon(
        done
            ? Icons.alarm
            : timer.isPaused
            ? Icons.pause
            : Icons.timer,
        color: done ? scheme.onErrorContainer : scheme.onPrimaryContainer,
      ),
      label: Text(
        done ? timesUp : (timer.isPaused ? 'Paused · $left' : left),
        style: TextStyle(
          fontFeatures: tabularFigures,
          color: done ? scheme.onErrorContainer : scheme.onPrimaryContainer,
        ),
      ),
      backgroundColor: done ? scheme.errorContainer : scheme.primaryContainer,
      side: BorderSide.none,
      tooltip: 'Open timers',
      onPressed: () => openTimers(context),
    );
  }
}

/// A timer chosen in [pickTimer].
typedef TimerChoice = ({
  String label,
  int seconds,
  String? detail,
  String? stepId,
});

/// One step's time, offered in [pickTimer].
typedef StepTimeChoice = ({
  int number,
  String stepId,
  String text,
  int seconds,
});

/// The steps' times, in order, for [pickTimer].
List<StepTimeChoice> stepTimeChoices(
  Iterable<({String id, String text, int? timerSeconds})> steps,
) => [
  for (final (i, s) in steps.indexed)
    for (final secs in StepTimerChips.timesOf(s.text, s.timerSeconds))
      (number: i + 1, stepId: s.id, text: s.text, seconds: secs),
];

/// The new-timer sheet: the recipe's steps with times (if [recipeTitle]),
/// then quick lengths and "Custom…". Without a recipe it asks for an
/// optional name first. Null if closed without choosing.
Future<TimerChoice?> pickTimer(
  BuildContext context, {
  String? recipeTitle,
  List<StepTimeChoice> steps = const [],
}) => showAppSheet<TimerChoice>(
  context,
  scrollControlled: true,
  builder: (_) => _TimerSheet(recipeTitle: recipeTitle, steps: steps),
);

const _quickMinutes = [1, 3, 5, 10, 15, 20, 30, 45, 60];

class _TimerSheet extends StatefulWidget {
  const _TimerSheet({required this.recipeTitle, required this.steps});

  final String? recipeTitle;
  final List<StepTimeChoice> steps;

  @override
  State<_TimerSheet> createState() => _TimerSheetState();
}

class _TimerSheetState extends State<_TimerSheet> {
  // The sheet owns its controller (L-023).
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _labelFor(int seconds) {
    final name = _name.text.trim();
    if (name.isNotEmpty) return name;
    return widget.recipeTitle ?? '${formatSeconds(seconds)} timer';
  }

  void _choose(int seconds) => Navigator.pop<TimerChoice>(context, (
    label: _labelFor(seconds),
    seconds: seconds,
    detail: null,
    stepId: null,
  ));

  Future<void> _custom() async {
    final text = await askText(
      context,
      title: 'Timer length',
      hint: 'Minutes',
      action: 'Start',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      suffix: 'min',
    );
    final minutes = double.tryParse(text?.replaceAll(',', '.') ?? '');
    if (minutes == null || minutes <= 0 || !mounted) return;
    _choose((minutes.clamp(0, 24 * 60) * 60).round().clamp(1, 24 * 3600));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = widget.recipeTitle;
    return Padding(
      // Keeps the name box above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SheetScaffold(
        title: title == null ? 'New timer' : 'Timer for $title',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title == null) ...[
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Name (optional)',
                  hintText: 'Rice',
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (widget.steps.isNotEmpty) ...[
              Text('From the steps', style: theme.textTheme.titleSmall),
              for (final s in widget.steps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 14,
                    child: Text(
                      '${s.number}',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  title: Text(formatSeconds(s.seconds)),
                  subtitle: Text(
                    s.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop<TimerChoice>(context, (
                    label: '$title · step ${s.number}',
                    seconds: s.seconds,
                    detail: s.text,
                    stepId: s.stepId,
                  )),
                ),
              const SizedBox(height: 8),
            ],
            Text('Quick timer', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in _quickMinutes)
                  ActionChip(
                    label: Text(formatMinutes(m)),
                    onPressed: () => _choose(m * 60),
                  ),
                ActionChip(label: const Text('Custom…'), onPressed: _custom),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
