// Every notification button's taps come here, in the notification plugin's
// own Flutter engine (see timer_buttons.dart): the weigh-in reminder's
// "Enter weight" (D-102), or a timer's Stop and +1 min (D-070).

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'timer_buttons.dart';
import 'weigh_in_alerts.dart';
import 'weigh_in_buttons.dart';

/// Where the plugin calls a tap on a button (`LocalTimerAlerts.create`).
@pragma('vm:entry-point')
void onNotificationButton(NotificationResponse r) {
  if (r.actionId == LocalWeighInAlerts.actionId) {
    onWeighInButton(r);
  } else {
    onTimerButton(r);
  }
}
