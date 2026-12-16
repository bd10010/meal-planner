import 'package:flutter/material.dart';

import '../../data/providers.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../common/snack.dart';
import 'plan_format.dart';
import 'plan_pickers.dart';

/// Adds a meal by hand: which day and meal (starting on [day] and [slot]),
/// then (unless [recipeId] is given, as by "Add to plan" on a recipe)
/// which recipe. It feeds as many people as a new plan would. Says where
/// it went, with Undo.
Future<void> addMealInteractive(
  BuildContext context, {
  required PlanRepository repo,
  required Day today,
  Day? day,
  MealSlot slot = MealSlot.dinner,
  String? recipeId,
  String? recipeTitle,
  String? variantId,
}) async {
  final when = await pickMealTime(
    context,
    today: today,
    title: recipeTitle == null ? 'Add a meal' : 'Add to plan',
    action: recipeId == null ? 'Next' : 'Add',
    day: day,
    slot: slot,
  );
  if (when == null || !context.mounted) return;
  var id = recipeId, title = recipeTitle;
  if (id == null) {
    final card = await pickRecipe(context);
    if (card == null || !context.mounted) return;
    (id, title) = (card.id, card.title);
  }
  final messenger = ScaffoldMessenger.of(context);
  final people = (await repo.startingSettings()).people;
  final mealId = await repo.addMeal(
    day: when.$1,
    slot: when.$2,
    recipeId: id,
    variantId: variantId,
    servings: people,
    people: people,
  );
  showSnackOn(
    messenger,
    'Added ${title ?? 'it'} to ${mealName(when.$1, when.$2, today)}',
    actionLabel: 'Undo',
    onAction: () => repo.deleteMeal(mealId),
  );
}
