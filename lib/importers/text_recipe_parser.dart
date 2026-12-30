import '../domain/recipes/ingredient_text.dart';
import '../domain/recipes/recipe_draft.dart';
import '../domain/recipes/recipe_enums.dart';
import 'iso_duration.dart';
import 'links.dart';
import 'recipe_parser.dart';
import 'schema_recipe.dart' show servingsFrom, tidyIngredientLine;

/// Reads a recipe from plain text: text selected on a page and shared to the
/// app, or copied and then pasted with "Paste a recipe" (D-026). It covers
/// sites that refuse apps and pages without recipe data.
///
/// It uses rules only, with no AI. Copied recipe cards look much alike: the
/// name, some labelled facts ("Servings 4", "Prep Time: 10 mins"), then
/// sections under headings ("Ingredients", "Instructions", "Notes"). Buttons
/// and widgets copy along as text ("Print Recipe", "1x 2x 3x", "Cook Mode")
/// and are dropped. Text without headings is judged line by line: a quantity
/// first means an ingredient; a numbered line or a sentence means a step.
///
/// Like the other importers, it never saves anything (D-004).
class TextRecipeParser {
  TextRecipeParser({required this.newId});

  final String Function() newId;

  /// Always returns a recipe. It is `complete` when it has at least two
  /// ingredients, two steps, or one of each. Otherwise all of [text] goes
  /// into the notes, for the owner to sort out. [link] is the page the text
  /// came from (by default, the first link in it). [subject] is the share's
  /// subject, usually the page's title. [photo]: the text is a photographed
  /// page's (D-355), where a printed web address isn't the recipe's source.
  ImportedRecipe parse(
    String text, {
    Uri? link,
    String? subject,
    bool photo = false,
  }) {
    if (!photo) link ??= firstWebLink(text);
    final lines = _lines(text);
    final facts = _Facts();
    final head = <String>[];
    final ingredientLines = <String>[];
    final stepLines = <String>[];
    final notes = <String>[];
    final tools = <String>[];
    final description = <String>[];
    var section = RecipeSection.head;
    var sawIngredients = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final heading = recipeSectionOf(line);
      if (heading != null) {
        section = heading;
        if (heading == RecipeSection.ingredients) sawIngredients = true;
        // "Storage & Reheating" says what the notes below it are about.
        if (heading == RecipeSection.notes &&
            !_plainNotes.contains(_key(line))) {
          notes.add(line);
        }
        continue;
      }
      if (section != RecipeSection.notes) {
        final strict =
            section == RecipeSection.ingredients ||
            section == RecipeSection.steps;
        if (facts.read(line, strict: strict)) continue;
      }
      if (_isNoise(line, strict: section != RecipeSection.notes)) continue;
      switch (section) {
        case RecipeSection.head:
          head.add(line);
        case RecipeSection.ingredients:
          // Steps right after the ingredients, without their own heading.
          final next = i + 1 < lines.length ? lines[i + 1] : '';
          if (ingredientLines.isNotEmpty &&
              (_numbered(line) || (_sentence(line) && _sentence(next)))) {
            section = RecipeSection.steps;
            stepLines.add(line);
          } else {
            ingredientLines.add(line);
          }
        case RecipeSection.steps:
          stepLines.add(line);
        case RecipeSection.notes:
          notes.add(line);
        case RecipeSection.tools:
          if (_words(line) <= 6) tools.add(_unbullet(line));
        case RecipeSection.description:
          description.add(line);
        case RecipeSection.skip:
          break;
      }
    }

    // Without an "Ingredients" heading, the lines before any heading are
    // judged one by one. With one, they only hold the name.
    final loose = sawIngredients ? null : _Loose.read(head);
    final title = sawIngredients
        ? head.where(_titleLike).firstOrNull
        : loose!.title;
    final ingredients = ingredientDraftsFromText(
      _ingredientTexts(
        sawIngredients ? ingredientLines : loose!.ingredients,
      ).join('\n'),
      newId: newId,
    );
    final steps = _stepDrafts(
      stepLines.isNotEmpty ? stepLines : loose?.steps ?? const [],
    );
    final complete =
        ingredients.length >= 2 ||
        steps.length >= 2 ||
        (ingredients.isNotEmpty && steps.isNotEmpty);

    final aboutText = [
      ...description,
      ...?loose?.description,
      // A page's introduction. (On copied text it's a blog post's.)
      if (photo && sawIngredients) ...head.where(_sentence),
    ].join('\n');
    final computed = effectiveTotalMinutes(null, facts.prep, facts.cook);
    final fromSubject = _subjectTitle(subject, link);
    final fromLink = link == null ? null : titleFromLink(link);
    return ImportedRecipe(
      draft: RecipeDraft(
        title: title ?? fromSubject ?? fromLink ?? '',
        // A long one is a blog post's text, not a description.
        description: !complete || aboutText.isEmpty || aboutText.length > 500
            ? null
            : aboutText,
        servings: facts.servings ?? 4,
        prepMinutes: facts.prep,
        cookMinutes: facts.cook,
        totalMinutes: facts.total != null && facts.total != computed
            ? facts.total
            : null,
        sourceType: photo
            ? RecipeSource.photo
            : link == null
            ? RecipeSource.manual
            : RecipeSource.url,
        sourceUrl: link?.toString(),
        notes: complete
            ? (notes.isEmpty ? null : notes.join('\n'))
            : lines.join('\n'),
        ingredients: complete ? ingredients : const [],
        steps: complete ? steps : const [],
        tools: complete ? tools : const [],
      ),
      cuisines: facts.cuisines,
      categories: facts.categories,
      keywords: facts.keywords,
      complete: complete,
    );
  }

  /// Ingredient lines tidied: bullets, price notes ("($0.18*)") and plugin
  /// brackets go. Group names become "Name:" headings: "For the sauce", and
  /// lines like "Cajun Seasoning" that sit above a list of quantities.
  List<String> _ingredientTexts(List<String> lines) {
    final out = <String>[];
    var grouped = false;
    final clean = [for (final l in lines) _cleanIngredient(l)];
    for (var i = 0; i < clean.length; i++) {
      final s = clean[i];
      if (s.isEmpty) continue;
      final next = i + 1 < clean.length ? clean[i + 1] : '';
      final forThe =
          RegExp(r'^for\s', caseSensitive: false).hasMatch(s) &&
          !_hasDigit(s) &&
          _words(s) <= 6;
      if (forThe ||
          (s.endsWith(':') && !_startsWithQuantity(s)) ||
          ((out.isEmpty || grouped) &&
              _groupLike(s) &&
              _startsWithQuantity(next))) {
        out.add(s.endsWith(':') ? s : '$s:');
        grouped = true;
      } else {
        out.add(s);
      }
    }
    return out;
  }

  /// One step per line, without numbering. A short line ending in ":", or
  /// a short title above the steps ("Make the Sauce"), names the steps
  /// below it.
  List<StepDraft> _stepDrafts(List<String> lines) {
    final out = <StepDraft>[];
    String? group;
    for (var i = 0; i < lines.length; i++) {
      final s = _unbullet(lines[i]);
      // "1", "Step 2": numbering on a line of its own.
      if (RegExp(
        r'^(?:step\s*)?\d{1,2}[.):]?$',
        caseSensitive: false,
      ).hasMatch(s)) {
        continue;
      }
      if (s.endsWith(':') && _words(s) <= 6) {
        group = s.substring(0, s.length - 1).trim();
        continue;
      }
      if (i + 1 < lines.length &&
          _groupLike(s) &&
          !_groupLike(_unbullet(lines[i + 1]))) {
        group = s;
        continue;
      }
      for (final t in stepTextsFromPaste(s)) {
        out.add(StepDraft(id: newId(), text: t, groupName: group));
      }
    }
    return out;
  }
}

/// The parts of a recipe that headings start.
enum RecipeSection { head, ingredients, steps, notes, tools, description, skip }

/// The text's non-blank lines, tidied. Links are left out (they're the
/// source, not the recipe), and so are the quotes Chrome puts around a
/// shared selection.
List<String> _lines(String text) {
  final lines = [
    for (final l in withoutLinks(text).split(RegExp(r'\r\n|\r|\n')))
      if (l.replaceAll(RegExp(r'[\s ]+'), ' ').trim() case final t
          when t.isNotEmpty)
        t,
  ];
  if (lines.isNotEmpty &&
      RegExp(r'^["“]').hasMatch(lines.first) &&
      RegExp(r'["”]$').hasMatch(lines.last)) {
    lines.first = lines.first.substring(1).trim();
    lines.last = lines.last.substring(0, lines.last.length - 1).trim();
    lines.removeWhere((l) => l.isEmpty);
  }
  return lines;
}

/// A line in lower case without symbols at either end, for comparing.
String _key(String line) => line
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll(RegExp(r"^[^\p{L}\p{N}']+|[^\p{L}\p{N}']+$", unicode: true), '')
    .replaceAll(RegExp(r'\s+'), ' ');

/// The section a heading line starts, or null when it isn't one.
RecipeSection? recipeSectionOf(String line) {
  if (line.length > 40) return null;
  final key = _key(
    line
        // "Ingredients (makes 12)", "Ingredients 1x 2x 3x"
        .replaceFirst(RegExp(r'\s*\([^)]*\)\s*$'), '')
        .replaceFirst(
          RegExp(r'(\s*\d(\.\d+)?x)+\s*$', caseSensitive: false),
          '',
        ),
  );
  return switch (key) {
    'ingredients' ||
    'ingredient list' ||
    'ingredients list' ||
    "what you'll need" ||
    "you'll need" ||
    'you will need' ||
    'what you need' => RecipeSection.ingredients,
    'instructions' ||
    'directions' ||
    'method' ||
    'steps' ||
    'preparation' ||
    'procedure' ||
    'how to make it' ||
    'how to make' ||
    'cooking instructions' ||
    'recipe instructions' => RecipeSection.steps,
    'notes' ||
    'recipe notes' ||
    "cook's notes" ||
    "chef's notes" ||
    'tips' ||
    'notes & tips' ||
    'tips & notes' ||
    'storage' ||
    'storage & reheating' ||
    'storage and reheating' ||
    'make ahead' ||
    'variations' ||
    'substitutions' => RecipeSection.notes,
    'equipment' ||
    'tools' ||
    'equipment needed' ||
    'kitchen tools' => RecipeSection.tools,
    'description' || 'about this recipe' => RecipeSection.description,
    'nutrition' ||
    'nutrition facts' ||
    'nutrition information' ||
    'nutritional information' ||
    'nutrition info' ||
    'comments' ||
    'reviews' ||
    'related recipes' ||
    'more recipes' ||
    'you may also like' => RecipeSection.skip,
    _ => null,
  };
}

/// Notes headings that say nothing about the notes below them.
const _plainNotes = {'notes', 'recipe notes', "cook's notes", "chef's notes"};

/// Buttons and widgets that copy along with a recipe card.
const _noiseLines = {
  'save', 'save recipe', 'saved', 'recipe saved', 'print', 'print recipe', //
  'pin', 'pin recipe', 'pin it', 'rate', 'rate recipe', 'rate this recipe',
  'rate the recipe', 'read the reviews', 'leave a review', 'jump to recipe',
  'jump to video', 'skip to recipe', 'skip to content',
  'skip to main content', 'video', 'play video', 'watch video',
  'watch the video', 'share', 'email', 'email me this recipe', 'send',
  'keep screen awake',
  'units', 'us', 'usm', 'metric', 'us customary', 'us customary metric',
  'imperial', 'on', 'off', 'scale', 'buy now', 'shop now', 'join now',
  'add to google favorites', 'add to shopping list', 'add to collection',
  'go to collections', 'menu', 'search', 'home',
};

/// Ratings, size buttons and switches.
final _noisePatterns = [
  // "4.64 from 515 votes", "4.8 out of 5 stars"
  RegExp(
    r'^[\d.]+\s*(?:from|out of|/)\s*[\d,.]+\s*(?:votes?|reviews?|ratings?|stars?)',
    caseSensitive: false,
  ),
  // "5 Stars 4 Stars 3 Stars 2 Stars 1 Star" (but not "2 star anise")
  RegExp(r'^(?:[\d.]+\s*stars?\s*)+$', caseSensitive: false),
  // "4.8 stars (361 reviews)"
  RegExp(
    r'^[\d.]+\s*stars?\s*\(?[\d,]+\s*(?:reviews?|ratings?|votes?)',
    caseSensitive: false,
  ),
  // "361 reviews"
  RegExp(
    r'^\(?[\d,]+\s*(?:reviews?|ratings?|votes?)\)?$',
    caseSensitive: false,
  ),
  // The screen-awake switch: "Cook Mode Prevent screen from sleeping"
  RegExp(r'^cook ?mode\b', caseSensitive: false),
  RegExp(r'^prevent (?:your )?screen from', caseSensitive: false),
  // The size buttons: "1x 2x 3x"
  RegExp(r'^(?:[\d.]+\s*x\s*)+$', caseSensitive: false),
];

/// Sign-up forms and shop links in the middle of a card. Not used on notes,
/// which may mention such things for a reason.
final _junk = RegExp(
  r'\b(?:javascript|subscribe|newsletter|inbox|sign up|permalink|affiliate'
  r'|privacy policy|advertisement)\b',
  caseSensitive: false,
);

bool _isNoise(String line, {required bool strict}) {
  final key = _key(line);
  if (key.isEmpty || _noiseLines.contains(key)) return true;
  if (_noisePatterns.any((r) => r.hasMatch(key))) return true;
  return strict && _junk.hasMatch(line);
}

/// The labelled facts a recipe card lists: times, servings, and the
/// cuisine and category (for matching tags).
class _Facts {
  int? prep;
  int? cook;
  int? total;
  int? servings;
  final cuisines = <String>[];
  final categories = <String>[];
  final keywords = <String>[];

  static final _time = RegExp(
    r'^(prep(?:aration)?|cook(?:ing)?|bake|baking|total|ready in|active'
    r'|inactive|hands[- ]on|rest(?:ing)?|chill(?:ing)?|marinat(?:e|ing)'
    r'|rise|rising|cool(?:ing)?|freez(?:e|ing)|additional|setting)'
    r'(\s+time)?\s*([:：-])?\s*(.+)$',
    caseSensitive: false,
  );
  static final _yield = RegExp(
    r'^(servings?|serves|yields?|makes|portions?)\s*([:：])?\s*(.+)$',
    caseSensitive: false,
  );
  static final _tags = RegExp(
    r'^(course|category|categories|meal type|cuisine|keywords?|diet)'
    r'\s*([:：])?\s+(.{1,60})$',
    caseSensitive: false,
  );

  /// Labels that start ordinary names too ("Diet Coke Chicken"), so they
  /// need their colon.
  static const _colonTags = {'keyword', 'keywords', 'diet'};

  /// Facts nobody needs: "Author: …", "Cost $7.64 recipe / $1.91 serving".
  static final _unused = RegExp(
    r'^(author|recipe by|cost|calories|method|serving size)\s*([:：])?\s+\S',
    caseSensitive: false,
  );

  /// Whether [line] was a fact (now noted, or not needed). In [strict]
  /// sections (ingredients and steps), only labels with a colon or "time"
  /// count, so "Cook 10 minutes." stays a step.
  bool read(String line, {required bool strict}) {
    if (line.length > 80) return false;
    final s = _unbullet(line);
    if (_time.firstMatch(s) case final m?
        when (!strict || m[2] != null || m[3] != null) &&
            _durationOnly(m[4]!)) {
      final minutes = durationMinutes(m[4]);
      final label = m[1]!.toLowerCase();
      if (label.startsWith('prep')) {
        prep ??= minutes;
      } else if (label.startsWith('cook') || label.startsWith('bak')) {
        cook ??= minutes;
      } else if (label == 'total' || label == 'ready in') {
        total ??= minutes;
      }
      return true;
    }
    if (_yield.firstMatch(s) case final m?
        when (!strict || m[2] != null) &&
            m[3]!.length <= 30 &&
            _hasDigit(m[3]!) &&
            !m[3]!.endsWith('.')) {
      servings ??= servingsFrom([m[3]!]);
      return true;
    }
    if (_tags.firstMatch(s) case final m?
        when m[2] != null ||
            (!_colonTags.contains(m[1]!.toLowerCase()) &&
                (!strict || _shortValue(m[3]!)))) {
      final names = [
        for (final n in m[3]!.split(RegExp(r'\s*[,;]\s*')))
          if (n.trim().isNotEmpty) n.trim(),
      ];
      switch (m[1]!.toLowerCase()) {
        case 'cuisine':
          cuisines.addAll(names);
        case 'keyword' || 'keywords' || 'diet':
          keywords.addAll(names);
        default:
          categories.addAll(names);
      }
      return true;
    }
    final unused = _unused.firstMatch(s);
    return unused != null && (!strict || unused[2] != null);
  }

  /// "Main Course" after "Course": a few words, not a sentence.
  static bool _shortValue(String s) =>
      _words(s) <= 4 && !RegExp(r'[.!?]$').hasMatch(s);

  /// "10 minutes mins", "1 hour, 15 minutes": nothing but a duration.
  static bool _durationOnly(String s) =>
      _hasDigit(s) &&
      s
          .toLowerCase()
          .replaceAll(
            RegExp(
              r'\d+|hours?|hrs?|minutes?|mins?|\bh\b|\bm\b|\band\b|[\s,.]',
            ),
            '',
          )
          .isEmpty;
}

/// Lines of text without headings, sorted one by one.
class _Loose {
  _Loose._();

  String? title;
  final ingredients = <String>[];
  final steps = <String>[];
  final description = <String>[];

  static _Loose read(List<String> lines) {
    final out = _Loose._();
    final kinds = [for (final l in lines) _kindOf(l)];
    final firstIngredient = kinds.indexOf(_Kind.ingredient);
    _Kind? last;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      switch (kinds[i]) {
        case _Kind.ingredient:
          out.ingredients.add(line);
          last = _Kind.ingredient;
        case _Kind.step:
          // Sentences before the first ingredient introduce the recipe.
          if (last == null && i < firstIngredient && !_numbered(line)) {
            out.description.add(line);
          } else {
            out.steps.add(line);
            last = _Kind.step;
          }
        case _Kind.heading:
          // A group name, for whichever list comes next.
          final next = kinds
              .skip(i + 1)
              .where((k) => k == _Kind.ingredient || k == _Kind.step)
              .firstOrNull;
          (next == _Kind.ingredient ? out.ingredients : out.steps).add(line);
        case _Kind.short:
          if (last == null) {
            if (_titleLike(line)) out.title ??= line;
          } else {
            // "salt and pepper" in a list of ingredients; "Enjoy" after
            // the steps.
            (last == _Kind.ingredient ? out.ingredients : out.steps).add(line);
          }
      }
    }
    return out;
  }

  static _Kind _kindOf(String line) {
    final s = _unbullet(line);
    if (_numbered(s)) return _Kind.step;
    if (_startsWithQuantity(s)) return _Kind.ingredient;
    if (s.endsWith(':') && _words(s) <= 6) return _Kind.heading;
    if (_sentence(s)) return _Kind.step;
    if (s != line ||
        RegExp(r'\bto taste\b', caseSensitive: false).hasMatch(s)) {
      return _Kind.ingredient; // Bulleted, or "salt, to taste".
    }
    if (_words(s) <= 12 && !RegExp(r'[.!?]$').hasMatch(s)) return _Kind.short;
    return _Kind.step;
  }
}

enum _Kind { ingredient, step, heading, short }

final _bullet = RegExp(r'^[-*•·▢□☐◦‣⁃▪●○✓✔]+\s*');

String _unbullet(String line) => line.replaceFirst(_bullet, '').trim();

/// Bullets, price notes and plugin brackets out of an ingredient line.
String _cleanIngredient(String line) => tidyIngredientLine(
  _unbullet(line)
  // Budget Bytes: "($0.18*)", "(diced, $0.95)"
  .replaceAll(RegExp(r'\s*,?\s*\$\d+(?:\.\d+)?\**(?=\s*\))'), ''),
);

bool _hasDigit(String s) => RegExp(r'\d').hasMatch(s);

int _words(String s) =>
    s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

/// "2 cups", "½ tsp", "a pinch of"; not "5-Minute Mug Cake".
bool _startsWithQuantity(String s) {
  final t = _unbullet(s);
  return RegExp(
        r'^(?:[\d½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞]|(?:an?\s+)?(?:pinch|dash|handful|splash'
        r'|sprig|bunch|few)\b)',
        caseSensitive: false,
      ).hasMatch(t) &&
      !RegExp(r'^\d+-\p{L}', unicode: true).hasMatch(t);
}

/// "1. Preheat the oven", "2) Mix", "Step 3: Bake".
bool _numbered(String s) => RegExp(
  r'^(?:step\s*\d+\b|\d{1,2}[.)]\s+\D)',
  caseSensitive: false,
).hasMatch(_unbullet(s));

/// A sentence: eight words or more, ending like one, not starting with a
/// quantity.
bool _sentence(String s) {
  final t = _unbullet(s);
  return !_startsWithQuantity(t) &&
      _words(t) >= 8 &&
      RegExp(r'[.!?)]$').hasMatch(t);
}

/// A short title such as "Cajun Seasoning" or "Make the Sauce": up to five
/// words, no numbers or end punctuation, longer words capitalised.
bool _groupLike(String s) {
  if (s.isEmpty || _hasDigit(s) || _words(s) > 5) return false;
  if (RegExp(r'[.!?,;)]$').hasMatch(s)) return false;
  final words = s.split(RegExp(r'\s+'));
  return RegExp(r'^\p{Lu}', unicode: true).hasMatch(words.first) &&
      words.every(
        (w) => w.length < 4 || RegExp(r'^\p{Lu}', unicode: true).hasMatch(w),
      );
}

/// Could be a recipe's name: short, not a sentence, not a by-line.
bool _titleLike(String s) =>
    s.length <= 80 &&
    _words(s) <= 12 &&
    RegExp(r'\p{L}', unicode: true).hasMatch(s) &&
    !RegExp(r'[.!?,;:]$').hasMatch(s) &&
    !RegExp(r'^by\s', caseSensitive: false).hasMatch(s);

/// The share's subject as a name: "Easy Chili | Budget Bytes" → "Easy
/// Chili". Null when it's empty, a link, or too long to be a name.
String? _subjectTitle(String? subject, Uri? link) {
  final s = subject?.trim() ?? '';
  if (s.isEmpty || s.length > 100 || firstWebLink(s) != null) return null;
  if (link != null) return withoutSiteName(s, link);
  // Without the address to compare with, only "Name | Site" is clear.
  final pipe = s.lastIndexOf(RegExp(r'\s\|\s'));
  return pipe > 0 ? s.substring(0, pipe).trim() : s;
}
