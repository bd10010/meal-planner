import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../nutrition/serving_nutrition.dart';
import 'recipe_draft.dart';
import 'recipe_enums.dart';

/// A recipe sent from one phone to another as a file (5a, D-273, D-275):
/// `<Title>.mealplan`, a zip with `recipe.json` and the recipe's photos.
///
/// Ids mean nothing on the other phone, so tags, a variant's cooking
/// method and the "Goes with" list travel by name; the receiving phone
/// matches them to its own (`RecipeFiles.open`). The rating, favorite,
/// comments, cooking history and versions stay on the sender's phone.
class SentRecipe {
  const SentRecipe({
    required this.draft,
    this.tags = const [],
    this.methodTags = const {},
    this.sides = const [],
    this.photos = const {},
  });

  /// The recipe. Its `tagIds`, `goesWith` and variants' `methodTagId` are
  /// not used (see [tags], [methodTags], [sides]); its photos are names
  /// in [photos] (`photos/1.jpg`).
  final RecipeDraft draft;
  final List<TagName> tags;

  /// A variant's cooking method, by the variant's id in [draft].
  final Map<String, TagName> methodTags;
  final List<SentSide> sides;

  /// The photos' bytes, by their name in the file.
  final Map<String, Uint8List> photos;
}

/// A tag as another phone can find it.
typedef TagName = ({String name, TagKind kind});

/// One line of "Goes with": a side recipe by its name, or a tag.
class SentSide {
  const SentSide.recipe(String this.title) : tag = null;
  const SentSide.tag(TagName this.tag) : title = null;

  final String? title;
  final TagName? tag;
}

/// The file's extension and what's written first in `recipe.json`.
const recipeFileExtension = '.mealplan';
const recipeFileFormat = 'meal-planner-recipe';

/// The format's version. A newer app may add fields; an older one reads
/// what it knows and leaves the rest.
const recipeFileVersion = 1;

/// The most a file may hold, unpacked: far above a recipe with a dozen
/// photos (each about 300 KB), and low enough that a broken or hostile
/// file can't fill the phone's memory.
const maxRecipeFileBytes = 40 * 1024 * 1024;

/// The file can't be read as a recipe: not a zip, not from Meal Planner,
/// or too big. [message] is said to the owner as it is.
class RecipeFileError implements Exception {
  const RecipeFileError(this.message);

  final String message;

  @override
  String toString() => message;
}

const _notOurs = "This file isn't a recipe from Meal Planner.";

/// [recipe] as the bytes of a `.mealplan` file.
Uint8List writeRecipeFile(SentRecipe recipe) {
  final archive = Archive();
  final json = utf8.encode(
    const JsonEncoder.withIndent(' ').convert(recipeToJson(recipe)),
  );
  archive.addFile(ArchiveFile('recipe.json', json.length, json));
  for (final e in recipe.photos.entries) {
    // Photos are JPEGs or PNGs already: packing them again only costs time.
    archive.addFile(ArchiveFile.noCompress(e.key, e.value.length, e.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

/// Reads a `.mealplan` file. Throws [RecipeFileError] when it isn't one.
/// Only photos that `recipe.json` names are read, and only under
/// `photos/`.
SentRecipe readRecipeFile(List<int> bytes) {
  if (bytes.length > maxRecipeFileBytes) {
    throw const RecipeFileError('This file is too big to be a recipe.');
  }
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw const RecipeFileError(_notOurs);
  }
  // Sizes as the zip states them, before anything is unpacked.
  var total = 0;
  for (final f in archive.files) {
    total += f.size;
  }
  if (total > maxRecipeFileBytes) {
    throw const RecipeFileError('This file is too big to be a recipe.');
  }
  final jsonFile = archive.findFile('recipe.json');
  if (jsonFile == null) throw const RecipeFileError(_notOurs);
  final Object? root;
  try {
    root = jsonDecode(utf8.decode(_bytesOf(jsonFile)));
  } on Object {
    throw const RecipeFileError(_notOurs);
  }
  final photos = <String, Uint8List>{};
  final sent = recipeFromJson(
    root,
    photo: (name) {
      if (name == null || !_photoName.hasMatch(name)) return null;
      if (photos.containsKey(name)) return name;
      final f = archive.findFile(name);
      if (f == null || !f.isFile) return null;
      photos[name] = _bytesOf(f);
      return name;
    },
  );
  return SentRecipe(
    draft: sent.draft,
    tags: sent.tags,
    methodTags: sent.methodTags,
    sides: sent.sides,
    photos: photos,
  );
}

/// Reads `recipe.json`'s object (a file's, or a synced recipe's `data`,
/// 5c-1). [photo] turns a photo's name as written into the one the draft
/// keeps, or null to leave it out (the default). Throws [RecipeFileError]
/// when it isn't a recipe.
SentRecipe recipeFromJson(
  Object? root, {
  String? Function(String? name)? photo,
}) {
  photo ??= (_) => null;
  if (root is! Map<String, Object?> ||
      root['format'] != recipeFileFormat ||
      root['recipe'] is! Map<String, Object?>) {
    throw const RecipeFileError(_notOurs);
  }
  final r = _Json(root['recipe']! as Map<String, Object?>);
  final title = r.string('title')?.trim() ?? '';
  if (title.isEmpty) throw const RecipeFileError(_notOurs);

  final methodTags = <String, TagName>{};
  final variants = <VariantDraft>[];
  for (final v in r.list('variants')) {
    final id = v.string('id');
    final name = v.string('name');
    if (id == null || name == null) continue;
    variants.add(
      VariantDraft(
        id: id,
        name: name,
        prepMinutes: v.integer('prepMinutes'),
        cookMinutes: v.integer('cookMinutes'),
        totalMinutes: v.integer('totalMinutes'),
      ),
    );
    if (v.tag('methodTag') case final t?) methodTags[id] = t;
  }
  final variantIds = {for (final v in variants) v.id};

  final draft = RecipeDraft(
    title: title,
    description: r.string('description'),
    coverPhoto: photo(r.string('coverPhoto')),
    servings: (r.integer('servings') ?? 4).clamp(1, 1000),
    prepMinutes: r.integer('prepMinutes'),
    cookMinutes: r.integer('cookMinutes'),
    totalMinutes: r.integer('totalMinutes'),
    effort: r.enumOf(Effort.values, 'effort'),
    leadTimeMinutes: r.integer('leadTimeMinutes'),
    advancePrepNotes: r.string('advancePrepNotes'),
    fridgeDays: r.integer('fridgeDays'),
    freezerDays: r.integer('freezerDays'),
    freezeInstructions: r.string('freezeInstructions'),
    reheatInstructions: r.string('reheatInstructions'),
    costPerServingCents: r.integer('costPerServingCents'),
    nutrition: ServingNutrition(
      kcal: r.number('kcal'),
      protein: r.number('protein'),
      fat: r.number('fat'),
      carbs: r.number('carbs'),
    ),
    nutritionSource: r.enumOf(NutritionSource.values, 'nutritionSource'),
    autoPlan: r.boolean('autoPlan') ?? true,
    sourceType:
        r.enumOf(RecipeSource.values, 'sourceType') ?? RecipeSource.manual,
    sourceUrl: r.string('sourceUrl'),
    notes: r.string('notes'),
    variants: variants,
    steps: [
      for (final s in r.list('steps'))
        if ((s.string('id'), s.string('text')) case (final id?, final text?))
          StepDraft(
            id: id,
            text: text,
            groupName: s.string('groupName'),
            photo: photo(s.string('photo')),
            timerSeconds: s.integer('timerSeconds'),
            variantId: variantIds.contains(s.string('variantId'))
                ? s.string('variantId')
                : null,
          ),
    ],
    ingredients: [
      for (final i in r.list('ingredients'))
        if ((i.string('id'), i.string('rawText'), i.string('name')) case (
          final id?,
          final raw?,
          final name?,
        ))
          IngredientDraft(
            id: id,
            rawText: raw,
            name: name,
            groupName: i.string('groupName'),
            quantity: i.number('quantity'),
            quantityMax: i.number('quantityMax'),
            unit: i.string('unit'),
            note: i.string('note'),
            optional: i.boolean('optional') ?? false,
          ),
    ],
    tools: [
      if (r.raw('tools') case final List tools)
        for (final t in tools)
          if (t is String && t.trim().isNotEmpty) t,
    ],
    sideCount: (r.integer('sideCount') ?? 0).clamp(0, maxSides),
    onlyListedSides: r.boolean('onlyListedSides') ?? false,
  );
  return SentRecipe(
    draft: draft,
    tags: [for (final t in r.list('tags')) ?t.tagHere()],
    methodTags: methodTags,
    sides: [
      for (final s in r.list('goesWith'))
        if (s.string('recipe') case final title?)
          SentSide.recipe(title)
        else if (s.tag('tag') case final tag?)
          SentSide.tag(tag),
    ],
  );
}

/// `photos/` and a plain file name: nothing that climbs out of the
/// folder, and an image's extension.
final _photoName = RegExp(r'^photos/[A-Za-z0-9_-]+\.(jpe?g|png|webp)$');

/// The extension a photo is saved with (`.jpg`), from its name in the
/// file.
String photoExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '.jpg' : name.substring(dot).toLowerCase();
}

Uint8List _bytesOf(ArchiveFile f) {
  final content = f.content;
  if (content is Uint8List) return content;
  if (content is List<int>) return Uint8List.fromList(content);
  throw const RecipeFileError(_notOurs);
}

/// [s] as `recipe.json`'s object: a file's (5a), or a synced recipe's
/// `data` (5c-1). Photos are written as their names in [s.draft]; the
/// bytes in [s.photos] aren't part of it.
Map<String, Object?> recipeToJson(SentRecipe s) {
  final d = s.draft;
  Map<String, Object?> tag(TagName t) => {'name': t.name, 'kind': t.kind.name};
  // Leaves out what's empty, so the file stays readable.
  Map<String, Object?> compact(Map<String, Object?> m) => {
    for (final e in m.entries)
      if (e.value != null &&
          !(e.value is String && (e.value! as String).isEmpty) &&
          !(e.value is List && (e.value! as List).isEmpty))
        e.key: e.value,
  };
  return {
    'format': recipeFileFormat,
    'version': recipeFileVersion,
    'recipe': compact({
      'title': d.title,
      'description': d.description,
      'coverPhoto': d.coverPhoto,
      'servings': d.servings,
      'prepMinutes': d.prepMinutes,
      'cookMinutes': d.cookMinutes,
      'totalMinutes': d.totalMinutes,
      'effort': d.effort?.name,
      'leadTimeMinutes': d.leadTimeMinutes,
      'advancePrepNotes': d.advancePrepNotes,
      'fridgeDays': d.fridgeDays,
      'freezerDays': d.freezerDays,
      'freezeInstructions': d.freezeInstructions,
      'reheatInstructions': d.reheatInstructions,
      'costPerServingCents': d.costPerServingCents,
      'kcal': d.nutrition.kcal,
      'protein': d.nutrition.protein,
      'fat': d.nutrition.fat,
      'carbs': d.nutrition.carbs,
      'nutritionSource': d.nutritionSource?.name,
      'autoPlan': d.autoPlan,
      'sourceType': d.sourceType.name,
      'sourceUrl': d.sourceUrl,
      'notes': d.notes,
      'tags': [for (final t in s.tags) tag(t)],
      'variants': [
        for (final v in d.variants)
          compact({
            'id': v.id,
            'name': v.name,
            'methodTag': s.methodTags[v.id] == null
                ? null
                : tag(s.methodTags[v.id]!),
            'prepMinutes': v.prepMinutes,
            'cookMinutes': v.cookMinutes,
            'totalMinutes': v.totalMinutes,
          }),
      ],
      'steps': [
        for (final st in d.steps)
          compact({
            'id': st.id,
            'text': st.text,
            'groupName': st.groupName,
            'photo': st.photo,
            'timerSeconds': st.timerSeconds,
            'variantId': st.variantId,
          }),
      ],
      'ingredients': [
        for (final i in d.ingredients)
          compact({
            'id': i.id,
            'rawText': i.rawText,
            'name': i.name,
            'groupName': i.groupName,
            'quantity': i.quantity,
            'quantityMax': i.quantityMax,
            'unit': i.unit,
            'note': i.note,
            'optional': i.optional,
          }),
      ],
      'tools': d.tools,
      'sideCount': d.sideCount == 0 ? null : d.sideCount,
      'onlyListedSides': d.onlyListedSides,
      'goesWith': [
        for (final side in s.sides)
          if (side.title case final title?)
            {'recipe': title}
          else
            {'tag': tag(side.tag!)},
      ],
    }),
  };
}

/// Reads a JSON object leniently: a field of the wrong type counts as
/// missing, so one odd field doesn't lose the whole recipe.
extension type _Json(Map<String, Object?> m) {
  Object? raw(String key) => m[key];

  String? string(String key) => switch (m[key]) {
    final String s => s,
    _ => null,
  };

  int? integer(String key) => switch (m[key]) {
    final int i => i,
    final double d when d.isFinite => d.round(),
    _ => null,
  };

  double? number(String key) => switch (m[key]) {
    final num n when n.isFinite => n.toDouble(),
    _ => null,
  };

  bool? boolean(String key) => switch (m[key]) {
    final bool b => b,
    _ => null,
  };

  /// An enum by its name; null for a name this app doesn't know (a newer
  /// app's).
  T? enumOf<T extends Enum>(List<T> values, String key) {
    final name = string(key);
    for (final v in values) {
      if (v.name == name) return v;
    }
    return null;
  }

  List<_Json> list(String key) => [
    if (m[key] case final List l)
      for (final e in l)
        if (e is Map<String, Object?>) _Json(e),
  ];

  TagName? tag(String key) => switch (m[key]) {
    final Map<String, Object?> t => _Json(t).tagHere(),
    _ => null,
  };

  /// This object as a tag: `{"name": …, "kind": …}`.
  TagName? tagHere() {
    final name = string('name')?.trim();
    final kind = enumOf(TagKind.values, 'kind');
    if (name == null || name.isEmpty || kind == null) return null;
    return (name: name, kind: kind);
  }
}
