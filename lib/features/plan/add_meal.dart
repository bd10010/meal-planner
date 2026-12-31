import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/snack.dart';
import 'dish_picker.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';

/// Adds a meal by hand: which day and meal (starting on [day] and [slot]),
/// then (unless [recipeId] is given, as by "Add to plan" on a recipe)
/// its dishes, as many as wanted ([pickDishes], D-121). With [askWhen]
/// false (a meal's own "+", D-055) it's [day]'s [slot], and only the
/// dishes are asked for; [sidesFirst] when the meal has a dish already.
/// Each feeds as many people as a new plan would. Says where they went,
/// with Undo.
Future<void> addMealInteractive(
  BuildContext context, {
  required PlanRepository repo,
  required Day today,
  Day? day,
  MealSlot slot = MealSlot.dinner,
  bool askWhen = true,
  String? recipeId,
  String? recipeTitle,
  String? variantId,
  bool sidesFirst = false,
}) async {
  assert(askWhen || day != null);
  final when = askWhen
      ? await pickMealTime(
          context,
          today: today,
          title: recipeTitle == null ? 'Add a meal' : 'Add to plan',
          action: recipeId == null ? 'Next' : 'Add',
          day: day,
          slot: slot,
        )
      : (day!, slot);
  if (when == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final foods = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(ownFoodRepositoryProvider);
  final meal = mealName(when.$1, when.$2, today);
  if (recipeId == null) {
    // As many dishes as the meal has: a main, sides, single items (D-121).
    final added = await pickDishes(
      context,
      repo: repo,
      day: when.$1,
      slot: when.$2,
      title: 'For $meal',
      sidesFirst: sidesFirst,
    );
    if (added.isEmpty) return;
    showSnackOn(
      messenger,
      addedText(added, meal),
      actionLabel: 'Undo',
      onAction: () async {
        await repo.deleteMeals([for (final a in added) a.mealId]);
        // And the simple foods it saved for them (D-445).
        await foods.deleteAll([for (final a in added) ?a.madeFoodId]);
      },
    );
    return;
  }
  final people = (await repo.startingSettings()).people;
  final mealId = await repo.addMeal(
    day: when.$1,
    slot: when.$2,
    recipeId: recipeId,
    variantId: variantId,
    servings: people,
    people: people,
  );
  showSnackOn(
    messenger,
    'Added ${recipeTitle ?? 'it'} to $meal',
    actionLabel: 'Undo',
    onAction: () => repo.deleteMeal(mealId),
  );
}
