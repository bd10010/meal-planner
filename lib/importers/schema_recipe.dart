import '../domain/recipes/ingredient_text.dart';
import '../domain/recipes/recipe_draft.dart';
import '../domain/recipes/recipe_enums.dart';
import 'html_text.dart';
import 'iso_duration.dart';
import 'recipe_parser.dart';

/// Follows a `{"@id": …}` reference to the node it names, or returns the
/// value unchanged.
typedef Resolver = Object? Function(Object? value);

Object? _same(Object? v) => v;

/// Builds an [ImportedRecipe] from a schema.org `Recipe` as JSON-LD gives it
/// (microdata is turned into the same shape first). Sites differ a lot: any
/// field may be missing, or be a string, a number, an object or a list of
/// those, so every read goes through the lenient helpers below.
///
/// [fallbackTitle] and [fallbackImage] come from the page itself (its
/// `og:title` and `og:image`), for recipes that leave those out.
ImportedRecipe recipeFromSchema(
  Map<String, Object?> r, {
  required Uri pageUrl,
  required String Function() newId,
  Resolver resolve = _same,
  String? fallbackTitle,
  Uri? fallbackImage,
}) {
  final read = _Reader(resolve);
  final ingredientLines = [
    for (final item in read.list(r['recipeIngredient'] ?? r['ingredients']))
      ...?read.text(item)?.split('\n').map(tidyIngredientLine),
  ];
  final ingredients = ingredientDraftsFromText(
    ingredientLines.join('\n'),
    newId: newId,
  );
  final steps = read.steps(r['recipeInstructions'], newId);
  final prep = _minutes(read.str(r['prepTime']));
  final cook = _minutes(read.str(r['cookTime']));
  final total = _minutes(read.str(r['totalTime']));
  // The draft only keeps a total that says something prep + cook don't.
  final computed = effectiveTotalMinutes(null, prep, cook);

  return ImportedRecipe(
    draft: RecipeDraft(
      title:
          read.text(r['name']) ??
          read.text(r['headline']) ??
          fallbackTitle ??
          '',
      description: read.text(r['description']),
      servings: read.servings(r['recipeYield'] ?? r['yield']) ?? 4,
      prepMinutes: prep,
      cookMinutes: cook,
      totalMinutes: total != null && total != computed ? total : null,
      sourceType: RecipeSource.url,
      sourceUrl: pageUrl.toString(),
      ingredients: ingredients,
      steps: steps,
      tools: read.names(r['tool']),
    ),
    // The page's sharing photo competes too: it's often bigger than the
    // recipe's own thumbnails.
    imageUrl: read.image([
      r['image'],
      if (fallbackImage != null) fallbackImage.toString(),
    ], pageUrl),
    cuisines: read.names(r['recipeCuisine']),
    categories: read.names(r['recipeCategory']),
    keywords: [
      ...read.names(r['keywords']),
      for (final diet in read.names(r['suitableForDiet'])) _dietName(diet),
    ],
    complete: ingredients.isNotEmpty || steps.isNotEmpty,
  );
}

/// The `@type`s of a node, without any "http://schema.org/" prefix.
Set<String> schemaTypes(Map<Object?, Object?> node) => {
  for (final t in switch (node['@type']) {
    final List<Object?> l => l,
    final Object t => [t],
    null => const <Object?>[],
  })
    if (t is String) t.split('/').last,
};

/// Tidies the brackets that recipe plugins leave in their ingredient lines:
/// "180g (6oz ) chicken (, thinly sliced)" → "180g (6oz) chicken (thinly
/// sliced)", "((optional))" → "(optional)", "()" → "".
String tidyIngredientLine(String line) => line
    .replaceAll(RegExp(r'\(\s*\('), '(')
    .replaceAll(RegExp(r'\)\s*\)'), ')')
    .replaceAll(RegExp(r'\(\s*[,;]?\s*'), '(')
    .replaceAll(RegExp(r'\s*[,;]?\s*\)'), ')')
    .replaceAll('()', '')
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

/// "https://schema.org/GlutenFreeDiet" → "Gluten Free".
String _dietName(String diet) => diet
    .split('/')
    .last
    .replaceFirst(RegExp(r'Diet$'), '')
    .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}');

/// ISO-8601 ("PT1H5M"), or what some pages write instead ("1 hr 5 mins").
int? _minutes(String? text) {
  if (text == null) return null;
  final iso = isoDurationMinutes(text);
  if (iso != null) return iso;
  final lower = text.toLowerCase();
  final h = RegExp(r'([\d.]+)\s*(?:h|hr|hrs|hour|hours)\b').firstMatch(lower);
  final m = RegExp(
    r'(\d+)\s*(?:m|min|mins|minute|minutes)\b',
  ).firstMatch(lower);
  if (h == null && m == null) return null;
  final minutes =
      (double.tryParse(h?.group(1) ?? '') ?? 0) * 60 +
      (int.tryParse(m?.group(1) ?? '') ?? 0);
  return minutes > 0 ? minutes.round() : null;
}

class _Reader {
  _Reader(this.resolve);

  final Resolver resolve;

  /// Any value as a list of resolved items.
  List<Object?> list(Object? v) => switch (resolve(v)) {
    final List<Object?> l => [for (final x in l) resolve(x)],
    null => const [],
    final Object x => [x],
  };

  /// The first string in a value: a string or number, an object's
  /// `@value`/`name`/`text`, or a list's first such item.
  String? str(Object? v) {
    switch (resolve(v)) {
      case final String s:
        return s;
      case final num n:
        return n.toString();
      case final Map<Object?, Object?> m:
        return str(m['@value'] ?? m['name'] ?? m['text']);
      case final List<Object?> l:
        for (final x in l) {
          final s = str(x);
          if (s != null) return s;
        }
    }
    return null;
  }

  /// [str], cleaned of HTML; null when empty.
  String? text(Object? v) {
    final s = str(v);
    if (s == null) return null;
    final t = cleanText(s);
    return t.isEmpty ? null : t;
  }

  /// Names from a list, or from comma-separated text ("Italian, Greek").
  List<String> names(Object? v) => [
    for (final item in list(v))
      for (final name in (text(item) ?? '').split(RegExp(r'[,\n]')))
        if (name.trim().isNotEmpty) name.trim(),
  ];

  /// The first whole number in `recipeYield` ("4 servings", 4, ["4", "4
  /// servings"], "Serves 4-6"), except that dozens count wherever they are
  /// (["2", "2 dozen"] makes 24).
  int? servings(Object? v) {
    final texts = [for (final item in list(v)) str(item) ?? ''];
    final dozenRule = RegExp(r'(\d+)\s*dozen', caseSensitive: false);
    for (final s in texts) {
      final dozen = dozenRule.firstMatch(s);
      if (dozen != null) return (int.parse(dozen[1]!) * 12).clamp(1, 100);
    }
    for (final s in texts) {
      final n = int.tryParse(RegExp(r'\d+').firstMatch(s)?.group(0) ?? '');
      if (n != null && n > 0) return n.clamp(1, 100);
    }
    return null;
  }

  /// `recipeInstructions`: one string (maybe with line breaks or HTML), a
  /// list of strings, `HowToStep`s, or `HowToSection`s holding steps. A
  /// section's name becomes its steps' group heading.
  List<StepDraft> steps(Object? instructions, String Function() newId) {
    final out = <StepDraft>[];
    void add(String text, String? group) {
      for (final line in stepTextsFromPaste(text)) {
        out.add(StepDraft(id: newId(), text: line, groupName: group));
      }
    }

    void walk(Object? node, String? group) {
      switch (resolve(node)) {
        case final String s:
          add(cleanText(s), group);
        case final List<Object?> l:
          for (final x in l) {
            walk(x, group);
          }
        case final Map<Object?, Object?> m:
          if (schemaTypes(m).contains('HowToSection')) {
            walk(
              m['itemListElement'] ?? m['steps'] ?? m['recipeInstructions'],
              // "Stir Fry:" → "Stir Fry".
              text(m['name'])?.replaceFirst(RegExp(r'\s*:$'), '') ?? group,
            );
          } else if (text(m['text']) case final t?) {
            // One HowToStep is one step, even if its text has line breaks.
            add(t.replaceAll('\n', ' '), group);
          } else if (m['itemListElement'] ?? m['item'] case final inner?) {
            walk(inner, group);
          } else if (text(m['name']) case final t?) {
            add(t.replaceAll('\n', ' '), group);
          }
      }
    }

    walk(instructions, null);
    return out;
  }

  /// The best photo URL. Sites often list several sizes of one photo: take
  /// the smallest that is at least 1000 px wide (sharp on the phone without
  /// filling it up), else one of unknown size (usually the original), else
  /// the largest.
  Uri? image(Object? v, Uri base) {
    final found = <(Uri, int?)>[];
    void walk(Object? x) {
      switch (resolve(x)) {
        case final String s:
          final u = _absolute(s, base);
          if (u != null) found.add((u, _widthInUrl(u)));
        case final List<Object?> l:
          l.forEach(walk);
        case final Map<Object?, Object?> m:
          final u = _absolute(str(m['url'] ?? m['contentUrl']) ?? '', base);
          if (u != null) {
            final w = int.tryParse(
              RegExp(r'\d+').firstMatch(str(m['width']) ?? '')?.group(0) ?? '',
            );
            found.add((u, w ?? _widthInUrl(u)));
          }
      }
    }

    walk(v);
    if (found.isEmpty) return null;
    final known = [
      for (final f in found)
        if (f.$2 != null) f,
    ]..sort((a, b) => a.$2!.compareTo(b.$2!));
    return known.where((f) => f.$2! >= 1000).firstOrNull?.$1 ??
        found.where((f) => f.$2 == null).firstOrNull?.$1 ??
        known.last.$1;
  }
}

/// [s] as an absolute http(s) link, resolved against the page.
Uri? _absolute(String s, Uri base) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final u = Uri.tryParse(t.startsWith('//') ? 'https:$t' : t);
  if (u == null) return null;
  final abs = u.hasScheme ? u : base.resolveUri(u);
  return (abs.scheme == 'http' || abs.scheme == 'https') && abs.host.isNotEmpty
      ? abs
      : null;
}

/// A width given in a photo's name ("dish-1200x800.jpg") or query
/// ("?w=1200").
int? _widthInUrl(Uri u) {
  // "dish-1200x800.jpg"
  final inName = RegExp(r'[-_](\d{2,4})x\d{2,4}\.\w+$').firstMatch(u.path);
  // Image services: ".../w_1200,c_scale/..."
  final inPath = RegExp(r'(?:^|[/,])w_(\d{2,5})(?=[,/]|$)').firstMatch(u.path);
  // "?w=1200", "?fit=225,126", "?resize=440,400", "?fill=1600:900"
  String? param(String key) =>
      RegExp(r'^\d+').firstMatch(u.queryParameters[key] ?? '')?.group(0);
  return int.tryParse(
    inName?.group(1) ??
        inPath?.group(1) ??
        param('w') ??
        param('width') ??
        param('fit') ??
        param('resize') ??
        param('fill') ??
        '',
  );
}
