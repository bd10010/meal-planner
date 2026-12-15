import '../ingredients/ingredient_line_parser.dart';
import 'recipe_draft.dart';

/// Turns the editor's ingredient box (one line per ingredient, "Sauce:"
/// lines as group headings) into ingredient drafts. [newId] makes ids for
/// lines that are new; [keepIds] gives existing lines (by raw text) their
/// old ids back, so editing doesn't churn ids.
List<IngredientDraft> ingredientDraftsFromText(
  String text, {
  required String Function() newId,
  Map<String, String> keepIds = const {},
}) {
  final out = <IngredientDraft>[];
  final unusedIds = {...keepIds};
  String? group;
  for (final line in parseIngredientLines(text)) {
    switch (line) {
      case HeadingLine(:final name):
        group = name;
      case IngredientLine():
        out.add(
          IngredientDraft(
            id: unusedIds.remove(line.raw) ?? newId(),
            rawText: line.raw,
            name: line.name,
            groupName: group,
            quantity: line.quantity,
            quantityMax: line.quantityMax,
            unit: line.unit,
            note: line.note,
            optional: line.optional,
          ),
        );
    }
  }
  return out;
}

/// The reverse, for editing: the typed lines, with a "Group:" line wherever
/// the group changes.
String ingredientTextFromDrafts(List<IngredientDraft> list) {
  final lines = <String>[];
  String? group;
  for (final i in list) {
    if (i.groupName != group) {
      group = i.groupName;
      if (group != null) {
        if (lines.isNotEmpty) lines.add('');
        lines.add('$group:');
      }
    }
    lines.add(i.rawText);
  }
  return lines.join('\n');
}

/// Steps typed or pasted as text: one step per non-blank line, with any
/// leading "1." / "Step 2:" numbering removed.
List<String> stepTextsFromPaste(String text) => [
  for (final line in text.split('\n'))
    if (line.trim().isNotEmpty)
      line.trim().replaceFirst(
        RegExp(r'^(step\s*)?\d+\s*[.):-]\s*', caseSensitive: false),
        '',
      ),
];
