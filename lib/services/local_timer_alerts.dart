// The timers' notifications on Android, through flutter_local_notifications
// (1f, D-070). Built on what the Reminders app learned on the same phone
// with the same plugin version (its D-046, D-047, L-029, L-031, L-032).
//
// Each running timer has one notification, known by its id and the tag
// [LocalTimerAlerts.tag]:
// - while it runs, a quiet countdown (Android counts it down itself, from
//   the end time: nothing has to update it);
// - at its end, an alarm scheduled with the same id and tag takes its place:
//   it rings at alarm volume, also on vibrate or silent, and keeps ringing
//   until Stop or +1 min (the owner's choice, D-070), from the notification
//   or the app.
//
// The ringing itself is the app's own (D-100): the alarm notification is
// silent, and the `timer_ring` plugin (packages/timer_ring) plays the alarm
// sound and vibrates for as long as that notification shows. A
// notification's own sound is muted on vibrate on the owner's Samsung, even
// with alarm usage (D-060).
//
// On an iPhone (D-470) there's no countdown notification: iOS has none that
// counts by itself. A running timer has only its alert waiting, with the
// same buttons.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import '../domain/format/durations.dart';
import '../domain/timers/cook_timer.dart';
import 'timer_alerts.dart';

class LocalTimerAlerts implements TimerAlerts {
  LocalTimerAlerts._(this._plugin, this._android, this._ios);

  final FlutterLocalNotificationsPlugin _plugin;
  final AndroidFlutterLocalNotificationsPlugin? _android;
  final IOSFlutterLocalNotificationsPlugin? _ios;

  /// Every timer notification's Android tag.
  static const tag = 'timer';

  /// Alarms ring on the second (USE_EXACT_ALARM), unless Android says no.
  bool _exact = true;

  /// Called when a timer's notification (not a button) is tapped while the
  /// app runs: the app opens the timers screen.
  VoidCallback? onOpen;

  /// Called when another of the app's notifications (a meal reminder,
  /// D-091) is tapped while the app runs, with its payload.
  ValueChanged<String>? onOtherTap;

  /// Starts the plugin for the app. [onButton] runs when a notification's
  /// button is tapped, in a separate Flutter engine the plugin starts
  /// (`lib/services/timer_buttons.dart`); it must be a top-level function
  /// marked `@pragma('vm:entry-point')`. `openedFromTimer` is true when a
  /// tap on a timer's notification started the app; `openedFrom` is the
  /// payload of any notification whose tap started it.
  ///
  /// [iosCategories]: the buttons of the app's other notifications. iOS
  /// wants every notification's buttons named when the plugin starts.
  static Future<
    ({LocalTimerAlerts alerts, bool openedFromTimer, String? openedFrom})
  >
  create({
    required DidReceiveBackgroundNotificationResponseCallback onButton,
    List<DarwinNotificationCategory> iosCategories = const [],
  }) async {
    final a = _make();
    await a._plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(_icon),
        // Asked for when a timer is first started, as on Android, not when
        // the app opens.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [_iosCategory, ...iosCategories],
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.notificationResponseType !=
            NotificationResponseType.selectedNotification) {
          return;
        }
        if (timerIdOfPayload(r.payload) != null) {
          a.onOpen?.call();
        } else if (r.payload case final p?) {
          a.onOtherTap?.call(p);
        }
      },
      onDidReceiveBackgroundNotificationResponse: onButton,
    );
    await a._setUp();
    final launch = await a._plugin.getNotificationAppLaunchDetails();
    final opened =
        launch?.didNotificationLaunchApp == true &&
        timerIdOfPayload(launch?.notificationResponse?.payload) != null;
    return (
      alerts: a,
      openedFromTimer: opened,
      openedFrom: launch?.didNotificationLaunchApp == true
          ? launch?.notificationResponse?.payload
          : null,
    );
  }

  /// For a notification's button, in the plugin's own engine. The app's
  /// [create] has already set the plugin up on the Android side.
  static Future<LocalTimerAlerts> background() async {
    final a = _make();
    await a._setUp();
    return a;
  }

  static LocalTimerAlerts _make() {
    final plugin = FlutterLocalNotificationsPlugin();
    return LocalTimerAlerts._(
      plugin,
      plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >(),
      plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >(),
    );
  }

  static final _iosCategory = DarwinNotificationCategory(
    'timer',
    actions: [
      for (final b in TimerButton.values)
        DarwinNotificationAction.plain(b.id, b.label),
    ],
  );

  Future<void> _setUp() async {
    await _android?.createNotificationChannel(_runningChannel);
    await _android?.createNotificationChannel(_doneChannel);
    // The alarm channel before D-100, which rang by itself.
    await _android?.deleteNotificationChannel(channelId: _oldDoneChannel);
    _exact = await _android?.canScheduleExactNotifications() ?? true;
  }

  /// The small icon (`res/drawable/ic_stat_timer.xml`, kept from the
  /// release build's resource shrinking by `res/raw/keep.xml`).
  static const _icon = 'ic_stat_timer';

  static const _runningChannel = AndroidNotificationChannel(
    'timer_countdown',
    'Timer countdown',
    description: 'Shows how long each running timer has left',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
    showBadge: false,
  );

  /// Android keeps a channel's sound and importance as first made; to change
  /// them, give the channel a new id.
  ///
  /// Silent: the ring plays the sound and vibrates (D-100). Max importance
  /// still pops it up over what's on screen.
  static const _doneChannel = AndroidNotificationChannel(
    'timer_done',
    'Timer alarm',
    description: "Shows when a timer's time is up, until you stop it",
    importance: Importance.max,
    playSound: false,
    enableVibration: false,
  );

  static const _oldDoneChannel = 'timer_alarm';

  /// The app's own ring (packages/timer_ring, D-100).
  static const ringChannel = MethodChannel('meal_planner/timer_ring');

  /// At [at], ring for as long as timer [id]'s alarm notification shows.
  static Future<void> _ring(int id, DateTime at) => _callRing('schedule', {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    'channel': _doneChannel.id,
    'tag': tag,
  });

  static Future<void> _noRing(int id) => _callRing('cancel', {'id': id});

  /// A ring that fails doesn't stop the notifications being set.
  static Future<void> _callRing(String method, Map<String, Object> args) async {
    try {
      await ringChannel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // Not on Android.
    } on PlatformException catch (e) {
      debugPrint('Timer ring $method failed: $e');
    }
  }

  @override
  Future<void> sync(List<CookTimer> timers, DateTime now) async {
    final waiting = {
      for (final r in await _plugin.pendingNotificationRequests())
        if (timerIdOfPayload(r.payload) != null) r.id: r.payload,
    };
    final shown = await _activeIds();
    final byId = {for (final t in timers) t.id: t};

    // Gone, or paused: its countdown and its waiting alarm go. A done one
    // is left ringing.
    for (final id in {...waiting.keys, ...shown}) {
      final t = byId[id];
      if (t == null || t.isPaused) {
        await _plugin.cancel(id: id, tag: tag);
        await _noRing(id);
      }
    }

    for (final t in timers) {
      if (t.isPaused || t.isDone(now)) continue;
      final payload = _payload(t);
      if (_ios != null) {
        if (waiting[t.id] != payload) await _schedule(t, payload);
        continue;
      }
      // Already showing its countdown, with its alarm set for this end. (Not
      // showing: notifications were just allowed, or it was swiped away.)
      if (waiting[t.id] == payload && shown.contains(t.id)) continue;
      await _plugin.show(
        id: t.id,
        title: t.label,
        body: t.detail ?? '${formatSeconds(t.seconds)} timer',
        notificationDetails: NotificationDetails(android: _countdown(t)),
        payload: payload,
      );
      await _ring(t.id, await _schedule(t, payload));
    }
  }

  /// Sets [t]'s alarm for its end, and returns when that is.
  Future<DateTime> _schedule(CookTimer t, String payload) async {
    // The plugin refuses a moment already gone; one ending this instant
    // rings a second from now instead.
    final soonest = DateTime.now().add(const Duration(seconds: 1));
    final at = t.endsAt!.isAfter(soonest) ? t.endsAt! : soonest;
    await _plugin.zonedSchedule(
      id: t.id,
      title: t.label,
      body: "Time's up",
      // The moment itself: DateTime already knows the phone's time zone,
      // so no zone database is needed (as in Reminders, D-046 there).
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: NotificationDetails(
        android: _alarm(t),
        iOS: DarwinNotificationDetails(
          categoryIdentifier: _iosCategory.identifier,
        ),
      ),
      androidScheduleMode: _exact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
    return at;
  }

  /// Which end it's set for: a timer whose end moved (+1 min, resumed)
  /// gets its countdown and alarm made again.
  static String _payload(CookTimer t) =>
      'timer:${t.id}:${t.endsAt!.millisecondsSinceEpoch}';

  static AndroidNotificationDetails _countdown(CookTimer t) =>
      AndroidNotificationDetails(
        _runningChannel.id,
        _runningChannel.name,
        channelDescription: _runningChannel.description,
        icon: _icon,
        tag: tag,
        importance: Importance.low,
        priority: Priority.low,
        category: AndroidNotificationCategory.stopwatch,
        visibility: NotificationVisibility.public,
        ongoing: true,
        autoCancel: false,
        silent: true,
        onlyAlertOnce: true,
        // Android shows the time left, counting down to `when` by itself.
        when: t.endsAt!.millisecondsSinceEpoch,
        showWhen: true,
        usesChronometer: true,
        chronometerCountDown: true,
        actions: [
          // Stays while the button's engine moves its end: the new countdown
          // then replaces it, instead of it vanishing for a moment.
          AndroidNotificationAction(
            TimerButton.plusMinute.id,
            TimerButton.plusMinute.label,
            cancelNotification: false,
          ),
          AndroidNotificationAction(TimerButton.stop.id, 'Cancel'),
        ],
      );

  static AndroidNotificationDetails _alarm(CookTimer t) =>
      AndroidNotificationDetails(
        _doneChannel.id,
        _doneChannel.name,
        channelDescription: _doneChannel.description,
        icon: _icon,
        tag: tag,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        playSound: false,
        enableVibration: false,
        // Stays until Stop or +1 min: a tap on it opens the app, which shows
        // the timer ringing, rather than silencing it unseen.
        ongoing: true,
        autoCancel: false,
        when: t.endsAt!.millisecondsSinceEpoch,
        showWhen: true,
        styleInformation: t.detail == null
            ? null
            : BigTextStyleInformation("Time's up\n${t.detail}"),
        actions: [
          AndroidNotificationAction(
            TimerButton.stop.id,
            TimerButton.stop.label,
          ),
          AndroidNotificationAction(
            TimerButton.plusMinute.id,
            TimerButton.plusMinute.label,
          ),
        ],
      );

  Future<Set<int>> _activeIds() async => {
    for (final n
        in await _android?.getActiveNotifications() ??
            const <ActiveNotification>[])
      if (n.tag == tag && n.id != null) n.id!,
  };

  /// Never known on an iPhone: iOS takes a notification away when it's
  /// tapped, so a finished timer would be gone from the page the tap opens.
  /// It stays until Stop.
  @override
  Future<Set<int>?> showing() async =>
      _ios == null && await enabled() ? await _activeIds() : null;

  @override
  Future<bool> enabled() async {
    if (_ios case final ios?) {
      return (await ios.checkPermissions())?.isEnabled ?? false;
    }
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    if (_ios case final ios?) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> openSettings() async {
    if (_ios != null) {
      await launchUrl(Uri.parse('app-settings:'));
      return;
    }
    // The app's notification settings (the app's details page on phones
    // without them).
    await _android?.openAppNotificationSettings();
  }
}

/// The timer id in a timer notification's payload, or null for any other.
int? timerIdOfPayload(String? payload) {
  final parts = payload?.split(':');
  if (parts == null || parts.length != 3 || parts[0] != 'timer') return null;
  return int.tryParse(parts[1]);
}
