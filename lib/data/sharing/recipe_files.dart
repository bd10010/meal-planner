import 'package:drift/drift.dart';

import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/recipes/recipe_file.dart';
import '../../domain/recipes/recipe_names.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart';
import '../photos/photo_store.dart';
import '../repositories/recipe_repository.dart';

/// A recipe file ready to send: its name (`Chili.mealplan`) and bytes.
typedef RecipeFileOut = ({String name, Uint8List bytes});

/// A recipe from a `.mealplan` file, ready for the editor (5a, D-275):
/// nothing of it is saved until the owner taps Save (D-004), except its
/// photos, which the editor deletes again if it's discarded.
class ReceivedRecipe {
  const ReceivedRecipe({
    required this.draft,
    this.sideNames = const {},
    this.missingTags = const [],
    this.missingSides = const [],
  });

  /// New ids throughout; this phone's tags and side recipes.
  final RecipeDraft draft;

  /// The names its "Goes with" lines show.
  final Map<SideDraft, String> sideNames;

  /// Tags and sides this phone doesn't have, left out, by name.
  final List<String> missingTags;
  final List<String> missingSides;
}

/// Sends and opens recipe files (5a, D-273, D-275). Tags and sides travel
/// by name; a received recipe only gets the tags and sides this phone
/// already has, as imports never make tags either (`matchTagIds`).
class RecipeFiles {
  RecipeFiles(this._db, this._recipes, this._photos);

  final AppDatabase _db;
  final RecipeRepository _recipes;
  final PhotoStore _photos;

  /// Where recipe photos are kept (the sync service sends and fetches
  /// them, 5c-1).
  PhotoStore get photos => _photos;

  /// The recipe [id] as a file, or null when it's gone.
  Future<RecipeFileOut?> write(String id) async {
    // Photos get short names of their own; a missing file is left out.
    final photos = <String, Uint8List>{};
    final names = <String, String>{};
    String? photo(String path) {
      if (names[path] case final name?) return name;
      final file = _photos.file(path);
      if (!file.existsSync()) return null;
      final name = 'photos/${photos.length + 1}${photoExtension(path)}';
      photos[name] = file.readAsBytesSync();
      names[path] = name;
      return name;
    }

    final out = await sentRecipe(id, photo: photo);
    if (out == null) return null;
    return (
      name: '${recipeFileName(out.draft.title)}$recipeFileExtension',
      bytes: writeRecipeFile(
        SentRecipe(
          draft: out.draft,
          tags: out.tags,
          methodTags: out.methodTags,
          sides: out.sides,
          photos: photos,
        ),
      ),
    );
  }

  /// The recipe [id] as another phone can read it (a file, 5a; a synced
  /// recipe's `data`, 5c-1), or null when it's gone. [photo] gives each
  /// photo's path on this phone the name it travels under, or null to
  /// leave it out (the default). Ids of variants, steps and ingredients
  /// are kept: a synced dish's `variant_id` must mean the same there.
  Future<SentRecipe?> sentRecipe(
    String id, {
    String? Function(String path)? photo,
  }) async {
    final detail = await _recipes.loadRecipe(id);
    if (detail == null) return null;
    final draft = detail.toDraft();
    String? photoOf(String? path) =>
        path == null || photo == null ? null : photo(path);

    final tagsById = {
      for (final t in await (_db.select(
        _db.tags,
      )..where((t) => t.deletedAt.isNull())).get())
        t.id: t,
    };
    TagName? tagName(String? id) => switch (tagsById[id]) {
      final t? => (name: t.name, kind: t.kind),
      null => null,
    };

    return SentRecipe(
      draft: RecipeDraft(
        title: draft.title,
        description: draft.description,
        coverPhoto: photoOf(draft.coverPhoto),
        servings: draft.servings,
        prepMinutes: draft.prepMinutes,
        cookMinutes: draft.cookMinutes,
        totalMinutes: draft.totalMinutes,
        effort: draft.effort,
        leadTimeMinutes: draft.leadTimeMinutes,
        advancePrepNotes: draft.advancePrepNotes,
        fridgeDays: draft.fridgeDays,
        freezerDays: draft.freezerDays,
        freezeInstructions: draft.freezeInstructions,
        reheatInstructions: draft.reheatInstructions,
        costPerServingCents: draft.costPerServingCents,
        nutrition: draft.nutrition,
        nutritionSource: draft.nutritionSource,
        autoPlan: draft.autoPlan,
        sourceType: draft.sourceType,
        sourceUrl: draft.sourceUrl,
        notes: draft.notes,
        variants: draft.variants,
        steps: [
          for (final s in draft.steps)
            StepDraft(
              id: s.id,
              text: s.text,
              groupName: s.groupName,
              photo: photoOf(s.photo),
              timerSeconds: s.timerSeconds,
              variantId: s.variantId,
            ),
        ],
        ingredients: draft.ingredients,
        tools: draft.tools,
        sideCount: draft.sideCount,
        onlyListedSides: draft.onlyListedSides,
      ),
      tags: [for (final t in detail.tags) (name: t.name, kind: t.kind)],
      methodTags: {
        for (final v in draft.variants) v.id: ?tagName(v.methodTagId),
      },
      // Only the sides still there (deleted ones stay on this phone).
      sides: [
        for (final s in detail.goesWith)
          if (s.isTag)
            ?switch (tagName(s.tagId)) {
              final t? => SentSide.tag(t),
              null => null,
            }
          else
            SentSide.recipe(s.name),
      ],
    );
  }

  /// Reads a file another phone sent. Throws [RecipeFileError] when it
  /// isn't a recipe.
  Future<ReceivedRecipe> open(List<int> bytes) async {
    final sent = readRecipeFile(bytes);
    final m = await _match(sent);
    final photoPaths = {
      for (final e in sent.photos.entries)
        e.key: _photos.saveBytes(e.value, photoExtension(e.key)),
    };
    return ReceivedRecipe(
      draft: _draft(sent, m, photoPaths: photoPaths, keepIds: false),
      sideNames: m.sideNames,
      missingTags: m.missingTags,
      missingSides: m.missingSides,
    );
  }

  /// "Save to my recipes" on someone else's recipe (5c-1, D-281): a copy
  /// of it as your own, with new ids and its own copy of the photo.
  /// Returns the copy's id, or null when the recipe is gone. Throws
  /// [DuplicateRecipeName] when you have one of that name (D-027). The copy
  /// is Only me until you say otherwise: theirs may be for friends only
  /// (D-302). It remembers where it came from (D-312).
  Future<String?> saveAsMine(String id) async {
    final sent = await sentRecipe(id, photo: (path) => path);
    if (sent == null) return null;
    // Before the photo is copied, so a refused name leaves no file behind.
    if (await _recipes.sameNameAs(sent.draft.title) case final taken?) {
      throw DuplicateRecipeName(taken);
    }
    final photoPaths = <String, String>{};
    if (sent.draft.coverPhoto case final path?) {
      final file = _photos.file(path);
      if (file.existsSync()) {
        photoPaths[path] = _photos.saveBytes(
          file.readAsBytesSync(),
          photoExtension(path),
        );
      }
    }
    final draft = _draft(
      sent,
      await _match(sent),
      photoPaths: photoPaths,
      keepIds: false,
    );
    return _recipes.saveRecipe(
      draft,
      visibility: RecipeVisibility.private,
      copiedFrom: id,
    );
  }

  /// A recipe from the server (someone else's, on a shared plan, 5c-1),
  /// matched to this phone's tags and sides like a file, but keeping its
  /// ids. [photoPaths] maps its photos' names to paths on this phone.
  Future<RecipeDraft> remoteDraft(
    SentRecipe sent, {
    Map<String, String> photoPaths = const {},
  }) async =>
      _draft(sent, await _match(sent), photoPaths: photoPaths, keepIds: true);

  /// This phone's tags and side recipes for [sent]'s names.
  Future<_Matched> _match(SentRecipe sent) async {
    final tags = await (_db.select(
      _db.tags,
    )..where((t) => t.deletedAt.isNull())).get();
    final tagByName = {for (final t in tags) _tagKey(t.name, t.kind): t};
    Tag? tagFor(TagName t) => tagByName[_tagKey(t.name, t.kind)];

    final missingTags = <String>[];
    final tagIds = <String>{};
    for (final t in sent.tags) {
      if (tagFor(t) case final mine?) {
        tagIds.add(mine.id);
      } else {
        missingTags.add(t.name);
      }
    }

    // Side recipes by name: a Library recipe before a single item's.
    final recipes =
        await (_db.select(_db.recipes)
              // Your own: others' recipes from shared plans are hidden.
              ..where(
                (r) => r.deletedAt.isNull() & r.ownerId.isInQuery(meQuery(_db)),
              )
              ..orderBy([
                (r) => OrderingTerm(
                  expression: r.ownFoodId.isNotNull(),
                  mode: OrderingMode.asc,
                ),
                (r) => OrderingTerm.asc(r.createdAt),
                (r) => OrderingTerm.asc(r.rowId),
              ]))
            .get();
    final recipeByName = <String, Recipe>{};
    for (final r in recipes) {
      recipeByName.putIfAbsent(recipeNameKey(r.title), () => r);
    }
    final sides = <SideDraft>[];
    final sideNames = <SideDraft, String>{};
    final missingSides = <String>[];
    for (final s in sent.sides) {
      final SideDraft side;
      final String name;
      if (s.title case final title?) {
        final mine = recipeByName[recipeNameKey(title)];
        if (mine == null) {
          missingSides.add(title);
          continue;
        }
        (side, name) = (SideDraft.recipe(mine.id), mine.title);
      } else {
        final mine = tagFor(s.tag!);
        if (mine == null) {
          missingSides.add(s.tag!.name);
          continue;
        }
        (side, name) = (SideDraft.tag(mine.id), mine.name);
      }
      if (sideNames.containsKey(side)) continue;
      sides.add(side);
      sideNames[side] = name;
    }
    return (
      tagIds: tagIds,
      tagFor: tagFor,
      sides: sides,
      sideNames: sideNames,
      missingTags: missingTags,
      missingSides: missingSides,
    );
  }

  /// [sent] as a draft for this phone. [keepIds] false: new ids for every
  /// part, as the same file opened twice (or a recipe sent back) must not
  /// reuse ids already in this phone's database. True: a synced recipe,
  /// the same one on every phone.
  RecipeDraft _draft(
    SentRecipe sent,
    _Matched m, {
    required Map<String, String> photoPaths,
    required bool keepIds,
  }) {
    final d = sent.draft;
    String idOf(String id) => keepIds ? id : newId();
    final variantIds = {for (final v in d.variants) v.id: idOf(v.id)};
    final (
      :tagIds,
      :tagFor,
      :sides,
      sideNames: _,
      missingTags: _,
      missingSides: _,
    ) = m;
    return RecipeDraft(
      title: d.title,
      description: d.description,
      coverPhoto: photoPaths[d.coverPhoto],
      servings: d.servings,
      prepMinutes: d.prepMinutes,
      cookMinutes: d.cookMinutes,
      totalMinutes: d.totalMinutes,
      effort: d.effort,
      leadTimeMinutes: d.leadTimeMinutes,
      advancePrepNotes: d.advancePrepNotes,
      fridgeDays: d.fridgeDays,
      freezerDays: d.freezerDays,
      freezeInstructions: d.freezeInstructions,
      reheatInstructions: d.reheatInstructions,
      costPerServingCents: d.costPerServingCents,
      nutrition: d.nutrition,
      nutritionSource: d.nutritionSource,
      autoPlan: d.autoPlan,
      // A sample recipe on their phone is an ordinary one here: "Remove
      // the samples" mustn't take it.
      sourceType: d.sourceType == RecipeSource.sample
          ? RecipeSource.manual
          : d.sourceType,
      sourceUrl: d.sourceUrl,
      notes: d.notes,
      tagIds: tagIds,
      variants: [
        for (final v in d.variants)
          VariantDraft(
            id: variantIds[v.id]!,
            name: v.name,
            methodTagId: switch (sent.methodTags[v.id]) {
              final t? => tagFor(t)?.id,
              null => null,
            },
            prepMinutes: v.prepMinutes,
            cookMinutes: v.cookMinutes,
            totalMinutes: v.totalMinutes,
          ),
      ],
      steps: [
        for (final s in d.steps)
          StepDraft(
            id: idOf(s.id),
            text: s.text,
            groupName: s.groupName,
            photo: photoPaths[s.photo],
            timerSeconds: s.timerSeconds,
            variantId: variantIds[s.variantId],
          ),
      ],
      ingredients: [
        for (final i in d.ingredients)
          IngredientDraft(
            id: idOf(i.id),
            rawText: i.rawText,
            name: i.name,
            groupName: i.groupName,
            quantity: i.quantity,
            quantityMax: i.quantityMax,
            unit: i.unit,
            note: i.note,
            optional: i.optional,
          ),
      ],
      tools: d.tools,
      sideCount: d.sideCount,
      onlyListedSides: d.onlyListedSides && sides.isNotEmpty,
      goesWith: sides,
    );
  }
}

typedef _Matched = ({
  Set<String> tagIds,
  Tag? Function(TagName) tagFor,
  List<SideDraft> sides,
  Map<SideDraft, String> sideNames,
  List<String> missingTags,
  List<String> missingSides,
});

/// A tag as matched across phones: its kind, and its name without case or
/// extra spaces ("Main " = "main").
String _tagKey(String name, TagKind kind) =>
    '${kind.name}:${name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';

/// [title] as a file name other apps accept: no `/ \ : * ? " < > |`, at
/// most 60 characters; "Recipe" when nothing's left.
String recipeFileName(String title) {
  final name = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final short = name.length <= 60 ? name : name.substring(0, 60).trim();
  final clean = short.replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  return clean.isEmpty ? 'Recipe' : clean;
}
