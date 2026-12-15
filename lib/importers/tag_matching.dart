import '../domain/recipes/recipe_enums.dart';
import 'recipe_parser.dart';

/// One of the owner's tags, as the matcher needs it.
typedef TagRef = ({String id, String name, TagKind kind});

/// The ids of the owner's tags that an imported recipe names. Only existing
/// tags are used; importing never creates tags. Names match ignoring case,
/// spaces and hyphens ("gluten free" = "Gluten-free"), plurals ("Desserts")
/// and a few common synonyms ("Main Course" = "Main").
///
/// Cuisines only match cuisine tags; categories match meal, course,
/// cuisine and diet tags; keywords match any tag, but only by its whole
/// name ("dinner", not "easy chicken dinner").
Set<String> matchTagIds(ImportedRecipe r, Iterable<TagRef> tags) {
  final byKey = <String, List<TagRef>>{};
  for (final t in tags) {
    byKey.putIfAbsent(_key(t.name), () => []).add(t);
  }
  final out = <String>{};
  void match(String name, Set<TagKind> kinds) {
    for (final key in _keys(name)) {
      for (final t in byKey[key] ?? const <TagRef>[]) {
        if (kinds.contains(t.kind)) out.add(t.id);
      }
    }
  }

  for (final c in r.cuisines) {
    match(c, const {TagKind.cuisine});
  }
  for (final c in r.categories) {
    match(c, const {
      TagKind.mealType,
      TagKind.course,
      TagKind.cuisine,
      TagKind.diet,
    });
  }
  for (final k in r.keywords) {
    match(k, TagKind.values.toSet());
  }
  return out;
}

String _key(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// The name's key, its singular forms, and their synonyms.
Set<String> _keys(String name) {
  final k = _key(name);
  final keys = {k};
  if (k.endsWith('es')) keys.add(k.substring(0, k.length - 2));
  if (k.endsWith('s')) keys.add(k.substring(0, k.length - 1));
  return {...keys, for (final key in keys) ?_synonyms[key]};
}

const _synonyms = {
  'main course': 'main',
  'main dish': 'main',
  'main dishes': 'main',
  'entree': 'main',
  'side dish': 'side',
  'side dishes': 'side',
  'starter': 'appetizer',
  'appetiser': 'appetizer',
  'beverage': 'drink',
  'cocktail': 'drink',
  'brunch': 'breakfast',
  'supper': 'dinner',
  'barbecue': 'bbq',
  'crockpot': 'slow cooker',
  'crock pot': 'slow cooker',
  'pressure cooker': 'instant pot',
  'air fried': 'air fryer',
};
