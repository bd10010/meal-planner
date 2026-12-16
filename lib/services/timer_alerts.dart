// The timers' notifications (1f, D-070). Per CLAUDE.md, only this service
// shows or schedules notifications; screens and repositories call it.
// `LocalTimerAlerts` (local_timer_alerts.dart) is the Android side; tests
// and a phone where the plugin fails to start use [NoTimerAlerts].

import '../domain/timers/cook_timer.dart';

abstract interface class TimerAlerts {
  /// Makes the notifications match [timers] at [now]: each running timer
  /// has a countdown showing and its alarm waiting for its end; a paused
  /// one has neither; a done one is left ringing; a timer that's gone has
  /// its notification taken away (which stops its ringing).
  Future<void> sync(List<CookTimer> timers, DateTime now);

  /// The ids of the timer notifications showing now, or null when that
  /// can't be known (notifications are off).
  Future<Set<int>?> showing();

  /// Whether Android lets the app show notifications.
  Future<bool> enabled();

  /// Android's "Allow notifications?". True if allowed.
  Future<bool> requestPermission();

  /// The app's notification settings, for when Android won't ask again.
  Future<void> openSettings();
}

/// Does nothing: widget tests, and a phone where notifications failed to
/// start (the timers still run in the app).
class NoTimerAlerts implements TimerAlerts {
  const NoTimerAlerts();

  @override
  Future<void> sync(List<CookTimer> timers, DateTime now) async {}

  @override
  Future<Set<int>?> showing() async => null;

  @override
  Future<bool> enabled() async => true;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> openSettings() async {}
}

/// The buttons on a timer's notification.
enum TimerButton {
  stop('stop', 'Stop'),
  plusMinute('plus1', '+1 min');

  const TimerButton(this.id, this.label);

  /// The notification action's id.
  final String id;
  final String label;

  static TimerButton? byId(String? id) =>
      values.where((b) => b.id == id).firstOrNull;
}
