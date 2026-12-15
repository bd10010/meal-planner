/// A recipe name as compared for duplicates (D-027): case, spacing and the
/// kind of apostrophe don't count, so "Mum’s  Chili" = "mum's chili".
String recipeNameKey(String name) => name
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[’‘`]'), "'")
    .replaceAll(RegExp(r'\s+'), ' ');

/// Thrown when saving a recipe under a name another of the owner's recipes
/// already has (D-027).
class DuplicateRecipeName implements Exception {
  const DuplicateRecipeName(this.existingTitle);

  /// The other recipe's name, as written there.
  final String existingTitle;

  @override
  String toString() => 'You already have a recipe called "$existingTitle"';
}
