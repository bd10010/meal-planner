// The daily weigh-in reminder (3c, D-102). Only this service schedules or
// shows it (CLAUDE.md). Its "Enter weight" button takes the number inside
// the notification; the answer is handled in `weigh_in_buttons.dart`.
// Tests and a phone where the plugin fails to start use [NoWeighInAlerts].

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Day;
import 'package:timezone/timezone.dart' as tz;

import '../domain/body/weight.dart';
import '../domain/planner/day.dart';

abstract interface class WeighInAlerts {
  /// Makes the scheduled reminders exactly one at each of [times], asking
  /// for the weight in [unit].
  Future<void> sync(List<DateTime> times, WeightUnit unit);

  /// The reminder again, now, after [typed] couldn't be read. It takes
  /// the place of the answered one, notification [id] (today's if null).
  Future<void> askAgain(String typed, WeightUnit unit, {int? id});

  /// "Saved: 172.4 lb" for a moment, with the change a week, if known, in
  /// place of the answered notification [id] (today's if null).
  Future<void> showSaved(String weight, String? change, {int? id});
}

class NoWeighInAlerts implements WeighInAlerts {
  const NoWeighInAlerts();

  @override
  Future<void> sync(List<DateTime> times, WeightUnit unit) async {}

  @override
  Future<void> askAgain(String typed, WeightUnit unit, {int? id}) async {}

  @override
  Future<void> showSaved(String weight, String? change, {int? id}) async {}
}

/// Whether [payload] is a weigh-in reminder's.
bool isWeighInPayload(String? payload) =>
    payload?.startsWith(LocalWeighInAlerts.payloadPrefix) ?? false;

class LocalWeighInAlerts implements WeighInAlerts {
  /// The plugin must already be set up on the Android side
  /// (`LocalTimerAlerts.create`, which also routes a tap on the
  /// notification: it opens the Weight page).
  LocalWeighInAlerts(this._plugin)
    : _android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  final FlutterLocalNotificationsPlugin _plugin;
  final AndroidFlutterLocalNotificationsPlugin? _android;
  bool _exact = true;
  bool _ready = false;

  static const tag = 'weigh';
  static const payloadPrefix = 'weigh|';

  /// The button that takes the weight.
  static const actionId = 'weigh_in';

  /// The reminder's button on an iPhone, for [LocalTimerAlerts.create]
  /// (`iosCategories`). iOS fixes its words when the app starts, so they
  /// don't say the unit.
  static final iosCategory = DarwinNotificationCategory(
    'weigh_in',
    actions: [
      DarwinNotificationAction.text(
        actionId,
        'Enter weight',
        buttonTitle: 'Save',
        placeholder: "Today's weight",
      ),
    ],
  );

  static final _iosDetails = DarwinNotificationDetails(
    categoryIdentifier: iosCategory.identifier,
  );

  static const _channel = AndroidNotificationChannel(
    'weigh_in',
    'Weigh-in reminder',
    description: "Asks for today's weight; you can type it in the notification",
    importance: Importance.defaultImportance,
  );

  static const _savedChannel = AndroidNotificationChannel(
    'weigh_in_saved',
    'Weight saved',
    description: 'Says a weight typed in a notification was saved',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
    showBadge: false,
  );

  Future<void> _setUp() async {
    if (_ready) return;
    await _android?.createNotificationChannel(_channel);
    await _android?.createNotificationChannel(_savedChannel);
    _exact = await _android?.canScheduleExactNotifications() ?? true;
    _ready = true;
  }

  static String _payload(DateTime at, WeightUnit unit) =>
      '$payloadPrefix${Day.of(at).iso}|${at.millisecondsSinceEpoch}|'
      '${unit.name}';

  static const _body = "Type today's weight here. Skipping a day is fine.";

  static AndroidNotificationDetails _details(
    WeightUnit unit, {
    String body = _body,
  }) => AndroidNotificationDetails(
    _channel.id,
    _channel.name,
    channelDescription: _channel.description,
    icon: 'ic_stat_timer',
    tag: tag,
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    category: AndroidNotificationCategory.reminder,
    // Asked again after a typo: no second sound.
    onlyAlertOnce: true,
    styleInformation: BigTextStyleInformation(body),
    actions: [
      AndroidNotificationAction(
        actionId,
        'Enter weight',
        inputs: [
          AndroidNotificationActionInput(label: 'Weight in ${unit.label}'),
        ],
      ),
    ],
  );

  /// One sync at a time.
  Future<void> _last = Future.value();

  @override
  Future<void> sync(List<DateTime> times, WeightUnit unit) =>
      _last = _last.then((_) => _sync(times, unit)).catchError((Object e) {
        debugPrint('Weigh-in reminders: $e');
      });

  Future<void> _sync(List<DateTime> times, WeightUnit unit) async {
    await _setUp();
    final waiting = {
      for (final r in await _plugin.pendingNotificationRequests())
        if (isWeighInPayload(r.payload)) r.id: r.payload,
    };
    final wanted = {
      for (final at in times) weighInNotificationId(Day.of(at)): at,
    };
    for (final id in waiting.keys) {
      if (!wanted.containsKey(id)) await _plugin.cancel(id: id, tag: tag);
    }
    final soonest = DateTime.now().add(const Duration(seconds: 5));
    for (final MapEntry(key: id, value: at) in wanted.entries) {
      final payload = _payload(at, unit);
      if (waiting[id] == payload || !at.isAfter(soonest)) continue;
      await _plugin.zonedSchedule(
        id: id,
        title: 'Weigh-in',
        body: _body,
        // The moment itself, as the timers and meal reminders do.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: _details(unit),
          iOS: _iosDetails,
        ),
        androidScheduleMode: _exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    }
  }

  @override
  Future<void> askAgain(String typed, WeightUnit unit, {int? id}) async {
    await _setUp();
    final now = DateTime.now();
    final body =
        'Couldn\'t read “${typed.trim()}”. Type a number, like '
        '${unit == WeightUnit.lb ? '172.4' : '78.2'}.';
    await _plugin.show(
      id: id ?? weighInNotificationId(Day.of(now)),
      title: 'Weigh-in',
      body: body,
      notificationDetails: NotificationDetails(
        android: _details(unit, body: body),
        iOS: _iosDetails,
      ),
      payload: _payload(now, unit),
    );
  }

  /// Gone after a few seconds. It replaces the answered notification, as
  /// Android asks of a reply typed into one; the plugin's own clean-up
  /// can't remove it, as it leaves out the tag (L-113).
  @override
  Future<void> showSaved(String weight, String? change, {int? id}) async {
    await _setUp();
    await _plugin.show(
      id: id ?? weighInNotificationId(Day.of(DateTime.now())),
      title: 'Saved: $weight',
      body: change,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _savedChannel.id,
          _savedChannel.name,
          channelDescription: _savedChannel.description,
          icon: 'ic_stat_timer',
          tag: tag,
          importance: Importance.low,
          priority: Priority.low,
          silent: true,
          timeoutAfter: 6000,
        ),
        iOS: const DarwinNotificationDetails(presentSound: false),
      ),
      payload: '${payloadPrefix}saved',
    );
  }
}
