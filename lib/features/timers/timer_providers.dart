import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/timers/timer_repository.dart';
import '../../domain/timers/cook_timer.dart';
import '../../services/timer_alerts.dart';

/// Where the timers are kept: `timers.json` in the documents folder (D-070).
final timerStoreProvider = Provider<TimerStore>(
  (ref) => FileTimerStore(ref.watch(documentsDirProvider)),
);

/// The timers' notifications. `main()` overrides it with the Android one
/// (`LocalTimerAlerts`); widget tests keep this one, or a fake.
final timerAlertsProvider = Provider<TimerAlerts>(
  (ref) => const NoTimerAlerts(),
);

final timerRepositoryProvider = Provider<TimerRepository>(
  (ref) => TimerRepository(
    ref.watch(timerStoreProvider),
    ref.watch(timerAlertsProvider),
    now: ref.watch(clockProvider),
  ),
);

/// The timers, in the order they were started (screens sort them with
/// `soonestFirst`). Every change goes through the repository, which saves
/// it and updates the notifications.
final timersProvider = NotifierProvider<Timers, List<CookTimer>>(Timers.new);

class Timers extends Notifier<List<CookTimer>> {
  @override
  List<CookTimer> build() => ref.watch(timerRepositoryProvider).load();

  TimerRepository get _repo => ref.read(timerRepositoryProvider);

  CookTimer start({
    required String label,
    required int seconds,
    String? detail,
    String? recipeId,
    String? stepId,
  }) {
    final t = _repo.start(
      label: label,
      seconds: seconds,
      detail: detail,
      recipeId: recipeId,
      stepId: stepId,
    );
    state = _repo.load();
    return t;
  }

  void pause(int id) => state = _repo.pause(id);
  void resume(int id) => state = _repo.resume(id);
  void plusMinute(int id) => state = _repo.plusMinute(id);
  void reset(int id) => state = _repo.reset(id);

  /// Stop or cancel; returns the timer, for Undo.
  CookTimer? remove(int id) {
    final t = _repo.remove(id);
    state = _repo.load();
    return t;
  }

  void restore(CookTimer t) => state = _repo.restore(t);

  /// A notification's button changed the file (D-070).
  void reload() => state = _repo.load();

  /// When the app starts or comes back to the front: timers that rang and
  /// were dealt with from the notification go, and the notifications are
  /// made to match.
  Future<void> refresh() async {
    final showing = await ref.read(timerAlertsProvider).showing();
    state = _repo.tidy(showing);
  }
}

/// Bumped to ask the app to open the timers screen: a tap on a timer's
/// notification (`main.dart`).
final openTimersRequestProvider = NotifierProvider<OpenTimersRequest, int>(
  OpenTimersRequest.new,
);

class OpenTimersRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}
