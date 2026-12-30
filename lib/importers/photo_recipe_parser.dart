import '../domain/receipts/receipt_ocr.dart';
import 'recipe_page_text.dart';
import 'recipe_parser.dart';
import 'text_recipe_parser.dart';

/// Reads a recipe from photos of it (2c, D-355): the printed lines put in
/// reading order, then the same rules as for copied text (D-026). Like the
/// other importers, it never saves anything (D-004).
class PhotoRecipeParser {
  PhotoRecipeParser({required this.newId});

  final String Function() newId;

  /// Null when there's no text to speak of on the photos. As with copied
  /// text, a recipe that couldn't be sorted has it all in its notes.
  ImportedRecipe? parse(List<OcrPage> pages) {
    final text = recipeTextOfPages(pages);
    if (RegExp(r'\p{L}{2,}', unicode: true).allMatches(text).length < 5) {
      return null;
    }
    return TextRecipeParser(newId: newId).parse(text, photo: true);
  }
}
