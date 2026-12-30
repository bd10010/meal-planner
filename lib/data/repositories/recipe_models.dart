import '../../domain/nutrition/serving_nutrition.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../db/database.dart';

/// What the library grid shows, and how it's filtered.
class LibraryFilter {
  const LibraryFilter({
    this.search = '',
    this.tags = const {},
    this.maxMinutes,
    this.favoritesOnly = false,
  });

  final String search;

  /// Selected tags by kind. A recipe matches if it has at least one of the
  /// selected tags of every kind (OR within a kind, AND across kinds).
  final Map<TagKind, Set<String>> tags;

  /// Only recipes whose total time is known and at most this.
  final int? maxMinutes;
  final bool favoritesOnly;

  bool get isEmpty =>
      search.trim().isEmpty &&
      tags.values.every((s) => s.isEmpty) &&
      maxMinutes == null &&
      !favoritesOnly;

  LibraryFilter copyWith({
    String? search,
    Map<TagKind, Set<String>>? tags,
    int? Function()? maxMinutes,
    bool? favoritesOnly,
  }) => LibraryFilter(
    search: search ?? this.search,
    tags: tags ?? this.tags,
    maxMinutes: maxMinutes == null ? this.maxMinutes : maxMinutes(),
    favoritesOnly: favoritesOnly ?? this.favoritesOnly,
  );

  /// Turns one tag on or off.
  LibraryFilter toggleTag(Tag tag) {
    final next = {
      for (final e in tags.entries) e.key: {...e.value},
    };
    final set = next.putIfAbsent(tag.kind, () => {});
    if (!set.remove(tag.id)) set.add(tag.id);
    return copyWith(tags: next);
  }

  bool hasTag(Tag tag) => tags[tag.kind]?.contains(tag.id) ?? false;
}

/// One tile of the library grid.
class RecipeCard {
  const RecipeCard({
    required this.id,
    required this.title,
    required this.isFavorite,
    this.coverPhoto,
    this.totalMinutes,
    this.cuisine,
    this.rating,
    this.kcal,
    this.protein,
    this.cents,
    this.costIsEstimate = false,
    this.versions = 1,
    this.visibility = RecipeVisibility.private,
  });

  final String id;
  final String title;
  final bool isFavorite;
  final String? coverPhoto;
  final int? totalMinutes;

  /// The first cuisine tag (alphabetically), for the placeholder tile.
  final String? cuisine;
  final int? rating;

  /// Calories per serving, as [protein] (shown on the calendar's "+").
  final double? kcal;

  /// Grams of protein per serving: the recipe's own number, else the
  /// estimate's (D-085, D-086); null when neither is known.
  final double? protein;

  /// Cost per serving in cents: the one the owner typed in, else the
  /// estimate's ([costIsEstimate]); null when nothing could be priced.
  final double? cents;
  final bool costIsEstimate;

  /// How many versions its dish has (D-230): the tile stands for all of
  /// them and shows the best tasting one ([id]). 1: no versions.
  final int versions;
  final RecipeVisibility visibility;
}

/// One version of a dish (Chili A, B, C; D-230), for the recipe page's
/// switcher and the Plan tab's.
class RecipeVersion {
  const RecipeVersion({
    required this.id,
    required this.title,
    required this.letter,
    this.rating,
    this.totalMinutes,
  });

  final String id;
  final String title;

  /// A, B, C…: its place in the order added.
  final String letter;
  final int? rating;
  final int? totalMinutes;
}

/// A recipe whose name says it's the same dish as the one being saved
/// (D-230, `dishNameKey`): "Save as Chili D?" asks the editor.
class SameDish {
  const SameDish({
    required this.id,
    required this.title,
    required this.nextLetter,
    required this.exactName,
  });

  /// One of the dish's versions (the best tasting), to join.
  final String id;
  final String title;

  /// The letter the new recipe would get.
  final String nextLetter;

  /// Its name is the same as the other's ([recipeNameKey]): kept apart, it
  /// needs another name (D-027).
  final bool exactName;
}

/// A whole recipe with everything that belongs to it.
class RecipeDetail {
  const RecipeDetail({
    required this.recipe,
    required this.tags,
    required this.variants,
    required this.steps,
    required this.ingredients,
    required this.tools,
    required this.comments,
    this.sides = const [],
    this.goesWith = const [],
  });

  final Recipe recipe;

  /// Sorted by kind, then name.
  final List<Tag> tags;
  final List<RecipeVariant> variants;
  final List<RecipeStep> steps;
  final List<RecipeIngredient> ingredients;
  final List<RecipeTool> tools;

  /// Oldest first.
  final List<Comment> comments;

  /// Its "Goes with" rows as saved, deleted recipes and tags included (so
  /// a save keeps them for Undo).
  final List<RecipeSide> sides;

  /// What the page shows of [sides]: those still there, with their names.
  final List<GoesWithItem> goesWith;

  int? get totalMinutes => effectiveTotalMinutes(
    recipe.totalMinutes,
    recipe.prepMinutes,
    recipe.cookMinutes,
  );

  /// The recipe's own nutrition per serving (from its site or typed in);
  /// empty when it has none and the estimate shows (D-085).
  ServingNutrition get ownNutrition => ServingNutrition(
    kcal: recipe.caloriesPerServing,
    protein: recipe.proteinGramsPerServing,
    fat: recipe.fatGramsPerServing,
    carbs: recipe.carbsGramsPerServing,
  );

  List<Tag> tagsOf(TagKind kind) => [
    for (final t in tags)
      if (t.kind == kind) t,
  ];

  /// The steps for one variant: shared steps plus that variant's own, in
  /// order. With no variant chosen, the shared steps plus the first
  /// variant's.
  List<RecipeStep> stepsFor(String? variantId) {
    final chosen = variantId ?? (variants.isEmpty ? null : variants.first.id);
    return [
      for (final s in steps)
        if (s.variantId == null || s.variantId == chosen) s,
    ];
  }

  /// For the editor.
  RecipeDraft toDraft() => RecipeDraft(
    id: recipe.id,
    title: recipe.title,
    description: recipe.description,
    coverPhoto: recipe.coverPhoto,
    servings: recipe.servings,
    prepMinutes: recipe.prepMinutes,
    cookMinutes: recipe.cookMinutes,
    totalMinutes: recipe.totalMinutes,
    effort: recipe.effort,
    leadTimeMinutes: recipe.leadTimeMinutes,
    advancePrepNotes: recipe.advancePrepNotes,
    fridgeDays: recipe.fridgeDays,
    freezerDays: recipe.freezerDays,
    freezeInstructions: recipe.freezeInstructions,
    reheatInstructions: recipe.reheatInstructions,
    costPerServingCents: recipe.costPerServingCents,
    nutrition: ownNutrition,
    nutritionSource: recipe.nutritionSource,
    autoPlan: recipe.autoPlan,
    sourceType: recipe.sourceType,
    sourceUrl: recipe.sourceUrl,
    notes: recipe.notes,
    tagIds: {for (final t in tags) t.id},
    variants: [
      for (final v in variants)
        VariantDraft(
          id: v.id,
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
          id: s.id,
          text: s.body,
          groupName: s.groupName,
          photo: s.photo,
          timerSeconds: s.timerSeconds,
          variantId: s.variantId,
        ),
    ],
    ingredients: ingredientDrafts,
    tools: [for (final t in tools) t.name],
    sideCount: recipe.sideCount,
    onlyListedSides: recipe.onlyListedSides,
    goesWith: [
      for (final s in sides)
        if (s.sideRecipeId case final id?)
          SideDraft.recipe(id)
        else if (s.sideTagId case final id?)
          SideDraft.tag(id),
    ],
  );

  /// The ingredient lines as drafts: for the editor and the estimate.
  List<IngredientDraft> get ingredientDrafts => [
    for (final i in ingredients) ingredientDraftOf(i),
  ];
}

/// An ingredient row as a draft: for the editor and the estimates.
IngredientDraft ingredientDraftOf(RecipeIngredient i) => IngredientDraft(
  id: i.id,
  rawText: i.rawText,
  name: i.name,
  groupName: i.groupName,
  quantity: i.quantity,
  quantityMax: i.quantityMax,
  unit: i.unit,
  note: i.note,
  optional: i.optional,
);

/// One line of a recipe's "Goes with" list as the page shows it: a side
/// recipe ([recipeId]) or a tag ([tagId]), with its name.
class GoesWithItem {
  const GoesWithItem({this.recipeId, this.tagId, required this.name});

  final String? recipeId;
  final String? tagId;
  final String name;

  bool get isTag => tagId != null;

  SideDraft get draft =>
      recipeId != null ? SideDraft.recipe(recipeId!) : SideDraft.tag(tagId!);
}

/// What the "Goes with" sheet offers: side recipes and the tags they have.
class SideChoices {
  const SideChoices({
    this.recipes = const [],
    this.tags = const [],
    this.items = const [],
  });

  final List<({String id, String title})> recipes;
  final List<Tag> tags;

  /// Single items (D-108): the one-line recipes of the own ingredients.
  final List<({String id, String title})> items;
}
