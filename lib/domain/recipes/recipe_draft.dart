import '../nutrition/serving_nutrition.dart';
import 'recipe_enums.dart';

/// A complete recipe as the editor (and, from Phase 1b, the importers)
/// produce it, before it's saved. The repository turns it into rows.
///
/// Child items carry ids so that steps can point at a variant. Saving a
/// recipe replaces all its child rows (D-018), keeping these ids.
class RecipeDraft {
  const RecipeDraft({
    this.id,
    required this.title,
    this.description,
    this.coverPhoto,
    this.servings = 4,
    this.prepMinutes,
    this.cookMinutes,
    this.totalMinutes,
    this.effort,
    this.leadTimeMinutes,
    this.advancePrepNotes,
    this.fridgeDays,
    this.freezerDays,
    this.freezeInstructions,
    this.reheatInstructions,
    this.costPerServingCents,
    this.nutrition = const ServingNutrition(),
    this.nutritionSource,
    this.autoPlan = true,
    this.sourceType = RecipeSource.manual,
    this.sourceUrl,
    this.notes,
    this.tagIds = const {},
    this.variants = const [],
    this.steps = const [],
    this.ingredients = const [],
    this.tools = const [],
    this.sideCount = 0,
    this.onlyListedSides = false,
    this.goesWith = const [],
  });

  /// Null for a recipe that hasn't been saved yet.
  final String? id;
  final String title;
  final String? description;

  /// Path relative to the app's documents folder, e.g. `photos/<uuid>.jpg`.
  final String? coverPhoto;
  final int servings;
  final int? prepMinutes;
  final int? cookMinutes;

  /// Only when it differs from prep + cook (e.g. includes resting time).
  final int? totalMinutes;
  final Effort? effort;

  /// How long before the meal the advance prep has to start (marinate,
  /// thaw, soak). Null when there's no advance prep.
  final int? leadTimeMinutes;
  final String? advancePrepNotes;
  final int? fridgeDays;
  final int? freezerDays;
  final String? freezeInstructions;
  final String? reheatInstructions;
  final int? costPerServingCents;

  /// The recipe's own nutrition per serving, from its site or typed in;
  /// empty = the estimate (D-083, D-085).
  final ServingNutrition nutrition;

  /// Where [nutrition] came from; null when it's empty.
  final NutritionSource? nutritionSource;

  /// False = "don't auto-plan": kept in the library, never picked by the
  /// planner (D-009).
  final bool autoPlan;
  final RecipeSource sourceType;
  final String? sourceUrl;
  final String? notes;
  final Set<String> tagIds;
  final List<VariantDraft> variants;
  final List<StepDraft> steps;
  final List<IngredientDraft> ingredients;
  final List<String> tools;

  /// How many sides the planner adds with it; 0 = none (D-115).
  final int sideCount;

  /// Sides only from [goesWith], even when a plan asks for random ones.
  final bool onlyListedSides;

  /// Its "Goes with" list: side recipes and tags, in order (D-115).
  final List<SideDraft> goesWith;

  /// The same draft with a photo and tags, which an importer adds after
  /// parsing. (Not a general copyWith: nothing else needs one yet.)
  RecipeDraft withPhotoAndTags({String? coverPhoto, Set<String>? tagIds}) =>
      RecipeDraft(
        id: id,
        title: title,
        description: description,
        coverPhoto: coverPhoto ?? this.coverPhoto,
        servings: servings,
        prepMinutes: prepMinutes,
        cookMinutes: cookMinutes,
        totalMinutes: totalMinutes,
        effort: effort,
        leadTimeMinutes: leadTimeMinutes,
        advancePrepNotes: advancePrepNotes,
        fridgeDays: fridgeDays,
        freezerDays: freezerDays,
        freezeInstructions: freezeInstructions,
        reheatInstructions: reheatInstructions,
        costPerServingCents: costPerServingCents,
        nutrition: nutrition,
        nutritionSource: nutritionSource,
        autoPlan: autoPlan,
        sourceType: sourceType,
        sourceUrl: sourceUrl,
        notes: notes,
        tagIds: tagIds ?? this.tagIds,
        variants: variants,
        steps: steps,
        ingredients: ingredients,
        tools: tools,
        sideCount: sideCount,
        onlyListedSides: onlyListedSides,
        goesWith: goesWith,
      );

  /// A copy to save as a recipe of its own (D-387): new ids for it and its
  /// parts, and photos of its own from [copyPhoto] (null when a photo is
  /// gone).
  RecipeDraft asCopy({
    required String Function() newId,
    required String? Function(String path) copyPhoto,
  }) {
    String? photo(String? path) => path == null ? null : copyPhoto(path);
    final variantIds = {for (final v in variants) v.id: newId()};
    return RecipeDraft(
      title: title,
      description: description,
      coverPhoto: photo(coverPhoto),
      servings: servings,
      prepMinutes: prepMinutes,
      cookMinutes: cookMinutes,
      totalMinutes: totalMinutes,
      effort: effort,
      leadTimeMinutes: leadTimeMinutes,
      advancePrepNotes: advancePrepNotes,
      fridgeDays: fridgeDays,
      freezerDays: freezerDays,
      freezeInstructions: freezeInstructions,
      reheatInstructions: reheatInstructions,
      costPerServingCents: costPerServingCents,
      nutrition: nutrition,
      nutritionSource: nutritionSource,
      autoPlan: autoPlan,
      sourceType: sourceType,
      sourceUrl: sourceUrl,
      notes: notes,
      tagIds: tagIds,
      variants: [
        for (final v in variants)
          VariantDraft(
            id: variantIds[v.id]!,
            name: v.name,
            methodTagId: v.methodTagId,
            prepMinutes: v.prepMinutes,
            cookMinutes: v.cookMinutes,
            totalMinutes: v.totalMinutes,
          ),
      ],
      steps: [
        for (final s in steps)
          StepDraft(
            id: newId(),
            text: s.text,
            groupName: s.groupName,
            photo: photo(s.photo),
            timerSeconds: s.timerSeconds,
            variantId: variantIds[s.variantId],
          ),
      ],
      ingredients: [
        for (final i in ingredients)
          IngredientDraft(
            id: newId(),
            rawText: i.rawText,
            name: i.name,
            groupName: i.groupName,
            quantity: i.quantity,
            quantityMax: i.quantityMax,
            unit: i.unit,
            note: i.note,
            optional: i.optional,
          ),
      ],
      tools: tools,
      sideCount: sideCount,
      onlyListedSides: onlyListedSides,
      goesWith: goesWith,
    );
  }

  /// The same draft with other sides (the recipe page's "Goes with").
  RecipeDraft withSides({
    required int sideCount,
    required bool onlyListedSides,
    required List<SideDraft> goesWith,
  }) => RecipeDraft(
    id: id,
    title: title,
    description: description,
    coverPhoto: coverPhoto,
    servings: servings,
    prepMinutes: prepMinutes,
    cookMinutes: cookMinutes,
    totalMinutes: totalMinutes,
    effort: effort,
    leadTimeMinutes: leadTimeMinutes,
    advancePrepNotes: advancePrepNotes,
    fridgeDays: fridgeDays,
    freezerDays: freezerDays,
    freezeInstructions: freezeInstructions,
    reheatInstructions: reheatInstructions,
    costPerServingCents: costPerServingCents,
    nutrition: nutrition,
    nutritionSource: nutritionSource,
    autoPlan: autoPlan,
    sourceType: sourceType,
    sourceUrl: sourceUrl,
    notes: notes,
    tagIds: tagIds,
    variants: variants,
    steps: steps,
    ingredients: ingredients,
    tools: tools,
    sideCount: sideCount,
    onlyListedSides: onlyListedSides,
    goesWith: goesWith,
  );
}

/// The most sides one recipe can ask for.
const maxSides = 6;

/// One line of a recipe's "Goes with" list: a side recipe or a tag (every
/// recipe with it). Exactly one is set.
class SideDraft {
  const SideDraft.recipe(String this.recipeId) : tagId = null;
  const SideDraft.tag(String this.tagId) : recipeId = null;

  final String? recipeId;
  final String? tagId;

  @override
  bool operator ==(Object other) =>
      other is SideDraft && other.recipeId == recipeId && other.tagId == tagId;

  @override
  int get hashCode => Object.hash(recipeId, tagId);
}

/// Another way to cook the same recipe, e.g. "Air fryer" instead of "Oven".
class VariantDraft {
  const VariantDraft({
    required this.id,
    required this.name,
    this.methodTagId,
    this.prepMinutes,
    this.cookMinutes,
    this.totalMinutes,
  });

  final String id;
  final String name;
  final String? methodTagId;
  final int? prepMinutes;
  final int? cookMinutes;
  final int? totalMinutes;
}

class StepDraft {
  const StepDraft({
    required this.id,
    required this.text,
    this.groupName,
    this.photo,
    this.timerSeconds,
    this.variantId,
  });

  final String id;
  final String text;

  /// Section heading, e.g. "For the sauce".
  final String? groupName;
  final String? photo;
  final int? timerSeconds;

  /// Null = the step applies to every variant.
  final String? variantId;
}

class IngredientDraft {
  const IngredientDraft({
    required this.id,
    required this.rawText,
    required this.name,
    this.groupName,
    this.quantity,
    this.quantityMax,
    this.unit,
    this.note,
    this.optional = false,
  });

  final String id;

  /// The line as typed; the editor shows these lines again.
  final String rawText;
  final String name;
  final String? groupName;
  final double? quantity;

  /// Upper end of a range ("2-3 cloves"), else null.
  final double? quantityMax;

  /// A unit key from `units.dart` (e.g. `cup`), or null for plain counts.
  final String? unit;
  final String? note;
  final bool optional;
}

/// Total time for display and filters: the explicit total, else prep + cook,
/// else whichever is known.
int? effectiveTotalMinutes(int? total, int? prep, int? cook) {
  if (total != null) return total;
  if (prep != null && cook != null) return prep + cook;
  return prep ?? cook;
}

/// Total time of one way to cook a recipe: the recipe's own (no variant
/// times given) or a variant's. A variant's own times win; what it leaves
/// blank comes from the recipe. The recipe's explicit total only counts when
/// the variant has no times of its own (it was written for the default way).
/// The recipe page and the planner both use this, so a time limit and the
/// time shown always agree.
int? wayTotalMinutes({
  int? total,
  int? prep,
  int? cook,
  int? variantTotal,
  int? variantPrep,
  int? variantCook,
}) {
  final variantHasTimes = (variantPrep ?? variantCook ?? variantTotal) != null;
  return effectiveTotalMinutes(
    variantTotal ?? (variantHasTimes ? null : total),
    variantPrep ?? prep,
    variantCook ?? cook,
  );
}
