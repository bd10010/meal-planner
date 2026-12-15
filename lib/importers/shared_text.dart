import 'links.dart';
import 'recipe_parser.dart';
import 'text_recipe_parser.dart';

/// What a share or a paste holds (D-026).
sealed class Shared {
  const Shared();
}

/// A link to import from (Phase 1b).
final class SharedLink extends Shared {
  const SharedLink(this.url);

  final Uri url;
}

/// A recipe's text, read into a recipe for the editor. When it couldn't be
/// sorted (`recipe.complete` is false), the text is in its notes.
final class SharedRecipe extends Shared {
  const SharedRecipe(this.recipe);

  final ImportedRecipe recipe;
}

/// Too little to be either: one line of text without a link.
final class SharedNothing extends Shared {
  const SharedNothing();
}

/// Decides what [text] is. A recipe's text wins over a link with it: Chrome
/// shares a selection with a link to the highlighted passage, and the
/// owner chose the text. But next to a link, the text needs ingredients to
/// count, since apps share links with a message ("Check out this recipe I
/// found!"). Otherwise the link is imported. Longer text with no recipe
/// found still opens, with the text in the notes.
Shared readShared(
  String text, {
  String? subject,
  required String Function() newId,
}) {
  final link = firstWebLink(text);
  final recipe = TextRecipeParser(
    newId: newId,
  ).parse(text, link: link, subject: subject);
  final ingredients = recipe.draft.ingredients.length;
  final withIngredients =
      ingredients >= 2 || (ingredients == 1 && recipe.draft.steps.isNotEmpty);
  if (recipe.complete && (link == null || withIngredients)) {
    return SharedRecipe(recipe);
  }
  if (link != null) return SharedLink(link);
  final rest = withoutLinks(text).trim();
  final lines = rest.split('\n').where((l) => l.trim().isNotEmpty).length;
  if (lines >= 3 || rest.length >= 120) return SharedRecipe(recipe);
  return const SharedNothing();
}
