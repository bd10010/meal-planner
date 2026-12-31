// The notification services on an iPhone (D-470), against a stand-in for the
// plugin's iOS side (flutter_local_notifications 22.3.3,
// FlutterLocalNotificationsPlugin.m).

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Day;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/body/weight.dart';
import 'package:meal_planner/domain/reminders/meal_reminders.dart';
import 'package:meal_planner/domain/timers/cook_timer.dart';
import 'package:meal_planner/services/local_timer_alerts.dart';
import 'package:meal_planner/services/meal_alerts.dart';
import 'package:meal_planner/services/notification_buttons.dart';
import 'package:meal_planner/services/weigh_in_alerts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late List<Map<String, Object?>> pending;
  late bool allowed;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    pending = [];
    allowed = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final args = call.arguments;
      if (call.method == 'zonedSchedule') {
        pending.add({'id': args['id'], 'payload': args['payload']});
      } else if (call.method == 'cancel') {
        pending.removeWhere((p) => p['id'] == args);
      }
      return switch (call.method) {
        'initialize' || 'requestPermissions' => allowed,
        'checkPermissions' => {
          'isEnabled': allowed,
          'isSoundEnabled': allowed,
          'isAlertEnabled': allowed,
          'isBadgeEnabled': false,
          'isProvisionalEnabled': false,
          'isCriticalEnabled': false,
          'isProvidesAppNotificationSettingsEnabled': false,
          'isCarPlayEnabled': false,
        },
        'pendingNotificationRequests' => [...pending],
        'getActiveNotifications' => const <Map<String, Object?>>[],
        _ => null,
      };
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  final now = DateTime.now();
  CookTimer timer(int n, {int seconds = 600}) => CookTimer.start(
    id: timerIdFor(n),
    label: 'Chili · step 3',
    seconds: seconds,
    now: now,
  );
  Future<LocalTimerAlerts> alerts() async => (await LocalTimerAlerts.create(
    onButton: onNotificationButton,
    iosCategories: [LocalWeighInAlerts.iosCategory],
  )).alerts;
  Map<Object?, Object?> args(MethodCall c) => c.arguments as Map;
  Iterable<MethodCall> named(String method) =>
      calls.where((c) => c.method == method);

  test('starts without asking to allow notifications, and names the buttons '
      'of every notification', () async {
    await alerts();
    final init = args(named('initialize').single);
    expect(init['requestAlertPermission'], isFalse);
    expect(init['requestSoundPermission'], isFalse);
    expect(init['requestBadgePermission'], isFalse);
    final categories = (init['notificationCategories'] as List).cast<Map>();
    expect(
      {
        for (final c in categories)
          c['identifier']: [
            for (final a in (c['actions'] as List).cast<Map>())
              (a['identifier'], a['title'], a['type']),
          ],
      },
      {
        'timer': [('stop', 'Stop', 'plain'), ('plus1', '+1 min', 'plain')],
        'weigh_in': [('weigh_in', 'Enter weight', 'text')],
      },
    );
  });

  test('a running timer has its alert waiting and nothing showing; set once, '
      'moved when its end moves, gone when paused', () async {
    final a = await alerts();
    final t = timer(1);
    await a.sync([t], now);
    await a.sync([t], now);
    expect(named('show'), isEmpty);
    final schedule = args(named('zonedSchedule').single);
    expect(schedule['id'], t.id);
    expect(
      (schedule['platformSpecifics'] as Map)['categoryIdentifier'],
      'timer',
    );
    expect(
      DateTime.parse(
        schedule['scheduledDateTimeISO8601'] as String,
      ).isAtSameMomentAs(t.endsAt!),
      isTrue,
    );

    await a.sync([t.plus(now)], now);
    expect(named('zonedSchedule'), hasLength(2));

    await a.sync([t.pause(now)], now);
    expect(pending, isEmpty);
  });

  test(
    'what shows is never known, so a finished timer waits for Stop',
    () async {
      final a = await alerts();
      expect(await a.enabled(), isTrue);
      expect(await a.showing(), isNull);
      allowed = false;
      expect(await a.enabled(), isFalse);
      expect(await a.requestPermission(), isFalse);
    },
  );

  test('meal reminders: the 40 soonest, whatever order they come in', () async {
    await alerts();
    final reminders = [
      for (var i = 60; i > 0; i--)
        MealReminder(
          kind: ReminderKind.values.first,
          at: now.add(Duration(hours: i)),
          title: 'Reminder $i',
          body: 'b',
          mealId: 'm$i',
        ),
    ];
    final meals = LocalMealAlerts(FlutterLocalNotificationsPlugin());
    await meals.sync(reminders);
    expect(
      [for (final c in named('zonedSchedule')) args(c)['title']],
      [for (var i = 1; i <= LocalMealAlerts.iosLimit; i++) 'Reminder $i'],
    );
  });

  test('the weigh-in reminder can be answered on an iPhone too', () async {
    await alerts();
    final weighIns = LocalWeighInAlerts(FlutterLocalNotificationsPlugin());
    await weighIns.sync([now.add(const Duration(hours: 1))], WeightUnit.lb);
    final schedule = args(named('zonedSchedule').single);
    expect(
      (schedule['platformSpecifics'] as Map)['categoryIdentifier'],
      'weigh_in',
    );
  });
}
