import '../domain/recipes/recipe_draft.dart';

/// Turns a page or text into a recipe draft (D-004). Parsers never save
/// anything: the owner always reviews the draft in the editor first.
abstract interface class RecipeParser {
  /// Null when [source] holds nothing this parser understands.
  ImportedRecipe? parse(String source, {required Uri pageUrl});
}

/// What a parser found. The draft has no photo and no tags yet: the
/// importer downloads [imageUrl] and matches the tag names to the owner's
/// tags.
class ImportedRecipe {
  const ImportedRecipe({
    required this.draft,
    this.imageUrl,
    this.cuisines = const [],
    this.categories = const [],
    this.keywords = const [],
    this.complete = true,
  });

  final RecipeDraft draft;
  final Uri? imageUrl;

  /// `recipeCuisine`: "Italian".
  final List<String> cuisines;

  /// `recipeCategory`: "Dinner", "Main Course", "Dessert".
  final List<String> categories;

  /// `keywords` and `suitableForDiet`: noisy, so only exact tag names count.
  final List<String> keywords;

  /// False when the page had no recipe data, only a title (and maybe a
  /// photo and description) for the owner to finish.
  final bool complete;
}
