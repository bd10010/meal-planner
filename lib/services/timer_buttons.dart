// A timer notification's buttons: Stop (Cancel while it runs) and +1 min
// (1f, D-070).
//
// A tap doesn't run in the app. The notification plugin starts a separate
// Flutter engine in the app's process and calls [onTimerButton] there,
// whether the app is open or not (the Reminders app's L-031). So the tap
// changes the timers file itself, through the same repository the app uses,
// makes the notifications match, then tells the app, if it's running, to
// read the file again.
//
// The plugin closes the tapped notification itself (which stops a ringing
// alarm) before any of this runs.

import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

import '../data/timers/timer_repository.dart';
import 'local_timer_alerts.dart';
import 'timer_alerts.dart';

/// The name the running app's "read the timers again" port goes by. Every
/// Flutter engine in the app's process shares one Dart VM, so a name the
/// app registers can be looked up from the button's engine.
const timersPortName = 'meal_planner/timers';

/// The message sent to that port.
const timersReload = 'reload';

/// Where the plugin calls a tap on a button (`LocalTimerAlerts.create`).
@pragma('vm:entry-point')
void onTimerButton(NotificationResponse r) =>
    _oneAtATime(() => _inBackground(r));

/// The plugin hands each tap over without waiting for the one before
/// (Reminders' L-031), so taps run in turn.
Future<void> _oneAtATime(Future<void> Function() work) =>
    _taps = _taps.then((_) => work()).catchError((Object e, StackTrace st) {
      debugPrint('Timer button failed: $e\n$st');
    });

Future<void> _taps = Future.value();

Future<void> _inBackground(NotificationResponse r) async {
  // The plugin's engine doesn't register Dart plugins: path_provider and
  // the notification plugin's own Dart side need it.
  DartPluginRegistrant.ensureInitialized();
  final button = TimerButton.byId(r.actionId);
  final id = timerIdOfPayload(r.payload);
  if (button == null || id == null) return;
  final docs = await getApplicationDocumentsDirectory();
  final repo = TimerRepository(
    FileTimerStore(docs),
    await LocalTimerAlerts.background(),
  );
  repo.press(button, id);
  await repo.settled;
  IsolateNameServer.lookupPortByName(timersPortName)?.send(timersReload);
}
