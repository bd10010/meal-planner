import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderMetaData;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/log/amount.dart';
import '../../domain/log/day_log.dart';
import '../../domain/nutrition/display.dart' show kcalText;
import '../../domain/planner/day.dart';
import '../../domain/planner/periods.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/storage/shelf_life.dart';
import '../calendar/calendar_providers.dart' show rangeLogProvider;
import '../calendar/calendar_screen.dart';
import '../common/amount_parts.dart';
import '../common/recipe_photo.dart';
import '../common/snack.dart';
import '../shopping/shopping_providers.dart';
import 'add_meal.dart';
import 'day_totals.dart';
import 'meal_sheet.dart';
import 'period_sheets.dart';
import 'plan_format.dart';
import 'plan_providers.dart';
import 'plan_pickers.dart';
import 'plan_week.dart' show dayTargetsProvider;
import 'shared/shared_format.dart';
import 'shared/shared_meal_sheet.dart';
import 'shared/shared_providers.dart';
import 'shared/shared_sheets.dart';
import 'shared/shared_view.dart';

/// The Plan tab: one shopping period at a time (D-040). A bar under the
/// app bar switches periods; each day shows its dishes by meal, how many
/// people it feeds, and the shopping day (the period's first). The app
/// bar's List | Month switch shows the month calendar instead (D-101).
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen>
    with TickerProviderStateMixin {
  /// "Today" moves on when the app comes back the next day.
  late final AppLifecycleListener _life;

  /// Runs every frame while a dish is dragged: see [_tick]. Made in
  /// [initState], not lazily: first touched in [dispose], a ticker looks
  /// up an ancestor that's already gone (L-020, L-051).
  late final Ticker _dragTicker;

  /// Mine | Shared under the title (PLAN_5c1): changed by a tap only, as
  /// a swipe would fight dragging dishes and the month's swipe.
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: ref.read(planTabProvider).index,
    animationDuration: const Duration(milliseconds: 150),
  );

  /// Each shared plan's days: a shared dish can only be dragged to them.
  Map<String, PlanPeriod> _planDays = const {};

  @override
  void initState() {
    super.initState();
    _dragTicker = createTicker(_tick);
    _life = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        ref.invalidate(shownPeriodProvider);
        setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    _tabs.dispose();
    _dragTicker.dispose();
    _landing.dispose();
    _offToday.dispose();
    super.dispose();
  }

  Day get _today => Day.of(ref.read(clockProvider)());

  // A dish being dragged (D-040, D-044). The list's own pointer events
  // track the finger: they keep coming even after the dragged tile has
  // scrolled away and been disposed (L-050). Where the finger first
  // pressed and the farthest it has gone since: let go without moving, the
  // press selects instead. [_hover] is the day or meal under the finger.
  MealView? _dragged;
  Offset _pressedAt = Offset.zero;
  Offset _finger = Offset.zero;
  double _dragDistance = 0;
  bool _cancelled = false;
  _DropSpot? _hover;

  /// Where the dragged copy says it would land: "Move to tomorrow's
  /// lunch", or null. The copy covers the meal under the finger, so it
  /// says it itself (D-058). Its own notifier: the copy is in the overlay
  /// and isn't rebuilt with the list.
  final _landing = ValueNotifier<String?>(null);
  ScrollableState? _scrollable;
  Duration _lastTick = Duration.zero;

  /// Near the list's top or bottom edge (this close, in dp), a drag
  /// scrolls it: slowly at first, faster towards the edge (dp a second).
  static const _edge = 48.0;
  static const _slowest = 150.0;
  static const _fastest = 1200.0;

  // "Today" in the list's bar (D-465). The list shown, by its key: while
  // two fade into each other, the old one may still be scrolling.
  Key? _daysKey;
  ScrollableState? _daysList;

  /// Today's section, as last built; unmounted once it's far away.
  BuildContext? _todayContext;

  /// Whether the list is scrolled to where today can't be seen.
  final _offToday = ValueNotifier<bool>(false);

  /// About a day's heading: less than this of today showing isn't today.
  static const _headingHeight = 48.0;

  /// The list starts at today (offset 0), the days before it above.
  void _daysMoved(BuildContext listContext) {
    final list = listContext.findAncestorStateOfType<ScrollableState>();
    if (list == null) return;
    _daysList = list;
    final at = list.position.pixels;
    final box = switch (_todayContext) {
      final c? when c.mounted => c.findRenderObject() as RenderBox?,
      _ => null,
    };
    final height = box != null && box.hasSize ? box.size.height : 0.0;
    _offToday.value = at > 0
        ? at > height - _headingHeight
        : -at > list.position.viewportDimension - _headingHeight;
  }

  void _scrollToToday() {
    final list = _daysList;
    if (list == null || !list.mounted) return;
    list.position.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  /// "Today" in the list's bar, only while today can't be seen. [here]:
  /// the days shown have it, a scroll away. If not, [back] shows the days
  /// that do; null when there are none.
  Widget? _todayButton({required bool here, required VoidCallback? back}) {
    if (!here) return back == null ? null : TodayButton(onPressed: back);
    return ValueListenableBuilder(
      valueListenable: _offToday,
      builder: (_, off, _) => off
          ? TodayButton(onPressed: _scrollToToday)
          : const SizedBox.shrink(),
    );
  }

  void _dragStarted(MealView view, BuildContext tileContext) {
    _dragged = view;
    _scrollable = Scrollable.of(tileContext);
    _lastTick = Duration.zero;
    if (!_dragTicker.isActive) _dragTicker.start();
    ref.read(planDraggingProvider.notifier).set(true);
  }

  void _dragEnded(MealView view) {
    _dragTicker.stop();
    final moved = _dragDistance >= kTouchSlop;
    // Where it lands is worked out here, from the finger, not by drag
    // targets: they only look again when the finger moves, so after the
    // list scrolled under a still finger they'd be out of date (L-051).
    final spot = mounted && moved && !_cancelled
        ? _spotAt(_finger, view.meal)
        : null;
    _dragged = null;
    _scrollable = null;
    if (!mounted) return;
    _landing.value = null;
    setState(() => _hover = null);
    ref.read(planDraggingProvider.notifier).set(false);
    if (_cancelled) return;
    if (!moved) {
      ref.read(planSelectionProvider.notifier).toggle(view.meal.id);
    } else if (spot != null) {
      _drop(view, spot.day, spot.slot ?? view.meal.slot);
    }
  }

  void _pointerMoved(PointerMoveEvent e) {
    _finger = e.position;
    _dragDistance = max(_dragDistance, (e.position - _pressedAt).distance);
    _hoverAt(_finger);
  }

  /// Each frame of a drag: what's under the finger now (the list may have
  /// scrolled under a still finger), then a little scrolling if the finger
  /// is near the list's top or bottom edge. `jumpTo`, not an animation: an
  /// animating list ignores pointers, so nothing would be under the finger
  /// (L-051).
  void _tick(Duration elapsed) {
    final seconds = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _hoverAt(_finger);
    final scrollable = _scrollable;
    if (scrollable == null || !scrollable.mounted) return;
    final box = scrollable.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final y = _finger.dy;
    final depth = y < top + _edge
        ? -(top + _edge - y) / _edge
        : y > bottom - _edge
        ? (y - bottom + _edge) / _edge
        : 0.0;
    if (depth == 0) return;
    final speed = lerpDouble(_slowest, _fastest, min(depth.abs(), 1))!;
    final position = scrollable.position;
    final to = (position.pixels + depth.sign * speed * seconds).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to != position.pixels) position.jumpTo(to);
  }

  /// Lights up the day or meal under the finger, with a tick on the phone.
  void _hoverAt(Offset finger) {
    final dragged = _dragged;
    if (dragged == null || !mounted) return;
    final spot = _spotAt(finger, dragged.meal);
    if (spot == _hover) return;
    _landing.value = spot == null
        ? null
        : 'Move to ${mealName(spot.day, spot.slot ?? dragged.meal.slot, _today)}';
    setState(() => _hover = spot);
    if (spot != null) HapticFeedback.selectionClick();
  }

  /// The innermost day or meal under [finger] that would take [meal]
  /// somewhere new: a meal group ("Breakfast") before its day. Only the
  /// list is searched, so an Undo snack or a button over it doesn't hide
  /// the day underneath (D-045).
  _DropSpot? _spotAt(Offset finger, PlannedMeal meal) {
    final box = _scrollable?.context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final hits = BoxHitTestResult();
    box.hitTest(hits, position: box.globalToLocal(finger));
    for (final hit in hits.path) {
      if (hit.target case RenderMetaData(
        metaData: final _DropSpot spot,
      ) when spot.takes(meal) && _fits(meal, spot.day)) {
        return spot;
      }
    }
    return null;
  }

  /// A shared dish stays inside its plan's days (PLAN_5c1).
  bool _fits(PlannedMeal meal, Day day) => switch (meal.sharedPlanId) {
    null => true,
    final plan => _planDays[plan]?.contains(day) ?? true,
  };

  Future<void> _drop(MealView view, Day day, MealSlot slot) =>
      moveMealInteractive(
        ScaffoldMessenger.of(context),
        repo: ref.read(planRepositoryProvider),
        meal: view.meal,
        day: day,
        slot: slot,
        today: _today,
      );

  /// Deletes the picked dishes at once, with Undo (D-022).
  Future<void> _deleteSelected(Set<String> picked) async {
    final plans = ref.read(planRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    ref.read(planSelectionProvider.notifier).clear();
    final ids = await plans.deleteMeals(picked);
    final n = picked.length;
    showSnackOn(
      messenger,
      ids.length > n
          ? 'Deleted ${plural(n, 'meal')} and '
                '${n == 1 ? 'its' : 'their'} leftovers'
          : 'Deleted ${plural(n, 'meal')}',
      actionLabel: 'Undo',
      onAction: () => plans.restoreMeals(ids),
    );
  }

  /// "I'll make these" on the Shared tab: the picked dishes go on your
  /// list (D-279, D-281).
  Future<void> _claimSelected(Set<String> picked) async {
    final repo = ref.read(sharedPlanRepositoryProvider);
    if (repo == null) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(planSelectionProvider.notifier).clear();
    await repo.claim(picked);
    showSnackOn(
      messenger,
      "You're making ${plural(picked.length, 'dish', 'dishes')}: "
      "${picked.length == 1 ? "it's" : "they're"} on your list",
      actionLabel: 'Undo',
      onAction: () async {
        for (final id in picked) {
          await repo.unclaim(id);
        }
      },
    );
  }

  /// Delete on the Shared tab: for everyone, with Undo.
  Future<void> _deleteSharedSelected(Set<String> picked) async {
    final repo = ref.read(sharedPlanRepositoryProvider);
    if (repo == null) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(planSelectionProvider.notifier).clear();
    final ids = await repo.deleteDishes(picked);
    showSnackOn(
      messenger,
      'Deleted ${plural(picked.length, 'dish', 'dishes')} for everyone',
      actionLabel: 'Undo',
      onAction: () => repo.restoreDishes(ids),
    );
  }

  AppBar _selectionBar(
    Set<String> picked,
    List<MealView> meals,
    PreferredSizeWidget? bottom, {
    bool shared = false,
  }) {
    final notifier = ref.read(planSelectionProvider.notifier);
    return AppBar(
      leading: IconButton(
        tooltip: 'Cancel selection',
        icon: const Icon(Icons.close),
        onPressed: notifier.clear,
      ),
      title: Text('${picked.length} selected'),
      actions: [
        if (picked.length < meals.length)
          IconButton(
            tooltip: 'Select all',
            icon: const Icon(Icons.select_all),
            onPressed: () => notifier.selectAll(meals.map((m) => m.meal.id)),
          ),
        if (shared)
          IconButton(
            tooltip: "I'll make these",
            icon: const Icon(Icons.soup_kitchen_outlined),
            onPressed: picked.isEmpty ? null : () => _claimSelected(picked),
          ),
        IconButton(
          tooltip: shared ? 'Delete for everyone' : 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: picked.isEmpty
              ? null
              : () => shared
                    ? _deleteSharedSelected(picked)
                    : _deleteSelected(picked),
        ),
      ],
      bottom: bottom,
    );
  }

  /// My plan | Shared, 40 dp, text only (PLAN_5c1).
  Widget _tabBar() {
    final invites = ref.watch(planInvitesProvider).value?.length ?? 0;
    return SizedBox(
      height: 40,
      child: TabBar(
        controller: _tabs,
        tabs: [
          const Tab(height: 40, text: 'My plan'),
          // How many friends ask you onto their plans (D-345).
          Tab(
            height: 40,
            child: Badge.count(
              count: invites,
              isLabelVisible: invites > 0,
              offset: const Offset(14, -4),
              child: const Text('Shared'),
            ),
          ),
        ],
        onTap: (i) {
          // Selected dishes belong to the tab they were picked on.
          ref.read(planSelectionProvider.notifier).clear();
          ref.read(planTabProvider.notifier).set(PlanTab.values[i]);
          askPlanInvitesAgain(ref);
        },
      ),
    );
  }

  /// The tab row, then [bar] (a period's or a shared plan's) under it.
  PreferredSizeWidget _bottom(Widget? bar) => PreferredSize(
    preferredSize: Size.fromHeight(40 + (bar == null ? 0 : 48)),
    child: Column(
      children: [
        _tabBar(),
        if (bar != null) SizedBox(height: 48, child: bar),
      ],
    ),
  );

  /// The right side of the bar: [before], the List | Month switch, then
  /// the ⋮ [menu]. Without a menu the switch moves to the edge, so List
  /// lands about where Month was tapped: the same spot goes back (D-450).
  List<Widget> _actions({Widget? before, Widget? menu}) => [
    ?before,
    const PlanViewSwitch(),
    menu ?? const SizedBox(width: 12),
  ];

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(planTabProvider);
    if (_tabs.index != tab.index) _tabs.index = tab.index;
    _planDays = {
      for (final p in ref.watch(sharedPlansProvider).value ?? const [])
        p.id: PlanPeriod(p.startDay, p.endDay),
    };
    final month = ref.watch(planViewProvider) == PlanView.month;
    final Widget page = switch ((tab, month)) {
      (PlanTab.mine, true) => Scaffold(
        appBar: AppBar(
          title: const Text('Meal plan'),
          actions: _actions(before: const CalendarTodayButton()),
          bottom: _bottom(null),
        ),
        body: const CalendarView(),
      ),
      (PlanTab.shared, true) => Scaffold(
        appBar: AppBar(
          title: const Text('Meal plan'),
          actions: _actions(before: const CalendarTodayButton(shared: true)),
          bottom: _bottom(null),
        ),
        body: const PlanInvitesAbove(child: SharedMonthView()),
      ),
      (PlanTab.mine, false) => _minePage(),
      (PlanTab.shared, false) => _sharedPage(),
    };
    // A quick fade between the four views.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 150),
      child: KeyedSubtree(key: ValueKey((tab, month)), child: page),
    );
  }

  Widget _minePage() {
    final today = Day.of(ref.watch(clockProvider)());
    final periods = ref.watch(periodsProvider).value;
    final shown = ref.watch(shownPeriodProvider);
    final meals = shown == null
        ? null
        : ref.watch(calendarProvider((shown.start, shown.end))).value;
    final shared = ref.watch(sharedPlanRepositoryProvider);

    final selection = ref.watch(planSelectionProvider);
    // Another period drops the selection, so Delete never hits dishes
    // that are off screen.
    ref.listen(
      shownPeriodProvider.select((p) => p?.id),
      (_, _) => ref.read(planSelectionProvider.notifier).clear(),
    );
    final picked = {
      for (final m in meals ?? const <MealView>[])
        if (selection.contains(m.meal.id)) m.meal.id,
    };
    // Period operations never touch shared dishes (PLAN_5c1).
    final own = [
      for (final m in meals ?? const <MealView>[])
        if (m.meal.sharedPlanId == null) m,
    ];

    ShoppingPeriod? step(int by) {
      if (periods == null || shown == null) return null;
      final i = periods.indexWhere((p) => p.id == shown.id) + by;
      return i >= 0 && i < periods.length ? periods[i] : null;
    }

    final bottom = _bottom(
      shown == null
          ? null
          : _PeriodBar(
              shown: shown,
              before: step(-1),
              after: step(1),
              onGo: (p) => ref.read(pickedPeriodProvider.notifier).pick(p.id),
              onList: () => _choosePeriod(periods!, shown),
            ),
    );

    return Scaffold(
      appBar: selection.isNotEmpty && meals != null
          ? _selectionBar(picked, meals, bottom)
          : AppBar(
              title: const Text('Meal plan'),
              actions: _actions(
                before: _todayButton(
                  here: shown?.contains(today) ?? false,
                  // None picked: today's period.
                  back: (periods ?? const []).any((p) => p.contains(today))
                      ? () => ref.read(pickedPeriodProvider.notifier).pick(null)
                      : null,
                ),
                menu: shown == null
                    ? null
                    : PopupMenuButton<void>(
                        tooltip: 'Period options',
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            onTap: () => _changeDates(shown, own),
                            child: const Text('Change dates'),
                          ),
                          PopupMenuItem(
                            enabled: own.isNotEmpty,
                            onTap: () => _clearMeals(shown, own),
                            child: const Text('Clear all meals'),
                          ),
                          if (shared != null)
                            PopupMenuItem(
                              onTap: () =>
                                  _shareDays(shared, shown, own.length),
                              child: const Text('Share these days…'),
                            ),
                          PopupMenuItem(
                            onTap: () => _deletePeriod(shown, shown: true),
                            child: const Text('Delete period'),
                          ),
                        ],
                      ),
              ),
              bottom: bottom,
            ),
      body: periods == null
          ? const SizedBox.shrink()
          : shown == null
          ? _NoPeriods(onNew: _newPeriod)
          : meals == null
          ? const SizedBox.shrink()
          : _days(shown, meals, today, selection),
    );
  }

  /// The Shared tab's List (PLAN_5c1): one shared plan at a time, its
  /// people strip, then its days. Signed out or with no plans, a card.
  Widget _sharedPage() {
    final today = Day.of(ref.watch(clockProvider)());
    final repo = ref.watch(sharedPlanRepositoryProvider);
    final plans = ref.watch(sharedPlansProvider).value;
    final shown = ref.watch(shownSharedPlanProvider);
    final meals = shown == null
        ? null
        : ref.watch(sharedDaysProvider(shown.id)).value;
    final selection = ref.watch(planSelectionProvider);
    ref.listen(
      shownSharedPlanProvider.select((p) => p?.id),
      (_, _) => ref.read(planSelectionProvider.notifier).clear(),
    );
    final picked = {
      for (final m in meals ?? const <MealView>[])
        if (selection.contains(m.meal.id)) m.meal.id,
    };

    bool hasToday(SharedPlanRow p) =>
        PlanPeriod(p.startDay, p.endDay).contains(today);

    SharedPlanRow? step(int by) {
      if (plans == null || shown == null) return null;
      final i = plans.indexWhere((p) => p.id == shown.id) + by;
      return i >= 0 && i < plans.length ? plans[i] : null;
    }

    final bottom = _bottom(
      shown == null || repo == null
          ? null
          : SharedPlanBar(
              shown: shown,
              before: step(-1),
              after: step(1),
              onGo: (p) =>
                  ref.read(pickedSharedPlanProvider.notifier).pick(p.id),
              onList: () => _chooseSharedPlan(repo, plans!, shown),
            ),
    );

    return Scaffold(
      appBar: selection.isNotEmpty && meals != null
          ? _selectionBar(picked, meals, bottom, shared: true)
          : AppBar(
              title: const Text('Meal plan'),
              actions: _actions(
                before: _todayButton(
                  here: shown != null && hasToday(shown),
                  // None picked: the first that isn't over, so today's.
                  back: (plans ?? const []).any(hasToday)
                      ? () => ref
                            .read(pickedSharedPlanProvider.notifier)
                            .pick(null)
                      : null,
                ),
                menu: shown == null || repo == null
                    ? null
                    : SharedPlanMenu(
                        plan: shown,
                        tooltip: 'Shared plan options',
                        onPicked: (action) => runSharedPlanAction(
                          context,
                          action,
                          repo: repo,
                          plan: shown,
                          today: today,
                        ),
                      ),
              ),
              bottom: bottom,
            ),
      body: PlanInvitesAbove(
        child: repo == null || plans == null || shown == null
            ? (plans == null && repo != null
                  ? const SizedBox.shrink()
                  : SharedStart(
                      onNew: () => _newSharedPlan(repo!),
                      onJoin: () => _joinSharedPlan(repo!),
                    ))
            : Column(
                children: [
                  PeopleStrip(plan: shown),
                  Expanded(
                    child: meals == null
                        ? const SizedBox.shrink()
                        : RefreshIndicator(
                            onRefresh: () {
                              askPlanInvitesAgain(ref);
                              return ref.read(syncServiceProvider)?.syncNow() ??
                                  Future.value();
                            },
                            child: _sharedDays(shown, meals, today, selection),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  /// The period's days. In the period under way the list starts at today;
  /// the days before it are above, a scroll away.
  Widget _days(
    ShoppingPeriod shown,
    List<MealView> meals,
    Day today,
    Set<String> selection,
  ) {
    final byDay = <Day, List<MealView>>{};
    for (final m in meals) {
      byDay.putIfAbsent(m.meal.day, () => []).add(m);
    }
    final selector = ref.read(planSelectionProvider.notifier);
    // Each day's food, as the Month view counts it, and the targets it's
    // shown against (D-240): it follows every dish added or changed.
    final logs = ref.watch(rangeLogProvider((shown.start, shown.end)));
    final targets = ref.watch(dayTargetsProvider);
    // What to freeze, what may not keep, for the tiles (D-048, D-050).
    final perishables = ref.watch(perishablesProvider).value ?? const {};
    String? storageNoteOf(MealView view) {
      final m = view.meal;
      final id = m.recipeId;
      if (id == null ||
          m.mode != MealMode.cook ||
          m.status != MealStatus.planned) {
        return null;
      }
      final bought = foodBoughtOn(
        shown.shoppingDay,
        Day.of(m.createdAt.toLocal()),
      );
      return storageNote(
        storageFor(perishables[id] ?? const [], m.day.difference(bought)),
        day: m.day,
        boughtOn: bought,
        today: today,
      );
    }

    // The single items' own foods, for their amounts (D-260).
    final items = ref.watch(itemFoodsProvider).value;
    LogEntry entryOf(MealView view) =>
        entryOfMeal(view, logs?[view.meal.day], today);

    final actions = _DishActions(
      selection: selection,
      sharedLine: _sharedLineOf(meals, withPlan: true),
      storageNote: storageNoteOf,
      entryOf: entryOf,
      measureOf: (view) => measureFor(items, view.meal.recipeId),
      onAmount: (view) => showDishAmount(
        context,
        view: view,
        entry: entryOf(view),
        today: today,
      ),
      onMenu: (view) => showMealSheet(
        context,
        repo: ref.read(planRepositoryProvider),
        view: view,
        today: today,
      ),
      onToggle: (view) => selector.toggle(view.meal.id),
      onToggleAll: selector.toggleAll,
      onDragStart: _dragStarted,
      onDragEnd: _dragEnded,
      hover: _hover,
      landing: _landing,
    );

    Widget section(Day day) => _DaySection(
      day: day,
      today: today,
      meals: byDay[day] ?? const [],
      totals: switch (logs?[day]) {
        null => null,
        final log => DayTotalsRow(
          log: log,
          targets: targets,
          today: today,
          enabled: selection.isEmpty,
        ),
      },
      shopping: day == shown.shoppingDay,
      // The list of what that day's shop buys (D-038).
      onShopping: () {
        ref.read(pickedTripProvider.notifier).pick(day);
        ref.read(shoppingTabProvider.notifier).set(ShoppingTab.list);
        StatefulNavigationShell.of(context).goBranch(2);
      },
      onAdd: () => addMealInteractive(
        context,
        repo: ref.read(planRepositoryProvider),
        today: today,
        day: day,
      ),
      onAddTo: (slot) => addMealInteractive(
        context,
        repo: ref.read(planRepositoryProvider),
        today: today,
        day: day,
        slot: slot,
        askWhen: false,
        // A meal with a dish already: its sides come first (D-121).
        sidesFirst: (byDay[day] ?? const []).any((m) => m.meal.slot == slot),
      ),
      actions: actions,
    );

    return _dayScroll(
      key: ValueKey(shown.id),
      days: shown.days,
      today: today,
      section: section,
      top: [if (shown.end.isBefore(today)) _PastPeriod(onNew: _newPeriod)],
    );
  }

  /// The line under each shared dish's title (PLAN_5c1): "Game night ·
  /// for 5 · 2 days · Not claimed" [withPlan] (on Mine), else "For 3 ·
  /// Not claimed". Its days count the leftovers in [meals].
  ({String text, bool unclaimed})? Function(MealView) _sharedLineOf(
    List<MealView> meals, {
    required bool withPlan,
  }) {
    final names = ref.watch(profileNamesProvider).value ?? const {};
    final meId = ref.watch(meIdProvider);
    final planNames = {
      for (final p in ref.watch(sharedPlansProvider).value ?? const [])
        p.id: p.name,
    };
    final leftovers = <String, int>{};
    for (final m in meals) {
      if (m.meal.leftoverOfId case final of?) {
        leftovers[of] = (leftovers[of] ?? 0) + 1;
      }
    }
    return (view) {
      final m = view.meal;
      final plan = m.sharedPlanId;
      if (plan == null) return null;
      return sharedLine(
        planName: withPlan ? (planNames[plan] ?? 'Shared') : null,
        people: m.people,
        days: 1 + (leftovers[m.id] ?? 0),
        claimedBy: m.claimedBy,
        meId: meId,
        names: names,
      );
    };
  }

  /// [days] one under the other. In a stretch under way the list starts
  /// at today; the days before it are above, a scroll away. [top] comes
  /// first, above today.
  Widget _dayScroll({
    required Key key,
    required List<Day> days,
    required Day today,
    required Widget Function(Day) section,
    List<Widget> top = const [],
  }) {
    final split = days.contains(today) ? days.indexOf(today) : 0;
    final earlier = days.sublist(0, split).reversed.toList();
    final later = days.sublist(split);
    const center = ValueKey('from-today');
    _daysKey = key;
    final list = CustomScrollView(
      key: key,
      // Pull down to sync works even when the days fit on the screen.
      physics: const AlwaysScrollableScrollPhysics(),
      center: center,
      slivers: [
        // Grows upwards from today (slivers before the center are laid out
        // in reverse), so the nearest earlier day is just above today.
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverList.builder(
            itemCount: earlier.length,
            itemBuilder: (context, i) => section(earlier[i]),
          ),
        ),
        SliverPadding(
          key: center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverList.list(
            children: [
              ...top,
              for (final day in later)
                if (day == today)
                  Builder(
                    builder: (context) {
                      _todayContext = context;
                      return section(day);
                    },
                  )
                else
                  section(day),
              // Room at the bottom for the "Plan meals" button. A dish
              // let go there goes to the last day: held at the bottom
              // edge, the list scrolls to its end and the finger ends up
              // below the last day (D-045).
              MetaData(
                metaData: _DropSpot(later.last),
                behavior: HitTestBehavior.translucent,
                child: const SizedBox(height: 96),
              ),
            ],
          ),
        ),
      ],
    );
    return Listener(
      onPointerDown: (e) {
        _pressedAt = _finger = e.position;
        _dragDistance = 0;
        _cancelled = false;
      },
      onPointerMove: _pointerMoved,
      // These come before the dragged dish hears of them (L-051).
      onPointerUp: (e) => _finger = e.position,
      onPointerCancel: (_) => _cancelled = true,
      child: NotificationListener<Notification>(
        onNotification: (n) {
          if (key != _daysKey) return false;
          // The second comes when the list is first laid out, and when
          // its days grow or shrink.
          if (n is ScrollUpdateNotification && n.depth == 0) {
            if (n.context case final context?) _daysMoved(context);
          } else if (n is ScrollMetricsNotification && n.depth == 0) {
            _daysMoved(n.context);
          }
          return false;
        },
        child: list,
      ),
    );
  }

  /// A shared plan's days (Shared → List): no totals or shopping day (they're
  /// each person's own); "+" adds a dish to the shared plan.
  Widget _sharedDays(
    SharedPlanRow plan,
    List<MealView> meals,
    Day today,
    Set<String> selection,
  ) {
    final byDay = <Day, List<MealView>>{};
    for (final m in meals) {
      byDay.putIfAbsent(m.meal.day, () => []).add(m);
    }
    final selector = ref.read(planSelectionProvider.notifier);
    void open(MealView view) => showSharedMealSheet(
      context,
      plans: ref.read(planRepositoryProvider),
      view: view,
      today: today,
      onShared: true,
    );
    final actions = _DishActions(
      selection: selection,
      sharedTab: true,
      sharedLine: _sharedLineOf(meals, withPlan: false),
      storageNote: (_) => null,
      entryOf: (view) => entryOfMeal(view, null, today),
      measureOf: (_) => null,
      onAmount: open,
      onMenu: open,
      onToggle: (view) => selector.toggle(view.meal.id),
      onToggleAll: selector.toggleAll,
      onDragStart: _dragStarted,
      onDragEnd: _dragEnded,
      hover: _hover,
      landing: _landing,
    );
    final days = PlanPeriod(plan.startDay, plan.endDay).days;
    Widget section(Day day) => _DaySection(
      day: day,
      today: today,
      meals: byDay[day] ?? const [],
      shopping: false,
      onShopping: () {},
      onAdd: () => _addShared(plan, days, today, day: day),
      onAddTo: (slot) => _addShared(plan, days, today, day: day, slot: slot),
      actions: actions,
    );
    return _dayScroll(
      key: ValueKey('shared-${plan.id}'),
      days: days,
      today: today,
      section: section,
    );
  }

  /// A dish for [plan]: which day and meal (unless [slot] is given), then
  /// a recipe. It goes there unclaimed, with Undo.
  Future<void> _addShared(
    SharedPlanRow plan,
    List<Day> days,
    Day today, {
    required Day day,
    MealSlot? slot,
  }) async {
    final repo = ref.read(sharedPlanRepositoryProvider);
    if (repo == null) return;
    final when = slot != null
        ? (day, slot)
        : await pickMealTime(
            context,
            today: today,
            title: 'Add to ${plan.name}',
            action: 'Next',
            day: day,
            days: days,
          );
    if (when == null || !mounted) return;
    final meal = mealName(when.$1, when.$2, today);
    final card = await pickRecipe(context, title: 'For $meal');
    if (card == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final id = await repo.addDish(
      planId: plan.id,
      day: when.$1,
      slot: when.$2,
      recipeId: card.id,
    );
    showSnackOn(
      messenger,
      'Added ${card.title} to $meal',
      actionLabel: 'Undo',
      onAction: () => repo.deleteDishes([id]),
    );
  }

  Future<void> _newSharedPlan(
    SharedPlanRepository repo, {
    PlanPeriod? days,
    int myMeals = 0,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = await newSharedPlanInteractive(
      context,
      repo: repo,
      today: _today,
      days: days,
      myMeals: myMeals,
    );
    if (id == null || !mounted) return;
    ref.read(pickedSharedPlanProvider.notifier).pick(id);
    ref.read(planSelectionProvider.notifier).clear();
    ref.read(planViewProvider.notifier).set(PlanView.period);
    ref.read(planTabProvider.notifier).set(PlanTab.shared);
    final plan = await repo.plan(id);
    if (plan == null || !mounted) return;
    showSnackOn(
      messenger,
      'Made ${plan.name}',
      actionLabel: 'Invite',
      onAction: () {
        if (mounted) invitePeople(context, plan);
      },
    );
  }

  /// Mine's "Share these days…": a shared plan of the period's days,
  /// bringing your [myMeals] meals on them if you like.
  Future<void> _shareDays(
    SharedPlanRepository repo,
    ShoppingPeriod period,
    int myMeals,
  ) => _newSharedPlan(repo, days: period.range, myMeals: myMeals);

  Future<void> _joinSharedPlan(SharedPlanRepository repo) async {
    final messenger = ScaffoldMessenger.of(context);
    final id = await joinSharedPlanInteractive(context, repo: repo);
    if (id == null || !mounted) return;
    ref.read(pickedSharedPlanProvider.notifier).pick(id);
    final plan = await repo.plan(id);
    showSnackOn(messenger, 'Joined ${plan?.name ?? 'the plan'}');
  }

  Future<void> _chooseSharedPlan(
    SharedPlanRepository repo,
    List<SharedPlanRow> plans,
    SharedPlanRow shown,
  ) async {
    final choice = await pickSharedPlan(
      context,
      plans: plans,
      shownId: shown.id,
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case ShowSharedPlan(:final id):
        ref.read(pickedSharedPlanProvider.notifier).pick(id);
      case NewSharedPlan():
        await _newSharedPlan(repo);
      case JoinSharedPlan():
        await _joinSharedPlan(repo);
      case SharedPlanOption(:final plan, :final action):
        await runSharedPlanAction(
          context,
          action,
          repo: repo,
          plan: plan,
          today: _today,
        );
    }
  }

  Future<void> _newPeriod() async {
    final period = await newPeriodInteractive(
      context,
      repo: ref.read(periodRepositoryProvider),
      today: _today,
    );
    if (period != null && mounted) {
      ref.read(pickedPeriodProvider.notifier).pick(period.id);
    }
  }

  Future<void> _choosePeriod(
    List<ShoppingPeriod> periods,
    ShoppingPeriod shown,
  ) async {
    final choice = await pickShownPeriod(
      context,
      periods: periods,
      shownId: shown.id,
      today: _today,
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case NewPeriod():
        return _newPeriod();
      case ShowPeriod(:final id):
        ref.read(pickedPeriodProvider.notifier).pick(id);
      case ChangePeriodDates(:final period):
        // Not necessarily the one shown, whose meals are at hand.
        final days = await ref.read(periodRepositoryProvider).mealDays(period);
        if (!mounted) return;
        await changeDatesInteractive(
          context,
          repo: ref.read(periodRepositoryProvider),
          period: period,
          mealDays: days,
          today: _today,
        );
      case DeletePeriod(:final period):
        return _deletePeriod(period, shown: period.id == shown.id);
    }
  }

  Future<void> _changeDates(ShoppingPeriod p, List<MealView> meals) =>
      changeDatesInteractive(
        context,
        repo: ref.read(periodRepositoryProvider),
        period: p,
        mealDays: [for (final m in meals) m.meal.day],
        today: _today,
      );

  /// Deletes [p] and its meals, with Undo. Undo shows it again if it was
  /// the one [shown].
  Future<void> _deletePeriod(ShoppingPeriod p, {required bool shown}) async {
    final repo = ref.read(periodRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final picked = ref.read(pickedPeriodProvider.notifier);
    final edit = await repo.deletePeriod(p.id);
    final n = edit.mealIds.length;
    showSnackOn(
      messenger,
      n == 0
          ? 'Deleted ${periodRange(p.range)}'
          : 'Deleted ${periodRange(p.range)} and ${plural(n, 'meal')}',
      actionLabel: 'Undo',
      onAction: () async {
        if (await undoPeriodEdit(repo, edit, messenger) && shown) {
          picked.pick(p.id);
        }
      },
    );
  }

  Future<void> _clearMeals(ShoppingPeriod p, List<MealView> meals) async {
    final plans = ref.read(planRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final ids = await plans.deleteMeals([for (final m in meals) m.meal.id]);
    showSnackOn(
      messenger,
      'Cleared ${plural(ids.length, 'meal')}',
      actionLabel: 'Undo',
      onAction: () => plans.restoreMeals(ids),
    );
  }
}

/// List | Month (D-101) as two icons in a pill at the right of the bar
/// (D-450): the shown one sits on the bottom bar's soft color. Each half
/// is a full 48 dp high to tap, taller than the pill.
class PlanViewSwitch extends ConsumerWidget {
  const PlanViewSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final view = ref.watch(planViewProvider);

    Widget half(PlanView value, String name, IconData icon, IconData filled) {
      final shown = view == value;
      return Semantics(
        button: true,
        selected: shown,
        inMutuallyExclusiveGroup: true,
        label: name,
        child: Tooltip(
          message: name,
          excludeFromSemantics: true,
          child: InkResponse(
            radius: 24,
            onTap: () {
              // Selected dishes are only on the period's days.
              ref.read(planSelectionProvider.notifier).clear();
              ref.read(planViewProvider.notifier).set(value);
            },
            child: SizedBox(
              width: 45,
              height: 48,
              child: Center(
                child: Container(
                  width: 40,
                  height: 32,
                  decoration: ShapeDecoration(
                    color: shown ? colors.secondaryContainer : null,
                    shape: const StadiumBorder(),
                  ),
                  child: Icon(
                    shown ? filled : icon,
                    size: 20,
                    color: shown
                        ? colors.onSecondaryContainer
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          top: 5,
          bottom: 5,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.surfaceContainerHigh,
              shape: const StadiumBorder(),
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              half(
                PlanView.period,
                'List',
                Icons.view_agenda_outlined,
                Icons.view_agenda,
              ),
              half(
                PlanView.month,
                'Month',
                Icons.calendar_month_outlined,
                Icons.calendar_month,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// ‹ "Sun 20 – Sat 26" ›: the arrows go to the period before or after;
/// the dates list every period (and "New shopping period").
class _PeriodBar extends StatelessWidget {
  const _PeriodBar({
    required this.shown,
    required this.before,
    required this.after,
    required this.onGo,
    required this.onList,
  });

  final ShoppingPeriod shown;
  final ShoppingPeriod? before;
  final ShoppingPeriod? after;
  final ValueChanged<ShoppingPeriod> onGo;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = periodRange(shown.range);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous period',
            icon: const Icon(Icons.chevron_left),
            onPressed: before == null ? null : () => onGo(before!),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Shopping period $range. Show all',
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onList,
                child: SizedBox(
                  height: 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          range,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next period',
            icon: const Icon(Icons.chevron_right),
            onPressed: after == null ? null : () => onGo(after!),
          ),
        ],
      ),
    );
  }
}

/// No shopping periods at all: what they are, and the way to make one.
class _NoPeriods extends StatelessWidget {
  const _NoPeriods({required this.onNew});

  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Card.filled(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Plan by shopping period',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'The days one shop covers: a few days, a week or two. You '
                  'shop on the first day.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onNew,
                  icon: const Icon(Icons.add),
                  label: const Text('New shopping period'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Above the days of a period that's over: the way to the next one.
class _PastPeriod extends StatelessWidget {
  const _PastPeriod({required this.onNew});

  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'This shopping period is over.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onNew, child: const Text('New period')),
        ],
      ),
    );
  }
}

/// Where a dragged dish can land: a day (it keeps its meal: "Wednesday's
/// dinner" → Thursday's dinner) or one of the day's meals ([slot]). Day
/// sections and meal groups carry one in a `MetaData`, which the screen
/// finds under the finger (D-044).
@immutable
class _DropSpot {
  const _DropSpot(this.day, [this.slot]);

  final Day day;
  final MealSlot? slot;

  /// Whether dropping [meal] here moves it: not onto its own day, or its
  /// own meal.
  bool takes(PlannedMeal meal) =>
      meal.day != day || (slot != null && slot != meal.slot);

  @override
  bool operator ==(Object other) =>
      other is _DropSpot && other.day == day && other.slot == slot;

  @override
  int get hashCode => Object.hash(day, slot);
}

/// What a day's dishes can do (D-040): open their sheet; be picked for a
/// bulk delete; be dragged to another day or meal.
class _DishActions {
  const _DishActions({
    required this.selection,
    required this.sharedLine,
    this.sharedTab = false,
    required this.storageNote,
    required this.entryOf,
    required this.measureOf,
    required this.onAmount,
    required this.onMenu,
    required this.onToggle,
    required this.onToggleAll,
    required this.onDragStart,
    required this.onDragEnd,
    required this.hover,
    required this.landing,
  });

  final Set<String> selection;
  bool get selecting => selection.isNotEmpty;

  /// A shared dish's line ([sharedLine] in `shared_format.dart`); null for
  /// your own.
  final ({String text, bool unclaimed})? Function(MealView view) sharedLine;

  /// On the Shared tab: no badge (every dish there is shared), and no
  /// amounts (they're each person's own).
  final bool sharedTab;

  /// "Frozen · thaw Wed 23", "Cucumber may not keep" for a dish, or null
  /// ([storageNote]).
  final String? Function(MealView view) storageNote;

  /// The dish as the log has it: how much the owner eats (D-260).
  final LogEntry Function(MealView view) entryOf;

  /// A single item's measure ("1 bag (454 g)"); null for a recipe.
  final ServingMeasure? Function(MealView view) measureOf;

  /// A single item tapped: its How much sheet (D-260).
  final ValueChanged<MealView> onAmount;
  final ValueChanged<MealView> onMenu;
  final ValueChanged<MealView> onToggle;
  final ValueChanged<List<String>> onToggleAll;

  /// A press held long enough: the dish is picked up ([tileContext] is
  /// inside the list, for scrolling near its edges).
  final void Function(MealView view, BuildContext tileContext) onDragStart;

  /// Let go (or cancelled): the screen moves it to [hover]'s spot, or
  /// selects it if the finger didn't move.
  final ValueChanged<MealView> onDragEnd;

  /// The day or meal under a dragged dish, lit up.
  final _DropSpot? hover;

  /// What the dragged copy says about where it would land (D-058).
  final ValueListenable<String?> landing;
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.today,
    required this.meals,
    this.totals,
    required this.shopping,
    required this.onShopping,
    required this.onAdd,
    required this.onAddTo,
    required this.actions,
  });

  final Day day;
  final Day today;
  final List<MealView> meals;

  /// What the day's food comes to; null while loading.
  final Widget? totals;
  final bool shopping;
  final VoidCallback onShopping;

  /// The heading's "+": any meal that day.
  final VoidCallback onAdd;

  /// An empty meal's "+": a recipe for that meal (D-055).
  final ValueChanged<MealSlot> onAddTo;
  final _DishActions actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = colors.onSurfaceVariant;
    final isToday = day == today;
    final past = day.isBefore(today);
    final selecting = actions.selecting;
    final ids = [for (final m in meals) m.meal.id];
    final allPicked = ids.isNotEmpty && ids.every(actions.selection.contains);
    // People fed that day: the most at any of its meals (D-033).
    var people = 0;
    for (final m in meals) {
      if (m.meal.status != MealStatus.skipped &&
          m.meal.mode != MealMode.skip &&
          m.meal.people > people) {
        people = m.meal.people;
      }
    }

    // Each day is a tinted block of its own, today's in the theme's colour
    // and earlier days' fainter (D-061).
    final heading = Text(
      dayHeading(day, today),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        color: isToday
            ? colors.onPrimaryContainer
            : (past ? muted : colors.onSurface),
      ),
    );

    // Dropped anywhere on the day but on one of its meals: the same meal
    // that day ("Wednesday's dinner" → Thursday's dinner). The gap between
    // days counts too, so no drop falls between them.
    final spot = _DropSpot(day);
    return MetaData(
      metaData: spot,
      behavior: HitTestBehavior.translucent,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        // The outline goes round the block's edge, 8 dp outside the cards
        // in it, so it shows on both sides of the dragged copy (D-044).
        child: _DropHighlight(
          on: actions.hover == spot,
          color: dayBlockColor(theme, today: isToday, past: past),
          top: 0,
          side: 0,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 4),
                    Expanded(
                      // While selecting, the heading picks the day's dishes.
                      child: selecting && ids.isNotEmpty
                          ? GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => actions.onToggleAll(ids),
                              child: heading,
                            )
                          : heading,
                    ),
                    if (people > 0)
                      _Badge(
                        icon: Icons.person_outline,
                        text: '$people',
                        label: 'Feeds ${plural(people, 'person', 'people')}',
                        color: muted,
                      ),
                    if (shopping)
                      _Badge(
                        icon: Icons.shopping_cart_outlined,
                        text: 'Shopping',
                        label: 'Shopping day',
                        color: theme.colorScheme.primary,
                        onTap: selecting ? null : onShopping,
                      ),
                    if (selecting && ids.isNotEmpty)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: allPicked
                            ? "Unselect ${weekdayName(day.weekday)}'s meals"
                            : "Select ${weekdayName(day.weekday)}'s meals",
                        icon: Icon(
                          allPicked
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: allPicked ? theme.colorScheme.primary : null,
                        ),
                        onPressed: () => actions.onToggleAll(ids),
                      )
                    else
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Add a meal on ${weekdayName(day.weekday)}',
                        icon: const Icon(Icons.add),
                        onPressed: selecting ? null : onAdd,
                      ),
                  ],
                ),
                ?totals,
                for (final run in _runs(_bySlot(meals)))
                  if (run case [
                    (final slot, final dishes),
                  ] when dishes.isNotEmpty)
                    _MealGroup(
                      day: day,
                      slot: slot,
                      label: mealName(day, slot, today),
                      dishes: dishes,
                      actions: actions,
                      onAdd: () => onAddTo(slot),
                    )
                  else
                    _EmptyMeals(
                      day: day,
                      today: today,
                      slots: [for (final (slot, _) in run) slot],
                      actions: actions,
                      onAdd: onAddTo,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The day's meals in order, each with its dishes (they come sorted).
  /// Breakfast, lunch and dinner are always there, empty or not, so a
  /// dish can be dragged into any of them and back (D-055, L-060); a
  /// brunch or a snack only when it has a dish (D-110).
  static List<(MealSlot, List<MealView>)> _bySlot(List<MealView> meals) {
    final groups = <MealSlot, List<MealView>>{};
    for (final m in meals) {
      groups.putIfAbsent(m.meal.slot, () => []).add(m);
    }
    return [
      for (final slot in MealSlot.values)
        if ((slot != MealSlot.snack && slot != MealSlot.brunch) ||
            groups.containsKey(slot))
          (slot, groups[slot] ?? const []),
    ];
  }

  /// [meals] split into what's shown one under the other: each meal with
  /// dishes alone, and the empty meals next to each other together, on
  /// one line (D-055).
  static List<List<(MealSlot, List<MealView>)>> _runs(
    List<(MealSlot, List<MealView>)> meals,
  ) {
    final runs = <List<(MealSlot, List<MealView>)>>[];
    for (final m in meals) {
      final empty = m.$2.isEmpty;
      if (empty && runs.isNotEmpty && runs.last.last.$2.isEmpty) {
        runs.last.add(m);
      } else {
        runs.add([m]);
      }
    }
    return runs;
  }
}

/// Meals with nothing planned, side by side on one line (D-055).
class _EmptyMeals extends StatelessWidget {
  const _EmptyMeals({
    required this.day,
    required this.today,
    required this.slots,
    required this.actions,
    required this.onAdd,
  });

  final Day day;
  final Day today;
  final List<MealSlot> slots;
  final _DishActions actions;
  final ValueChanged<MealSlot> onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          for (final (i, slot) in slots.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _EmptyMeal(
                day: day,
                slot: slot,
                label: mealName(day, slot, today),
                actions: actions,
                onAdd: () => onAdd(slot),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A meal with nothing planned (D-055): a slim outlined box with its name
/// and "+". A tap asks only for the recipe; a dish dropped on it moves
/// there.
class _EmptyMeal extends StatelessWidget {
  const _EmptyMeal({
    required this.day,
    required this.slot,
    required this.label,
    required this.actions,
    required this.onAdd,
  });

  final Day day;
  final MealSlot slot;

  /// "today's lunch", "Thursday's dinner": for the tooltip.
  final String label;
  final _DishActions actions;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final spot = _DropSpot(day, slot);
    final hovered = actions.hover == spot;
    final add = actions.selecting ? null : onAdd;
    final muted = hovered ? colors.primary : colors.onSurfaceVariant;
    return MetaData(
      metaData: spot,
      behavior: HitTestBehavior.translucent,
      // Close outside the box: its neighbours are 8 dp away.
      child: _DropHighlight(
        on: hovered,
        top: -4,
        bottom: -4,
        side: 3,
        child: Tooltip(
          message: 'Add $label',
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: add,
              child: Ink(
                height: 40,
                decoration: BoxDecoration(
                  color: dishCardColor(theme).withValues(alpha: 0.5),
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        slot.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.add,
                      size: 18,
                      color: add == null ? colors.outline : muted,
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One meal of a day: its label ("Dinner") with a "+" for another dish
/// (D-121), and its dishes. A dish dropped on it joins them.
class _MealGroup extends StatelessWidget {
  const _MealGroup({
    required this.day,
    required this.slot,
    required this.label,
    required this.dishes,
    required this.actions,
    required this.onAdd,
  });

  final Day day;
  final MealSlot slot;

  /// "today's lunch", "Thursday's dinner": for the "+"'s tooltip.
  final String label;
  final List<MealView> dishes;
  final _DishActions actions;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spot = _DropSpot(day, slot);
    final hovered = actions.hover == spot;
    return MetaData(
      metaData: spot,
      behavior: HitTestBehavior.translucent,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        // Lit up like a day, outside the card: the dragged copy is as wide
        // as the card and would hide a border on it (D-045).
        child: _DropHighlight(
          on: hovered,
          top: -4,
          bottom: -4,
          side: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        slot.label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: hovered
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    // Another dish: a side, a single item (D-121). Slim, so
                    // the label's line grows only a little.
                    IconButton(
                      tooltip: 'Add to $label',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 28,
                      ),
                      iconSize: 20,
                      // Not padded out to 48 dp: that would add 20 dp to
                      // every meal's label line.
                      style: const ButtonStyle(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      color: theme.colorScheme.onSurfaceVariant,
                      icon: const Icon(Icons.add),
                      onPressed: actions.selecting ? null : onAdd,
                    ),
                  ],
                ),
              ),
              Card.filled(
                margin: EdgeInsets.zero,
                color: dishCardColor(theme),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final m in dishes)
                      _MealTile(view: m, actions: actions),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A day or meal lit up while a dish is dragged over it: a tint, and an
/// outline a little outside its cards, so it shows on both sides of the
/// dragged copy (which covers the middle). Nothing in it moves (D-044).
/// [top] and [bottom] place the outline's edges (negative: outside).
/// With a [color], the same box is the child's own background (a day's
/// block, D-061), tinted while lit up.
class _DropHighlight extends StatelessWidget {
  const _DropHighlight({
    required this.on,
    required this.child,
    this.color,
    this.top = 4,
    this.bottom = 0,
    this.side = 8,
  });

  final bool on;
  final Widget child;
  final Color? color;
  final double top;
  final double bottom;

  /// How far outside the left and right edges the outline is.
  final double side;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final tint = primary.withValues(alpha: 0.10);
    final color = this.color;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -side,
          right: -side,
          top: top,
          bottom: bottom,
          child: DecoratedBox(
            decoration: on
                ? BoxDecoration(
                    color: color == null ? tint : Color.alphaBlend(tint, color),
                    border: Border.all(color: primary, width: 2),
                    borderRadius: BorderRadius.circular(16),
                  )
                : BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(16),
                  ),
          ),
        ),
        child,
      ],
    );
  }
}

/// A day's block (D-061): today's in the theme's colour; the others a
/// shade off the page, earlier days a little fainter. Light mode's shades
/// are closer together, so its blocks go a step further.
@visibleForTesting
Color dayBlockColor(
  ThemeData theme, {
  required bool today,
  required bool past,
}) {
  final c = theme.colorScheme;
  if (today) return c.primaryContainer;
  return switch ((theme.brightness == Brightness.dark, past)) {
    (false, false) => c.surfaceContainerHigh,
    (false, true) || (true, false) => c.surfaceContainer,
    (true, true) => c.surfaceContainerLow,
  };
}

/// The card a meal's dishes sit on: a step lighter than the day's block,
/// in light and dark mode alike (D-061).
@visibleForTesting
Color dishCardColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.surfaceContainerHighest
    : theme.colorScheme.surfaceContainerLowest;

/// A small icon and text in a day's heading ("👤 2", "🛒 Shopping"),
/// tappable when [onTap] is given.
class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.text,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String text;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 2),
        Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: color),
        ),
      ],
    );
    return Semantics(
      label: label,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? Padding(padding: const EdgeInsets.only(left: 10), child: content)
          : Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: content,
                ),
              ),
            ),
    );
  }
}

/// A dish on the calendar (D-040). Tap opens its recipe, ⋮ its sheet.
/// Press and hold picks it up to drag onto another day or meal; let go
/// without moving, it starts selecting. While selecting, a tap (or a
/// press) picks it or drops it.
class _MealTile extends StatelessWidget {
  const _MealTile({required this.view, required this.actions});

  final MealView view;
  final _DishActions actions;

  @override
  Widget build(BuildContext context) {
    final selecting = actions.selecting;
    final recipe = view.recipe;
    final note = actions.storageNote(view);
    final measure = actions.measureOf(view);
    final amount = actions.sharedTab
        ? null
        : _amountLine(view, actions.entryOf(view), measure);
    final shared = actions.sharedLine(view);
    final badge = shared != null && !actions.sharedTab;
    final row = _MealRow(
      view: view,
      note: note,
      amount: amount,
      shared: shared,
      badge: badge,
      item: measure != null,
      selecting: selecting,
      selected: actions.selection.contains(view.meal.id),
      onMenu: selecting ? null : () => actions.onMenu(view),
      onTap: selecting
          ? () => actions.onToggle(view)
          : recipe == null
          ? () => actions.onMenu(view)
          // A single item isn't cooked: a tap says how much (D-260).
          : measure != null && view.meal.mode != MealMode.skip
          ? () => actions.onAmount(view)
          : () => context.push(Paths.recipe(recipe.id)),
      onLongPress: selecting ? () => actions.onToggle(view) : null,
    );
    final theme = Theme.of(context);
    return LongPressDraggable<MealView>(
      data: view,
      // Off while selecting: a press picks the dish instead.
      maxSimultaneousDrags: selecting ? 0 : 1,
      onDragStarted: () => actions.onDragStart(view, context),
      // Nothing accepts a dish as a drag target: the screen works out where
      // it lands (D-044), so every drag ends here.
      onDraggableCanceled: (_, _) => actions.onDragEnd(view),
      feedback: Material(
        elevation: 6,
        color: dishCardColor(theme),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width - 32,
          child: ValueListenableBuilder<String?>(
            valueListenable: actions.landing,
            builder: (_, landing, _) => _MealRow(
              view: view,
              note: note,
              amount: amount,
              shared: shared,
              badge: badge,
              item: measure != null,
              landing: landing,
              actions: false,
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }
}

/// How much the owner eats of a dish, for its row (D-260): a single
/// item's amount and calories always ("½ bag (227 g) · 75 kcal"); a
/// recipe's only when it isn't 1 serving ("you eat ¾", D-140). Nothing for
/// a skipped dish.
String? _amountLine(MealView view, LogEntry entry, ServingMeasure? measure) {
  if (entry.state == EntryState.skipped || view.meal.mode == MealMode.skip) {
    return null;
  }
  final s = entry.servings;
  if (measure != null) {
    final kcal = entry.perServing.kcal;
    return [
      amountText(s, measure),
      if (kcal != null) kcalText(kcal * s),
    ].join(' · ');
  }
  if ((s - 1).abs() < 1e-6) return null;
  return 'you eat ${servingsText(s).replaceFirst(RegExp(r' servings?$'), '')}';
}

/// How a dish looks: photo, title and what differs from the usual
/// (leftovers, the way to cook it, servings, made or skipped).
class _MealRow extends StatelessWidget {
  const _MealRow({
    required this.view,
    this.note,
    this.amount,
    this.shared,
    this.badge = false,
    this.item = false,
    this.landing,
    this.actions = true,
    this.selecting = false,
    this.selected = false,
    this.onMenu,
    this.onTap,
    this.onLongPress,
  });

  final MealView view;

  /// About its fresh food, one line each: "Frozen · thaw Wed 23".
  final String? note;

  /// How much the owner eats ([_amountLine]), or null.
  final String? amount;

  /// A shared dish's line: "Game night · for 5 · Not claimed" (PLAN_5c1),
  /// "Not claimed" in the tertiary colour.
  final ({String text, bool unclaimed})? shared;

  /// The group badge on the photo's corner: a shared dish on Mine.
  final bool badge;

  /// A single item (D-108): its servings to cook aren't shown, [amount]
  /// says it.
  final bool item;

  /// On the dragged copy, where it would land ("Move to tomorrow's
  /// lunch"), in place of the details: the copy hides the meal under the
  /// finger (D-058).
  final String? landing;

  /// The lock and ⋮ at the end. Off on the dragged copy: they can't be
  /// tapped there, and without them [landing] fits on the phone ("Move to
  /// Wednesday's breakfast" was cut off, D-058).
  final bool actions;
  final bool selecting;
  final bool selected;
  final VoidCallback? onMenu;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meal = view.meal;
    final made = meal.status == MealStatus.made;
    final skipped =
        meal.status == MealStatus.skipped || meal.mode == MealMode.skip;
    // The meal itself is the group's label above (D-040).
    final details = [
      if (meal.mode != MealMode.cook) meal.mode.label,
      ?view.variantName,
      if (meal.mode == MealMode.cook &&
          meal.servings != meal.people &&
          !item &&
          this.shared == null)
        plural(meal.servings, 'serving'),
      // How much the owner eats (D-140, D-260).
      ?amount,
      if (made) 'Made',
      if (meal.status == MealStatus.skipped) 'Skipped',
    ];
    // The storage note on lines of its own, so a date never wraps apart.
    final shared = this.shared;
    final subtitle = [
      if (details.isNotEmpty) details.join(' · '),
      ?note,
    ].join('\n');
    // "Needs a cook" stands out: nobody's making it yet.
    final sharedSpan = shared == null
        ? null
        : shared.unclaimed && shared.text.endsWith(needsCook)
        ? TextSpan(
            children: [
              TextSpan(
                text: shared.text.substring(
                  0,
                  shared.text.length - needsCook.length,
                ),
              ),
              TextSpan(
                text: needsCook,
                style: TextStyle(
                  color: theme.colorScheme.tertiary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          )
        : TextSpan(text: shared.text);
    final recipe = view.recipe;
    final landing = this.landing;

    return Opacity(
      opacity: skipped ? 0.6 : 1,
      child: ListTile(
        selected: selected,
        selectedTileColor: theme.colorScheme.secondaryContainer,
        selectedColor: theme.colorScheme.onSecondaryContainer,
        contentPadding: const EdgeInsets.only(left: 12, right: 4),
        leading: SizedBox.square(
          dimension: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: recipe == null
                      ? ColoredBox(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: Icon(switch (meal.mode) {
                            MealMode.eatOut => Icons.storefront_outlined,
                            MealMode.frozen => Icons.ac_unit,
                            MealMode.skip => Icons.do_not_disturb_on_outlined,
                            _ => Icons.restaurant,
                          }, color: theme.colorScheme.onSurfaceVariant),
                        )
                      : RecipePhoto(
                          path: recipe.coverPhoto,
                          title: view.title,
                          colorKey: view.cuisine,
                        ),
                ),
              ),
              if (badge && !selecting)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.tertiary,
                      border: Border.all(
                        color: theme.colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      Icons.group,
                      size: 12,
                      color: theme.colorScheme.onTertiary,
                      semanticLabel: 'Shared',
                    ),
                  ),
                ),
              if (selecting)
                Positioned(
                  left: -6,
                  top: -6,
                  child: _SelectMark(selected: selected),
                )
              else if (made)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.surface,
                    ),
                    child: Icon(
                      Icons.check_circle,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        title: Text(
          view.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: skipped
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: landing != null
            ? Text(
                landing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              )
            : sharedSpan != null
            ? Text.rich(
                TextSpan(
                  children: [
                    sharedSpan,
                    if (subtitle.isNotEmpty) TextSpan(text: '\n$subtitle'),
                  ],
                ),
              )
            : subtitle.isEmpty
            ? null
            : Text(subtitle),
        trailing: !actions
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (meal.locked)
                    Icon(
                      Icons.lock_outline,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                      semanticLabel: 'Locked',
                    ),
                  // Off while selecting, so a tap there picks the dish.
                  IconButton(
                    tooltip: 'Meal options',
                    icon: const Icon(Icons.more_vert),
                    onPressed: onMenu,
                  ),
                ],
              ),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// The round tick on a dish's photo while selecting.
class _SelectMark extends StatelessWidget {
  const _SelectMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? colors.surface : Colors.black26,
      ),
      child: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: 24,
        color: selected ? colors.primary : Colors.white,
        semanticLabel: selected ? 'Selected' : 'Not selected',
      ),
    );
  }
}
