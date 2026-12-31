import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import '../data/seed/starter_bought.dart';
import '../data/seed/starter_items.dart';
import '../domain/nutrition/receipt_prices.dart' show PriceNow;
import '../features/boards/board_providers.dart';
import '../features/calendar/reminder_providers.dart';
import '../features/common/snack.dart';
import '../features/import/import_screen.dart';
import '../features/import/received_recipe_screen.dart';
import '../features/library/social_providers.dart';
import '../features/plan/shared/shared_providers.dart';
import '../features/timers/timer_providers.dart';
import '../features/timers/timer_widgets.dart';
import '../features/weight/weight_providers.dart';
import 'keyboard_focus_guard.dart';
import 'looks.dart';
import 'router.dart';
import 'share_receiver.dart';

class MealPlannerApp extends ConsumerStatefulWidget {
  const MealPlannerApp({super.key, this.dynamicColor = true});

  /// Wallpaper colors (Android 12+). Off in widget tests, which have no
  /// platform plugins (L-006).
  final bool dynamicColor;

  @override
  ConsumerState<MealPlannerApp> createState() => _MealPlannerAppState();
}

class _MealPlannerAppState extends ConsumerState<MealPlannerApp> {
  // Created once per app, so rebuilds (e.g. a wallpaper color change) keep
  // the current tab and pages.
  late final GoRouter _router = buildRouter();

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// A shared link opens the import (1b); a recipe's shared text opens
  /// the editor, filled in (D-026); so does a recipe file another phone
  /// sent (D-275).
  late final _share = ShareReceiver(
    onFile: (bytes, error) {
      final ReceivedFile file = (bytes: bytes, error: error);
      _router.push(Paths.receivedRecipe, extra: file);
    },
    onShared: (text, subject) {
      final shared = readSharedText(text, subject: subject);
      if (!openShared(_router, shared)) {
        if (_messenger.currentState case final m?) {
          showSnackOn(m, "Share a recipe's link, or select its text first");
        }
      }
    },
  );

  /// Timers that rang and were dealt with from their notification go when
  /// the app comes back (D-070); so do past meals, with "Count meals as
  /// made" on (D-065).
  late final _life = AppLifecycleListener(
    onPause: () => ref.read(syncServiceProvider)?.rest(),
    onResume: () {
      // Shared plans: whatever changed while the app was away (5c-1).
      ref.read(syncServiceProvider)?.wake();
      // New recipes and friend requests (5d).
      refreshSocialIfOld(ref);
      askPlanInvitesAgain(ref);
      // New posts and replies (5f).
      refreshBoardsIfOld(ref);
      _refreshTimers();
      _countPastMeals();
      _exchangePrices();
      ref.read(reminderTickProvider.notifier).bump();
    },
  );

  void _refreshTimers() => ref.read(timersProvider.notifier).refresh();

  /// With "Count meals as made" on, a planned meal whose day is over counts
  /// as made, and its food comes off the pantry (D-065). Does nothing
  /// while the setting is off.
  ///
  /// Then the food log keeps the numbers of every meal whose day is over
  /// (D-090), so changing a recipe later doesn't change past days.
  ///
  /// Not before the owner's foods and receipts' prices count: a day keeps
  /// what it cost when it's logged.
  void _countPastMeals() => unawaited(() async {
    await _foodsReady;
    if (!mounted) return;
    try {
      await ref.read(planRepositoryProvider).markPastMealsMade();
    } on Object catch (e) {
      debugPrint('Count meals as made: $e');
    }
    if (!mounted) return;
    try {
      await ref.read(foodLogRepositoryProvider).keepPastMeals();
    } on Object catch (e) {
      debugPrint('Food log: $e');
    }
  }());

  /// Names saved from earlier receipts, read again once the rules read
  /// them better (D-088): "rf milk" becomes "2% milk".
  void _rereadReceiptNames() => unawaited(
    ref.read(receiptRepositoryProvider).rereadNames().catchError((Object e) {
      debugPrint('Read receipt names again: $e');
      return 0;
    }),
  );

  /// The owner's own ingredients count in every estimate (D-104); the
  /// first start adds the common single items (D-130) and restaurant and
  /// store food (D-180), before, so the
  /// two never write the items' recipes at once. Then what receipts say
  /// food costs (D-410), now and on every change.
  late final Future<void> _foodsReady = _startOwnFoods();

  Future<void> _startOwnFoods() async {
    final foods = ref.read(ownFoodRepositoryProvider);
    if (ref.read(starterItemsAtStartProvider)) {
      try {
        await addStarterItemsOnce(foods, ref.read(settingsRepositoryProvider));
      } catch (e) {
        debugPrint('Add starter items: $e');
      }
      try {
        await addStarterBoughtOnce(foods, ref.read(settingsRepositoryProvider));
      } catch (e) {
        debugPrint('Add starter restaurant food: $e');
      }
    }
    try {
      await foods.publish();
      if (!mounted) return;
      final prices = ref.read(priceRepositoryProvider);
      await prices.apply(await prices.prices());
    } on Object catch (e) {
      debugPrint('Own foods and prices: $e');
    }
    if (!mounted) return;
    ref.listenManual(pricesNowProvider, (_, next) {
      if (next.value case final now?) unawaited(_usePrices(now));
    }, fireImmediately: true);
    // Signing in, and the switch on the Account page.
    ref.listenManual(syncServiceProvider, (_, _) => _exchangePrices());
    ref.listenManual(
      sharePricesProvider,
      (_, _) => _exchangePrices(),
      fireImmediately: true,
    );
  }

  Future<void> _usePrices(Map<String, PriceNow> now) async {
    try {
      await ref.read(priceRepositoryProvider).apply(now);
    } on Object catch (e) {
      debugPrint('Prices from receipts: $e');
    }
    if (mounted) _exchangePrices();
  }

  /// The owner's prices to the server and other people's back (D-410),
  /// while signed in.
  void _exchangePrices() {
    final userId = ref.read(meProfileProvider).value?.userId;
    if (userId == null || ref.read(syncServiceProvider) == null) return;
    unawaited(
      ref
          .read(priceRepositoryProvider)
          .exchange(ref.read(syncBackendProvider), userId)
          .catchError((Object e) => debugPrint('Food prices: $e')),
    );
  }

  /// A tap on a timer's notification (`main.dart`).
  void _openTimers() => openTimersOn(_router);

  /// A tap on a meal reminder opens its recipe (D-091).
  void _openRecipe() {
    if (ref.read(openRecipeRequestProvider).$2 case final id?) {
      _router.push(Paths.recipe(id));
    }
  }

  @override
  void initState() {
    super.initState();
    _share.start();
    _life;
    _refreshTimers();
    _countPastMeals();
    _rereadReceiptNames();
    unawaited(_foodsReady);
    // Shared plans sync while signed in (5c-1): keep the service alive.
    ref.listenManual(syncServiceProvider, (_, _) {}, fireImmediately: true);
    // And what friends, comments and the bell ask: signing in happens on a
    // page above the tabs, whose own watching sleeps then, so without this
    // it would change in the middle of that page's build (L-320).
    ref.listenManual(
      socialRepositoryProvider,
      (_, _) {},
      fireImmediately: true,
    );
    ref.listenManual(
      sharedPlanRepositoryProvider,
      (_, _) {},
      fireImmediately: true,
    );
    // The app was started by a tap on a timer's notification.
    if (ref.read(openTimersRequestProvider) > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openTimers());
    }
    // Meal reminders follow the plan, the recipes and the meal times
    // (D-091): the service schedules what's wanted, and only that.
    ref.listenManual(mealRemindersProvider, (_, next) {
      if (next != null) ref.read(mealAlertsProvider).sync(next);
    }, fireImmediately: true);
    if (ref.read(openRecipeRequestProvider).$1 > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openRecipe());
    }
    // The weigh-in reminder (D-102): the next days', none on a day that
    // has a weight.
    ref.listenManual(weighInTimesProvider, (_, next) {
      if (next != null) {
        ref.read(weighInAlertsProvider).sync(next.times, next.unit);
      }
    }, fireImmediately: true);
    if (ref.read(openWeightRequestProvider) > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openWeight());
    }
  }

  /// A tap on the weigh-in reminder opens the Weight page.
  void _openWeight() => _router.push(Paths.weight);

  @override
  void dispose() {
    _life.dispose();
    _share.stop();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(openTimersRequestProvider, (_, _) => _openTimers());
    ref.listen(openRecipeRequestProvider, (_, _) => _openRecipe());
    ref.listen(openWeightRequestProvider, (_, _) => _openWeight());

    // Only Android has wallpaper colors: on an iPhone the plugin has no
    // native side to ask (D-470).
    return widget.dynamicColor &&
            defaultTargetPlatform == TargetPlatform.android
        ? DynamicColorBuilder(builder: _app)
        : _app(null, null);
  }

  // dynamic_color 1.8.1's schemes lack the newer surface roles (L-008), so
  // only the wallpaper's primary color is used, as a seed for a full scheme,
  // and only by the original look (D-430).
  Widget _app(ColorScheme? light, ColorScheme? dark) {
    final look = ref.watch(lookProvider);
    return MaterialApp.router(
      title: 'Meal Planner',
      debugShowCheckedModeBanner: false,
      theme: themeFor(look, Brightness.light, wallpaper: light?.primary),
      darkTheme: themeFor(look, Brightness.dark, wallpaper: dark?.primary),
      routerConfig: _router,
      scaffoldMessengerKey: _messenger,
      builder: (context, child) => WallpaperColor(
        light: light?.primary,
        dark: dark?.primary,
        child: KeyboardFocusGuard(child: child!),
      ),
    );
  }
}
