// LocalTimerAlerts against a stand-in for the plugin's Android side
// (flutter_local_notifications 22.3.3, FlutterLocalNotificationsPlugin.java),
// as the Reminders app tests it. The stand-in answers only with the fields
// the Java code sends back: a showing notification comes back with its id
// and tag but no payload (Reminders' L-029); a waiting one with its payload.
// The app's own ring (packages/timer_ring, D-100) gets a stand-in too.

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/timers/cook_timer.dart';
import 'package:meal_planner/services/local_timer_alerts.dart';
import 'package:meal_planner/services/timer_buttons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late List<MethodCall> rings; // to the ring plugin
  Object? ringFails; // what the ring plugin throws, if anything
  late List<Map<String, Object?>> pending; // alarms waiting
  late List<Map<String, Object?>> active; // in the notification shade
  late bool enabled;
  Map<String, Object?>? launch;

  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    pending = [];
    active = [];
    enabled = true;
    launch = null;
    rings = [];
    ringFails = null;
    messenger.setMockMethodCallHandler(LocalTimerAlerts.ringChannel, (
      call,
    ) async {
      rings.add(call);
      if (ringFails != null) throw ringFails!;
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' || 'canScheduleExactNotifications' => true,
        'areNotificationsEnabled' => enabled,
        'pendingNotificationRequests' => pending,
        'getActiveNotifications' => active,
        'getNotificationAppLaunchDetails' => launch,
        _ => null,
      };
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(LocalTimerAlerts.ringChannel, null);
  });

  // Real time: the plugin refuses to schedule a moment already gone.
  final now = DateTime.now();
  CookTimer timer(int n, {int seconds = 600}) => CookTimer.start(
    id: timerIdFor(n),
    label: 'Chili · step 3',
    detail: 'Simmer 10 minutes',
    seconds: seconds,
    now: now,
  );

  Future<LocalTimerAlerts> alerts() async =>
      (await LocalTimerAlerts.create(onButton: onTimerButton)).alerts;

  Map<Object?, Object?> details(MethodCall c) =>
      (c.arguments as Map)['platformSpecifics'] as Map;
  List<(Object?, Object?, Object?)> buttons(MethodCall c) => [
    for (final a in (details(c)['actions'] as List).cast<Map>())
      (a['id'], a['title'], a['cancelNotification']),
  ];
  Iterable<MethodCall> named(String method) =>
      calls.where((c) => c.method == method);

  test('a running timer: a quiet countdown now, and its alarm set for its '
      'end, under the same id and tag so the alarm takes its place', () async {
    final a = await alerts();
    final t = timer(1);
    calls.clear();
    await a.sync([t], now);

    final show = named('show').single;
    final schedule = named('zonedSchedule').single;
    for (final c in [show, schedule]) {
      expect((c.arguments as Map)['id'], t.id);
      expect(details(c)['tag'], LocalTimerAlerts.tag);
      expect(timerIdOfPayload((c.arguments as Map)['payload'] as String), t.id);
      // The buttons run in the plugin's own engine, without opening the app.
      for (final b in (details(c)['actions'] as List).cast<Map>()) {
        expect(b['showsUserInterface'], isFalse);
      }
    }

    final countdown = details(show);
    expect(countdown['channelId'], 'timer_countdown');
    expect(countdown['usesChronometer'], isTrue);
    expect(countdown['chronometerCountDown'], isTrue);
    expect(countdown['when'], t.endsAt!.millisecondsSinceEpoch);
    expect(countdown['ongoing'], isTrue);
    expect(buttons(show), [
      ('plus1', '+1 min', false),
      ('stop', 'Cancel', true),
    ]);

    final alarm = details(schedule);
    expect(alarm['channelId'], 'timer_done');
    expect(alarm['scheduleMode'], 'alarmClock');
    // Silent itself: the app's ring plays the sound (D-100).
    expect(alarm['playSound'], isFalse);
    expect(alarm['enableVibration'], isFalse);
    expect(alarm['additionalFlags'], isNull);
    expect(alarm['ongoing'], isTrue);
    expect(alarm['autoCancel'], isFalse);
    expect(buttons(schedule), [
      ('stop', 'Stop', true),
      ('plus1', '+1 min', true),
    ]);
    final at = DateTime.parse(
      (schedule.arguments as Map)['scheduledDateTimeISO8601'] as String,
    );
    expect(at.isAtSameMomentAs(t.endsAt!), isTrue);

    // The ring is set for the same moment, watching that notification.
    expect(rings.single.method, 'schedule');
    expect(rings.single.arguments, {
      'id': t.id,
      'at': t.endsAt!.millisecondsSinceEpoch,
      'channel': 'timer_done',
      'tag': 'timer',
    });
  });

  test('a ring that fails, or no ring plugin, still leaves the countdown '
      'and the alarm set', () async {
    final a = await alerts();
    ringFails = PlatformException(code: 'x');
    await a.sync([timer(1)], now);
    expect(named('zonedSchedule'), hasLength(1));

    messenger.setMockMethodCallHandler(LocalTimerAlerts.ringChannel, null);
    await a.sync([timer(2)], now);
    expect(named('zonedSchedule'), hasLength(2));
  });

  test('nothing changed: nothing is made again; a moved end (+1 min) or a '
      'countdown no longer showing makes both again', () async {
    final a = await alerts();
    final t = timer(1);
    await a.sync([t], now);
    final payload = (named('show').single.arguments as Map)['payload'];
    pending.add({'id': t.id, 'title': t.label, 'body': '', 'payload': payload});
    active.add({'id': t.id, 'channelId': 'timer_countdown', 'tag': 'timer'});

    calls.clear();
    await a.sync([t], now);
    expect(named('show'), isEmpty);
    expect(named('zonedSchedule'), isEmpty);

    rings.clear();
    final later = t.plus(now);
    await a.sync([later], now);
    expect(named('show'), hasLength(1));
    expect(named('zonedSchedule'), hasLength(1));
    expect(
      (rings.single.arguments as Map)['at'],
      later.endsAt!.millisecondsSinceEpoch,
    );

    // Notifications were only just allowed: the alarm waits, but nothing
    // shows yet.
    calls.clear();
    active.clear();
    await a.sync([t], now);
    expect(named('show'), hasLength(1));
  });

  test("paused or gone: its countdown and waiting alarm are cancelled by id "
      'and tag; a ringing one is left ringing', () async {
    final a = await alerts();
    final paused = timer(1).pause(now);
    final ringing = timer(2, seconds: 60);
    final gone = timer(3);
    pending.add({'id': paused.id, 'payload': 'timer:${paused.id}:1'});
    for (final t in [paused, ringing, gone]) {
      active.add({'id': t.id, 'channelId': 'x', 'tag': 'timer'});
    }
    // Another app notification with the same id but no timer tag.
    active.add({'id': timerIdFor(9), 'channelId': 'x', 'tag': null});

    calls.clear();
    rings.clear();
    await a.sync([paused, ringing], now.add(const Duration(minutes: 2)));
    expect(
      [for (final c in named('cancel')) c.arguments],
      [
        {'id': paused.id, 'tag': 'timer'},
        {'id': gone.id, 'tag': 'timer'},
      ],
    );
    expect(named('show'), isEmpty);
    // Their rings too; the ringing one's ring goes on while it shows.
    expect([for (final c in rings) c.method], ['cancel', 'cancel']);
    expect(
      [for (final c in rings) c.arguments],
      [
        {'id': paused.id},
        {'id': gone.id},
      ],
    );
  });

  test('a timer ending this very moment rings a second from now, instead '
      'of the plugin refusing a time already gone', () async {
    final a = await alerts();
    final t = CookTimer.start(
      id: timerIdFor(1),
      label: 'Tea',
      seconds: 1,
      now: DateTime.now().subtract(const Duration(seconds: 1)),
    );
    // The app's clock says it isn't done yet; the real clock has passed it.
    await a.sync([t], t.endsAt!.subtract(const Duration(milliseconds: 1)));
    final at = DateTime.parse(
      (named('zonedSchedule').single.arguments
              as Map)['scheduledDateTimeISO8601']
          as String,
    );
    expect(at.isAfter(DateTime.now()), isTrue);
  });

  test('showing: the timer notifications on screen, by id; unknown (null) '
      'when notifications are off', () async {
    final a = await alerts();
    active.addAll([
      {'id': timerIdFor(1), 'channelId': 'timer_done', 'tag': 'timer'},
      {'id': 5, 'channelId': 'other', 'tag': null},
    ]);
    expect(await a.showing(), {timerIdFor(1)});
    enabled = false;
    expect(await a.showing(), isNull);
  });

  test('initialize hands Android the button handler, so a tap can find it '
      "in the plugin's own engine", () async {
    await alerts();
    final args = named('initialize').single.arguments as Map;
    expect(args['dispatcher_handle'], isA<int>());
    expect(args['callback_handle'], isA<int>());
    // Both channels exist before anything is shown; the alarm channel is
    // silent (D-100), and the one before it, which rang itself, is gone.
    expect(
      [for (final c in named('createNotificationChannel')) c.arguments],
      [
        containsPair('id', 'timer_countdown'),
        allOf(
          containsPair('id', 'timer_done'),
          containsPair('playSound', false),
          containsPair('enableVibration', false),
          containsPair('importance', Importance.max.value),
        ),
      ],
    );
    expect(named('deleteNotificationChannel').single.arguments, 'timer_alarm');
  });

  test("a tap on a timer's notification that started the app says so; "
      "another notification's doesn't", () async {
    Map<String, Object?> launchedBy(String payload) => {
      'notificationLaunchedApp': true,
      'notificationResponse': {
        'notificationId': 1,
        'actionId': null,
        'input': null,
        'payload': payload,
        'notificationResponseType': 0,
      },
    };
    launch = launchedBy('timer:${timerIdFor(1)}:123');
    expect(
      (await LocalTimerAlerts.create(onButton: onTimerButton)).openedFromTimer,
      isTrue,
    );
    launch = launchedBy('something else');
    expect(
      (await LocalTimerAlerts.create(onButton: onTimerButton)).openedFromTimer,
      isFalse,
    );
    launch = null;
    expect(
      (await LocalTimerAlerts.create(onButton: onTimerButton)).openedFromTimer,
      isFalse,
    );
  });

  test('payloads: only a timer payload gives an id', () {
    expect(timerIdOfPayload('timer:${timerIdFor(2)}:99'), timerIdFor(2));
    expect(timerIdOfPayload(null), isNull);
    expect(timerIdOfPayload(''), isNull);
    expect(timerIdOfPayload('timer:x:1'), isNull);
    expect(timerIdOfPayload('reminder:5:1'), isNull);
  });
}
