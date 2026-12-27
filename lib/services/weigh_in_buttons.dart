// A weight typed into the weigh-in reminder (3c, D-102).
//
// As with the timers' buttons (timer_buttons.dart), this doesn't run in the
// app: the notification plugin starts a separate Flutter engine and calls
// [onWeighInButton] there, whether the app is open or not. So it opens its
// own connection to the database file, saves the weight, schedules the next
// reminders, then tells the app, if it's running, to read the weights again.

import 'dart:ui';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Day;

import '../data/db/database.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/weight_repository.dart';
import '../domain/body/trend.dart';
import '../domain/body/weight.dart';
import '../domain/planner/day.dart';
import 'timer_buttons.dart' show timersPortName;
import 'weigh_in_alerts.dart';

/// Sent to the app's port (the timers' one) when the weights changed.
const weightsChanged = 'weights';

Future<void> onWeighInButton(NotificationResponse r) async {
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase(
    driftDatabase(
      name: 'meal_planner',
      // The app may be writing at the same moment through its own
      // connection: wait for it rather than fail.
      native: DriftNativeOptions(
        setup: (raw) => raw.execute('PRAGMA busy_timeout = 5000'),
      ),
    ),
  );
  try {
    await saveTypedWeight(
      typed: r.input ?? '',
      answered: r.id,
      now: DateTime.now(),
      settings: SettingsRepository(db),
      weights: WeightRepository(db),
      alerts: LocalWeighInAlerts(FlutterLocalNotificationsPlugin()),
    );
  } on Object catch (e, st) {
    debugPrint('Weigh-in answer failed: $e\n$st');
  } finally {
    await db.close();
  }
  IsolateNameServer.lookupPortByName(timersPortName)?.send(weightsChanged);
}

/// Saves [typed] as today's weight and says so, or asks again when it
/// isn't a weight, in place of the [answered] notification; then schedules
/// the next days' reminders.
@visibleForTesting
Future<void> saveTypedWeight({
  required String typed,
  int? answered,
  required DateTime now,
  required SettingsRepository settings,
  required WeightRepository weights,
  required WeighInAlerts alerts,
}) async {
  final unit = await settings.unit();
  final grams = parseWeight(typed, unit);
  if (grams == null) {
    await alerts.askAgain(typed, unit, id: answered);
    return;
  }
  final today = Day.of(now);
  await weights.set(today, grams, source: WeightSource.notification);
  final change = weeklyChange(await weights.all(), today);
  await alerts.showSaved(
    weightText(grams, unit),
    change == null ? null : weeklyChangeText(change, unit),
    id: answered,
  );
  final minutes = await settings.weighInMinutes();
  await alerts.sync(
    minutes == null
        ? const []
        : weighInTimes(minutes: minutes, now: now, weighedToday: true),
    unit,
  );
}
