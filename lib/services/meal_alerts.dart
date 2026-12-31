// Meal reminders' notifications (D-091): start cooking, preheat, prep
// ahead, thaw. Per CLAUDE.md, only this service schedules them; the app
// hands it the reminders it wants (`mealRemindersProvider`).
// `LocalMealAlerts` is the Android side; tests and a phone where the
// plugin fails to start use [NoMealAlerts].

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminders/meal_reminders.dart';

abstract interface class MealAlerts {
  /// Makes the scheduled reminders exactly [reminders] (all after now):
  /// new ones are scheduled, changed ones moved, ones no longer wanted
  /// cancelled.
  Future<void> sync(List<MealReminder> reminders);
}

class NoMealAlerts implements MealAlerts {
  const NoMealAlerts();

  @override
  Future<void> sync(List<MealReminder> reminders) async {}
}

/// The recipe id in a meal reminder's payload; null for any other
/// notification, or a reminder without a recipe.
String? recipeIdOfMealPayload(String? payload) {
  final parts = payload?.split('|');
  if (parts == null || parts.length != 4 || parts[0] != 'meal') return null;
  return parts[1].isEmpty ? null : parts[1];
}

class LocalMealAlerts implements MealAlerts {
  /// The plugin must already be initialized (`LocalTimerAlerts.create`
  /// does it, and routes taps: a reminder's opens its recipe).
  LocalMealAlerts(this._plugin)
    : _android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  final FlutterLocalNotificationsPlugin _plugin;
  final AndroidFlutterLocalNotificationsPlugin? _android;
  bool _exact = true;
  bool _ready = false;

  static const tag = 'meal';

  /// iOS keeps only the 64 soonest notifications an app has waiting, and
  /// drops the rest without a word. This leaves room for the weigh-ins and
  /// timers. The rest are set as the app is opened again (D-470).
  static const iosLimit = 40;

  static const _channel = AndroidNotificationChannel(
    'meal_reminders',
    'Meal reminders',
    description: 'When to start cooking, preheat, prep ahead or thaw',
    importance: Importance.high,
  );

  Future<void> _setUp() async {
    if (_ready) return;
    await _android?.createNotificationChannel(_channel);
    _exact = await _android?.canScheduleExactNotifications() ?? true;
    _ready = true;
  }

  /// What it's set for: a reminder whose time or words changed is made
  /// again.
  static String _payload(MealReminder r) =>
      'meal|${r.recipeId ?? ''}|${r.key}|'
      '${r.at.millisecondsSinceEpoch}:${r.title.hashCode}:${r.body.hashCode}';

  /// One sync at a time: the plan can change twice in a moment.
  Future<void> _last = Future.value();

  @override
  Future<void> sync(List<MealReminder> reminders) =>
      _last = _last.then((_) => _sync(reminders)).catchError((Object e) {
        debugPrint('Meal reminders: $e');
      });

  Future<void> _sync(List<MealReminder> all) async {
    await _setUp();
    final reminders = defaultTargetPlatform == TargetPlatform.iOS
        ? ([
            ...all,
          ]..sort((a, b) => a.at.compareTo(b.at))).take(iosLimit).toList()
        : all;
    final waiting = {
      for (final r in await _plugin.pendingNotificationRequests())
        if (r.payload?.startsWith('meal|') ?? false) r.id: r.payload,
    };
    final wanted = {for (final r in reminders) r.notificationId: r};
    for (final id in waiting.keys) {
      if (!wanted.containsKey(id)) await _plugin.cancel(id: id, tag: tag);
    }
    final soonest = DateTime.now().add(const Duration(seconds: 5));
    for (final r in reminders) {
      final payload = _payload(r);
      if (waiting[r.notificationId] == payload) continue;
      if (!r.at.isAfter(soonest)) continue;
      await _plugin.zonedSchedule(
        id: r.notificationId,
        title: r.title,
        body: r.body,
        // The moment itself, as the timers do (D-070).
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            icon: 'ic_stat_timer',
            tag: tag,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(r.body),
            when: r.at.millisecondsSinceEpoch,
            showWhen: true,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: _exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }
}
