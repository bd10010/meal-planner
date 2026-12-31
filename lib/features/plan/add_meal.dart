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
///
/// Dishes added to a meal that's over were eaten already (D-455): they're
/// Made at once, so nothing is bought for them and what was at home comes
/// off the pantry. The message then has "Not yet" in place of Undo.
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
  final container = ProviderScope.containerOf(context, listen: false);
  final times = container.read(mealTimeRepositoryProvider);
  final foods = container.read(ownFoodRepositoryProvider);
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
    final ids = [for (final a in added) a.mealId];
    if (await _markEaten(repo, times, when, ids)) {
      _sayEaten(messenger, repo, addedText(added, meal), ids);
      return;
    }
    showSnackOn(
      messenger,
      addedText(added, meal),
      actionLabel: 'Undo',
      onAction: () async {
        await repo.deleteMeals(ids);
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
  final text = 'Added ${recipeTitle ?? 'it'} to $meal';
  if (await _markEaten(repo, times, when, [mealId])) {
    _sayEaten(messenger, repo, text, [mealId]);
    return;
  }
  showSnackOn(
    messenger,
    text,
    actionLabel: 'Undo',
    onAction: () => repo.deleteMeal(mealId),
  );
}

/// Marks the dishes [ids] made when their meal is over; whether it is.
Future<bool> _markEaten(
  PlanRepository repo,
  MealTimeRepository times,
  (Day, MealSlot) when,
  List<String> ids,
) async {
  if (!await times.isOver(when.$1, when.$2)) return false;
  for (final id in ids) {
    await repo.setStatus(id, MealStatus.made);
  }
  return true;
}

void _sayEaten(
  ScaffoldMessengerState messenger,
  PlanRepository repo,
  String added,
  List<String> ids,
) => showSnackOn(
  messenger,
  '$added as already eaten',
  actionLabel: 'Not yet',
  onAction: () async {
    for (final id in ids) {
      await repo.setStatus(id, MealStatus.planned);
    }
  },
);
