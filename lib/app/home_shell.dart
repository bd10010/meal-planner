import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/providers.dart';
import '../features/boards/board_providers.dart';
import '../features/boards/boards_screen.dart';
import '../features/library/activity_screen.dart';
import '../features/library/home_view.dart';
import '../features/library/library_screen.dart';
import '../features/library/social_providers.dart';
import '../features/leftovers/leftover_add.dart';
import '../features/pantry/pantry_add.dart';
import '../features/plan/plan_providers.dart';
import '../features/plan/plan_week.dart';
import '../features/plan/shared/shared_providers.dart';
import '../features/shopping/shopping_providers.dart';
import '../features/shopping/shopping_screen.dart';
import '../features/timers/timer_widgets.dart';

/// Bottom navigation around the five tabs (D-006, D-321). The Plan tab is home:
/// back on any other tab returns to Plan instead of closing the app (D-017),
/// except that back on the Library, Plan or Shopping tab first ends a
/// selection (D-024, D-040, D-284), and on Boards its search (D-322).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// [news]: the bell's number, on Library, since the app opens on Plan
  /// (5e, D-310).
  static List<Widget> _destinations(int news) => [
    const NavigationDestination(
      icon: Icon(Icons.calendar_month_outlined),
      selectedIcon: Icon(Icons.calendar_month),
      label: 'Plan',
    ),
    NavigationDestination(
      icon: NewsBadge(count: news, child: const Icon(Icons.menu_book_outlined)),
      selectedIcon: NewsBadge(count: news, child: const Icon(Icons.menu_book)),
      label: 'Recipes',
    ),
    const NavigationDestination(
      icon: Icon(Icons.shopping_cart_outlined),
      selectedIcon: Icon(Icons.shopping_cart),
      label: 'Shopping',
    ),
    const NavigationDestination(
      icon: Icon(Icons.forum_outlined),
      selectedIcon: Icon(Icons.forum),
      label: 'Boards',
    ),
    const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onHomeTab = shell.currentIndex == 0;
    final news = ref.watch(activityCountProvider).value ?? 0;
    final selecting =
        shell.currentIndex == 1 &&
        ref.watch(librarySelectionProvider).isNotEmpty;
    final planSelecting =
        onHomeTab && ref.watch(planSelectionProvider).isNotEmpty;
    final shoppingPicking =
        shell.currentIndex == 2 && ref.watch(shoppingPickProvider) != null;
    final boardSearching =
        shell.currentIndex == 3 && ref.watch(boardSearchProvider);
    final planDragging = onHomeTab && ref.watch(planDraggingProvider);
    final planMonth =
        onHomeTab && ref.watch(planViewProvider) == PlanView.month;
    // Generating doesn't fill shared plans (D-281).
    final planShared =
        onHomeTab && ref.watch(planTabProvider) == PlanTab.shared;
    // Back leaves the app only from the Plan tab, and not while selecting.
    final leaves = onHomeTab && !planSelecting;
    return PopScope(
      canPop: leaves,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selecting) {
          ref.read(librarySelectionProvider.notifier).clear();
        } else if (planSelecting) {
          ref.read(planSelectionProvider.notifier).clear();
        } else if (shoppingPicking) {
          ref.read(shoppingPickProvider.notifier).stop();
        } else if (boardSearching) {
          ref.read(boardSearchProvider.notifier).set(false);
        } else {
          shell.goBranch(0);
        }
      },
      child: Scaffold(
        // On Android 16 (targetSdk 36, predictive back), Android only sends
        // back presses to Flutter while Flutter has said it handles them. A
        // tab's own navigator reports "can't pop" at its first page, and the
        // root navigator passes that on unchanged, since PopScope doesn't count
        // as something to pop. So off the Plan tab (or while selecting on
        // it), turn that report into "handled", or back would leave the app
        // instead of going to Plan (L-014).
        body: NotificationListener<NavigationNotification>(
          onNotification: (notification) {
            if (notification.canHandlePop || leaves) return false;
            const NavigationNotification(canHandlePop: true).dispatch(context);
            return true;
          },
          child: shell,
        ),
        // A tab's "+" button lives here, not in the tab's own Scaffold:
        // snackbars show in this outer Scaffold, and only a button in the
        // same Scaffold moves up out of their way.
        floatingActionButton: switch (shell.currentIndex) {
          // Not over the month calendar: its "+" buttons sit at the
          // right edge, where this button would cover them (D-101).
          0 when !planSelecting && !planDragging && !planMonth && !planShared =>
            const PlanFab(),
          // Each its own "+": a recipe on My recipes, a post on Home once
          // signed in. None on Explore and Friends (D-365).
          1 when !selecting => switch (libraryTabOf(ref)) {
            LibraryTab.mine => const LibraryFab(),
            LibraryTab.home when ref.watch(socialRepositoryProvider) != null =>
              const HomeFab(),
            _ => null,
          },
          2 when ref.watch(shoppingTabProvider) == ShoppingTab.pantry =>
            const PantryFab(),
          2 when ref.watch(shoppingTabProvider) == ShoppingTab.leftovers =>
            const LeftoversFab(),
          2 when !shoppingPicking => const ShoppingFab(),
          3 when ref.watch(boardRepositoryProvider) != null =>
            const BoardsFab(),
          _ => null,
        },
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // While any timer exists, the next to finish, on every tab
            // (D-010, D-070).
            const TimerBar(),
            NavigationBar(
              selectedIndex: shell.currentIndex,
              // Tapping the current tab again goes back to that tab's first
              // page.
              onDestinationSelected: (i) {
                // Someone may have answered since (5f).
                if (i == 3) refreshBoardsIfOld(ref);
                shell.goBranch(i, initialLocation: i == shell.currentIndex);
              },
              destinations: _destinations(news),
            ),
          ],
        ),
      ),
    );
  }
}
