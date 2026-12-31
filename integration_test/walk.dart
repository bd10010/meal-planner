// A walk through the app's main screens, for pictures of it on a simulated
// iPhone (D-470). `walk_test.dart` runs it there on the real app;
// `test/iphone_walk_test.dart` runs it here first, so that a mistake in it
// doesn't cost minutes on GitHub's Mac.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:meal_planner/app/router.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/seed/sample_recipes.dart';
import 'package:meal_planner/features/timers/timer_providers.dart';

/// Walks through the app, which is already open, and calls [shot] with a
/// name at every screen. One screen that fails doesn't stop the others; the
/// failures are thrown together at the end.
Future<void> walkTheApp(
  WidgetTester tester,
  Future<void> Function(String name) shot,
) async {
  final failed = <String>[];

  /// Until nothing moves, or 4 seconds: a page may keep a spinner while the
  /// server doesn't answer.
  Future<void> settle() async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (!tester.binding.hasScheduledFrame) return;
    }
  }

  Future<void> step(String name, Future<void> Function() go) async {
    try {
      await go();
      await settle();
      await shot(name);
    } catch (e) {
      failed.add('$name: $e');
      debugPrint('WALK FAILED $name: $e');
    }
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  Future<void> tap(Finder what) async {
    await tester.tap(what.hitTestable().first);
    await settle();
  }

  final nav = tester.element(find.byType(NavigationBar).first);
  final container = ProviderScope.containerOf(nav, listen: false);
  final router = GoRouter.of(nav);
  Future<void> open(String path) async {
    router.push(path);
    await settle();
  }

  Future<void> back() async {
    router.pop();
    await settle();
  }

  await step('01-plan-empty', () async {});
  await step('02-recipes', () async {
    await loadSampleRecipes(
      container.read(recipeRepositoryProvider),
      container.read(tagRepositoryProvider),
    );
    await tap(tab('Recipes'));
  });

  final recipes = await container
      .read(databaseProvider)
      .select(container.read(databaseProvider).recipes)
      .get();
  final chili = recipes.firstWhere(
    (r) => r.title.contains('hili') && r.ownFoodId == null,
    orElse: () => recipes.firstWhere((r) => r.ownFoodId == null),
  );
  await step('03-recipe', () => open(Paths.recipe(chili.id)));
  await step('04-recipe-editor', () => open(Paths.editRecipe(chili.id)));
  await step('05-recipe-again', back);
  await step('06-new-period', () async {
    await back();
    await tap(tab('Plan'));
    await tap(find.text('Plan meals'));
  });
  await step('06b-plan-sheet', () => tap(find.text('Create')));
  await step('07-plan-made', () => tap(find.text('Generate')));
  await step('08-plan-list', () => tap(find.text('Save plan')));
  await step('09-shopping', () => tap(tab('Shopping')));
  await step('10-pantry', () => tap(find.text('Pantry')));
  await step('11-boards', () => tap(tab('Boards')));
  await step('12-more', () => tap(tab('More')));
  await step('13-account', () => open(Paths.account));
  await step('14-weight', () async {
    await back();
    await open(Paths.weight);
  });
  await step('15-theme', () async {
    await back();
    await open(Paths.looks);
  });
  await step('16-timers', () async {
    await back();
    container.read(timersProvider.notifier).start(label: 'Rice', seconds: 600);
    await open(Paths.timers);
  });
  await step('17-new-timer-keyboard', () async {
    await tap(find.text('New timer'));
    await tester.tap(find.byType(TextField).last);
  });
  for (final t in container.read(timersProvider)) {
    container.read(timersProvider.notifier).remove(t.id);
  }
  await settle();

  if (failed.isNotEmpty) throw TestFailure(failed.join('\n'));
}
