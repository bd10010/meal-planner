import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../features/library/library_screen.dart';
import '../features/more/more_screen.dart';
import '../features/pantry/pantry_screen.dart';
import '../features/plan/plan_screen.dart';
import '../features/shopping/shopping_screen.dart';
import 'home_shell.dart';

/// Top-level paths of the five tabs, in bottom-nav order.
abstract final class Paths {
  static const plan = '/plan';
  static const library = '/library';
  static const shopping = '/shopping';
  static const pantry = '/pantry';
  static const more = '/more';
}

/// One router per app instance (see `MealPlannerApp`). Each tab is a branch
/// with its own navigator, so a tab keeps its pages when you switch away.
GoRouter buildRouter() => GoRouter(
  initialLocation: Paths.plan,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => HomeShell(shell: shell),
      branches: [
        _branch(Paths.plan, const PlanScreen()),
        _branch(Paths.library, const LibraryScreen()),
        _branch(Paths.shopping, const ShoppingScreen()),
        _branch(Paths.pantry, const PantryScreen()),
        _branch(Paths.more, const MoreScreen()),
      ],
    ),
  ],
);

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (context, state) => screen)],
);
