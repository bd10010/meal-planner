import '../recipes/recipe_enums.dart';
import 'social.dart';

/// What recipes are narrowed down to on someone's page (D-306) and under
/// Explore (D-311), by the same rules as the Library's own filter
/// (`LibraryFilter`).
class BrowseFilter {
  const BrowseFilter({
    this.search = '',
    this.tags = const {},
    this.maxMinutes,
    this.maxCents,
    this.likedOnly = false,
  });

  final String search;

  /// Picked [tasteTag]s by kind. A recipe matches if it has at least one of
  /// the picked tags of every kind (OR within a kind, AND across kinds).
  final Map<TagKind, Set<String>> tags;

  /// Only recipes whose time is known and at most this.
  final int? maxMinutes;

  /// Only recipes whose cost per serving is known and at most this.
  final int? maxCents;

  /// Only the ones you like: Favorites are for your own recipes.
  final bool likedOnly;

  bool get isEmpty =>
      search.trim().isEmpty &&
      tags.values.every((s) => s.isEmpty) &&
      maxMinutes == null &&
      maxCents == null &&
      !likedOnly;

  BrowseFilter copyWith({
    String? search,
    Map<TagKind, Set<String>>? tags,
    int? Function()? maxMinutes,
    int? Function()? maxCents,
    bool? likedOnly,
  }) => BrowseFilter(
    search: search ?? this.search,
    tags: tags ?? this.tags,
    maxMinutes: maxMinutes == null ? this.maxMinutes : maxMinutes(),
    maxCents: maxCents == null ? this.maxCents : maxCents(),
    likedOnly: likedOnly ?? this.likedOnly,
  );

  bool hasTag(TagKind kind, String key) => tags[kind]?.contains(key) ?? false;

  /// Turns one tag on or off.
  BrowseFilter toggleTag(TagKind kind, String key) {
    final next = {
      for (final e in tags.entries) e.key: {...e.value},
    };
    final set = next.putIfAbsent(kind, () => {});
    if (!set.remove(key)) set.add(key);
    return copyWith(tags: next);
  }

  /// Whether [r] is shown; [liked]: whether you like it now.
  bool matches(OtherRecipe r, {required bool liked}) {
    if (likedOnly && !liked) return false;
    if (maxMinutes case final max? when (r.minutes ?? max + 1) > max) {
      return false;
    }
    if (maxCents case final max? when (r.cost?.cents ?? max + 1) > max) {
      return false;
    }
    for (final picked in tags.values) {
      if (picked.isNotEmpty && !picked.any(r.tags.contains)) return false;
    }
    final term = search.trim().toLowerCase();
    return term.isEmpty ||
        r.title.toLowerCase().contains(term) ||
        r.ingredients.any((i) => i.contains(term));
  }
}

/// The tags of [kind] that [recipes] have, by name: only these can be
/// picked, so no choice is a dead end.
List<({String key, String name})> tagChoices(
  Iterable<OtherRecipe> recipes,
  TagKind kind,
) {
  final names = {for (final r in recipes) ...?r.tagNames[kind]};
  final byKey = {for (final name in names) tasteTag(kind.name, name): name};
  return [for (final e in byKey.entries) (key: e.key, name: e.value)]
    ..sort((a, b) => a.key.compareTo(b.key));
}
