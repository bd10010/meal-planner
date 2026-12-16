import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/library/library_screen.dart';
import '../features/plan/plan_week.dart';
import '../features/shopping/shopping_screen.dart';

/// Bottom navigation around the five tabs (D-006). The Plan tab is home:
/// back on any other tab returns to Plan instead of closing the app (D-017),
/// except that back on the Library first ends a selection (D-024).
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const destinations = [
    NavigationDestination(
      icon: Icon(Icons.calendar_month_outlined),
      selectedIcon: Icon(Icons.calendar_month),
      label: 'Plan',
    ),
    NavigationDestination(
      icon: Icon(Icons.menu_book_outlined),
      selectedIcon: Icon(Icons.menu_book),
      label: 'Library',
    ),
    NavigationDestination(
      icon: Icon(Icons.shopping_cart_outlined),
      selectedIcon: Icon(Icons.shopping_cart),
      label: 'Shopping',
    ),
    NavigationDestination(
      icon: Icon(Icons.kitchen_outlined),
      selectedIcon: Icon(Icons.kitchen),
      label: 'Pantry',
    ),
    NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onHomeTab = shell.currentIndex == 0;
    final selecting =
        shell.currentIndex == 1 &&
        ref.watch(librarySelectionProvider).isNotEmpty;
    return PopScope(
      canPop: onHomeTab,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selecting) {
          ref.read(librarySelectionProvider.notifier).clear();
        } else {
          shell.goBranch(0);
        }
      },
      child: Scaffold(
        // On Android 16 (targetSdk 36, predictive back), Android only sends
        // back presses to Flutter while Flutter has said it handles them. A
        // tab's own navigator reports "can't pop" at its first page, and the
        // root navigator passes that on unchanged, since PopScope doesn't count
        // as something to pop. So off the Plan tab, turn that report into
        // "handled", or back would leave the app instead of going to Plan
        // (L-014).
        body: NotificationListener<NavigationNotification>(
          onNotification: (notification) {
            if (notification.canHandlePop || onHomeTab) return false;
            const NavigationNotification(canHandlePop: true).dispatch(context);
            return true;
          },
          child: shell,
        ),
        // A tab's "+" button lives here, not in the tab's own Scaffold:
        // snackbars show in this outer Scaffold, and only a button in the
        // same Scaffold moves up out of their way.
        floatingActionButton: switch (shell.currentIndex) {
          0 => const PlanFab(),
          1 when !selecting => const LibraryFab(),
          2 => const ShoppingFab(),
          _ => null,
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          // Tapping the current tab again goes back to that tab's first page.
          onDestinationSelected: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: destinations,
        ),
      ),
    );
  }
}
