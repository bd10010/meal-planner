import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/looks.dart';
import 'data/account/supabase_account_backend.dart';
import 'data/sync/supabase_sync_backend.dart';
import 'data/providers.dart';
import 'features/calendar/reminder_providers.dart';
import 'features/timers/timer_providers.dart';
import 'features/weight/weight_providers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'services/local_timer_alerts.dart';
import 'services/meal_alerts.dart';
import 'services/timer_alerts.dart';
import 'services/notification_buttons.dart';
import 'services/timer_buttons.dart';
import 'services/weigh_in_alerts.dart';
import 'services/weigh_in_buttons.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();

  // The timers' notifications (1f, D-070). If the plugin won't start, the
  // timers still count down in the app; they just can't ring.
  TimerAlerts alerts = const NoTimerAlerts();
  LocalTimerAlerts? local;
  var openedFromTimer = false;
  String? openedFrom;
  // Meal reminders (D-091) share the plugin the timers start.
  MealAlerts meals = const NoMealAlerts();
  // And the weigh-in reminder (D-102).
  WeighInAlerts weighIns = const NoWeighInAlerts();
  try {
    final r = await LocalTimerAlerts.create(
      onButton: onNotificationButton,
      iosCategories: [LocalWeighInAlerts.iosCategory],
    );
    alerts = local = r.alerts;
    openedFromTimer = r.openedFromTimer;
    openedFrom = r.openedFrom;
    meals = LocalMealAlerts(FlutterLocalNotificationsPlugin());
    weighIns = LocalWeighInAlerts(FlutterLocalNotificationsPlugin());
  } catch (e, st) {
    debugPrint('Timer notifications unavailable: $e\n$st');
  }

  // Accounts (5b, D-271, D-272). Starting needs no internet; if it fails
  // anyway, the Account page says accounts aren't available and the rest
  // of the app works as before.
  AccountBackend account = const NoAccountBackend();
  // Shared plans sync through the same client and session (5c-1).
  SyncBackend sync = const NoSyncBackend();
  try {
    final supabase = await SupabaseAccountBackend.start();
    account = supabase;
    sync = SupabaseSyncBackend(supabase.client);
  } catch (e, st) {
    debugPrint('Accounts unavailable: $e\n$st');
  }

  final container = ProviderContainer(
    overrides: [
      documentsDirProvider.overrideWithValue(docs),
      accountBackendProvider.overrideWithValue(account),
      syncBackendProvider.overrideWithValue(sync),
      timerAlertsProvider.overrideWithValue(alerts),
      mealAlertsProvider.overrideWithValue(meals),
      weighInAlertsProvider.overrideWithValue(weighIns),
    ],
  );

  // The look is read before the first frame, so the app never opens in one
  // and changes to another (D-430). If that fails, it opens in the standard
  // look.
  container.listen(savedLookProvider, (_, _) {});
  try {
    await container
        .read(savedLookProvider.future)
        .timeout(const Duration(seconds: 3));
  } catch (e, st) {
    debugPrint('Look unavailable: $e\n$st');
  }

  // A tap on a meal reminder opens its recipe; on the weigh-in reminder,
  // the Weight page.
  void openRecipeOf(String? payload) {
    if (isWeighInPayload(payload)) {
      container.read(openWeightRequestProvider.notifier).request();
    } else if (recipeIdOfMealPayload(payload) case final id?) {
      container.read(openRecipeRequestProvider.notifier).request(id);
    }
  }

  local?.onOtherTap = openRecipeOf;
  openRecipeOf(openedFrom);

  // A tap on a timer's notification opens the timers screen.
  void openTimers() =>
      container.read(openTimersRequestProvider.notifier).request();
  local?.onOpen = openTimers;
  if (openedFromTimer) openTimers();

  // A notification's button changed the timers file (timer_buttons.dart),
  // or saved a weight in the database through its own connection
  // (weigh_in_buttons.dart): read them again.
  final port = ReceivePort();
  IsolateNameServer.removePortNameMapping(timersPortName);
  IsolateNameServer.registerPortWithName(port.sendPort, timersPortName);
  port.listen((message) {
    if (message == timersReload) {
      container.read(timersProvider.notifier).reload();
    } else if (message == weightsChanged) {
      final db = container.read(databaseProvider);
      db.markTablesUpdated([db.weightLog]);
    }
  });

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const MealPlannerApp(),
    ),
  );
}
