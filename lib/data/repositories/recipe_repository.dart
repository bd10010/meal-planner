import 'package:drift/drift.dart';

import '../../domain/nutrition/own_food.dart';
import '../../domain/nutrition/estimate.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/recipes/recipe_names.dart';
import '../db/database.dart';
import 'recipe_models.dart';

export 'recipe_models.dart';

class RecipeRepository {
  RecipeRepository(this._db);

  final AppDatabase _db;
  String? _meId;

  /// The owner's profile id (created with the database).
  Future<String> meId() async => _meId ??= (await (_db.select(
    _db.profiles,
  )..where((p) => p.isMe.equals(true))).getSingle()).id;

  // ---------------------------------------------------------------------------
  // Library

  /// Recipes matching [filter], newest first. Updates live.
  ///
  /// Recipes saved in the same millisecond tie on `createdAt`; the rowid
  /// keeps them in the order they were saved (L-092).
  Stream<List<RecipeCard>> watchLibrary(LibraryFilter filter) {
    final r = _db.recipes;
    final q = _db.select(r)
      // Not the one-line recipes of single items (D-108).
      ..where((r) => r.deletedAt.isNull() & r.ownFoodId.isNull())
      ..orderBy([
        (r) => OrderingTerm.desc(r.createdAt),
        (r) => OrderingTerm.desc(r.rowId),
      ]);

    if (filter.favoritesOnly) q.where((r) => r.isFavorite.equals(true));

    final term = filter.search.trim().replaceAll(RegExp(r'[%_\\]'), '');
    if (term.isNotEmpty) {
      final pattern = '%$term%';
      q.where(
        (r) =>
            r.title.like(pattern) |
            existsQuery(
              _db.select(_db.recipeIngredients)..where(
                (i) => i.recipeId.equalsExp(r.id) & i.name.like(pattern),
              ),
            ),
      );
    }

    for (final ids in filter.tags.values) {
      if (ids.isEmpty) continue;
      q.where(
        (r) => existsQuery(
          _db.select(_db.recipeTags)
            ..where((t) => t.recipeId.equalsExp(r.id) & t.tagId.isIn(ids)),
        ),
      );
    }

    if (filter.maxMinutes case final max?) {
      q.where(
        (r) => coalesce([
          r.totalMinutes,
          r.prepMinutes + r.cookMinutes,
          r.prepMinutes,
          r.cookMinutes,
        ]).isSmallerOrEqualValue(max),
      );
    }

    return q.watch().asyncMap(_toCards);
  }

  Future<List<RecipeCard>> _toCards(List<Recipe> rows) async {
    final ids = [for (final r in rows) r.id];
    final cuisine = <String, String>{};
    if (ids.isNotEmpty) {
      final join =
          _db.select(_db.recipeTags).join([
              innerJoin(_db.tags, _db.tags.id.equalsExp(_db.recipeTags.tagId)),
            ])
            ..where(
              _db.recipeTags.recipeId.isIn(ids) &
                  _db.tags.kind.equalsValue(TagKind.cuisine) &
                  _db.tags.deletedAt.isNull(),
            )
            ..orderBy([OrderingTerm.asc(_db.tags.name)]);
      for (final row in await join.get()) {
        cuisine.putIfAbsent(
          row.readTable(_db.recipeTags).recipeId,
          () => row.readTable(_db.tags).name,
        );
      }
    }
    final lines = <String, List<IngredientDraft>>{};
    if (ids.isNotEmpty) {
      final q = _db.select(_db.recipeIngredients)
        ..where((i) => i.recipeId.isIn(ids))
        ..orderBy([(i) => OrderingTerm.asc(i.position)]);
      for (final i in await q.get()) {
        lines.putIfAbsent(i.recipeId, () => []).add(ingredientDraftOf(i));
      }
    }
    return [for (final r in rows) _card(r, cuisine[r.id], lines[r.id])];
  }

  /// A library tile, with protein and cost per serving (1h, D-086): the
  /// recipe's own numbers where it has them, else the estimate, worked out
  /// here from its ingredients, never stored (D-083).
  RecipeCard _card(Recipe r, String? cuisine, List<IngredientDraft>? lines) {
    final estimate = estimateRecipe(lines ?? const [], r.servings);
    final own = r.costPerServingCents;
    final cents =
        own?.toDouble() ?? (estimate.cents > 0 ? estimate.cents : null);
    return RecipeCard(
      id: r.id,
      title: r.title,
      isFavorite: r.isFavorite,
      coverPhoto: r.coverPhoto,
      totalMinutes: effectiveTotalMinutes(
        r.totalMinutes,
        r.prepMinutes,
        r.cookMinutes,
      ),
      cuisine: cuisine,
      rating: r.rating,
      kcal: r.caloriesPerServing ?? (estimate.isEmpty ? null : estimate.kcal),
      protein:
          r.proteinGramsPerServing ??
          (estimate.isEmpty ? null : estimate.protein),
      cents: cents,
      costIsEstimate: own == null && cents != null,
    );
  }

  /// How many recipes exist (not deleted, not single items). Updates live.
  Stream<int> watchCount() {
    final count = _db.recipes.id.count();
    final q = _db.selectOnly(_db.recipes)
      ..addColumns([count])
      ..where(_db.recipes.deletedAt.isNull() & _db.recipes.ownFoodId.isNull());
    return q.watchSingle().map((row) => row.read(count) ?? 0);
  }

  // ---------------------------------------------------------------------------
  // One recipe

  /// A recipe with everything in it, or null once it's deleted. Updates
  /// live, including comments.
  Stream<RecipeDetail?> watchRecipe(String id) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          _db.recipes,
          _db.recipeTags,
          _db.tags,
          _db.recipeVariants,
          _db.recipeSteps,
          _db.recipeIngredients,
          _db.recipeTools,
          _db.recipeSides,
          _db.comments,
        },
      )
      .watch()
      .asyncMap((_) => loadRecipe(id));

  Future<RecipeDetail?> loadRecipe(String id) async {
    final recipe = await (_db.select(
      _db.recipes,
    )..where((r) => r.id.equals(id) & r.deletedAt.isNull())).getSingleOrNull();
    if (recipe == null) return null;

    final tagRows =
        await (_db.select(_db.recipeTags).join([
              innerJoin(_db.tags, _db.tags.id.equalsExp(_db.recipeTags.tagId)),
            ])..where(
              _db.recipeTags.recipeId.equals(id) & _db.tags.deletedAt.isNull(),
            ))
            .get();
    final tags = [for (final row in tagRows) row.readTable(_db.tags)]
      ..sort(
        (a, b) => a.kind.index != b.kind.index
            ? a.kind.index - b.kind.index
            : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );

    final sides =
        await (_db.select(_db.recipeSides)
              ..where((t) => t.recipeId.equals(id))
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .get();

    return RecipeDetail(
      recipe: recipe,
      tags: tags,
      sides: sides,
      goesWith: await _goesWith(sides),
      variants:
          await (_db.select(_db.recipeVariants)
                ..where((t) => t.recipeId.equals(id))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get(),
      steps:
          await (_db.select(_db.recipeSteps)
                ..where((t) => t.recipeId.equals(id))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get(),
      ingredients:
          await (_db.select(_db.recipeIngredients)
                ..where((t) => t.recipeId.equals(id))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get(),
      tools:
          await (_db.select(_db.recipeTools)
                ..where((t) => t.recipeId.equals(id))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get(),
      comments:
          await (_db.select(_db.comments)
                ..where((c) => c.recipeId.equals(id) & c.deletedAt.isNull())
                ..orderBy([
                  (c) => OrderingTerm.asc(c.createdAt),
                  (c) => OrderingTerm.asc(c.rowId),
                ]))
              .get(),
    );
  }

  /// The "Goes with" lines that still point at something: deleted
  /// recipes and tags are left out (their rows stay, D-115).
  Future<List<GoesWithItem>> _goesWith(List<RecipeSide> sides) async {
    if (sides.isEmpty) return const [];
    final recipeIds = {for (final s in sides) ?s.sideRecipeId};
    final tagIds = {for (final s in sides) ?s.sideTagId};
    final titles = {
      for (final r in await (_db.select(
        _db.recipes,
      )..where((r) => r.id.isIn(recipeIds) & r.deletedAt.isNull())).get())
        r.id: r.title,
    };
    final tagNames = {
      for (final t in await (_db.select(
        _db.tags,
      )..where((t) => t.id.isIn(tagIds) & t.deletedAt.isNull())).get())
        t.id: t.name,
    };
    return [
      for (final s in sides)
        if (s.sideRecipeId case final id? when titles.containsKey(id))
          GoesWithItem(recipeId: id, name: titles[id]!)
        else if (s.sideTagId case final id? when tagNames.containsKey(id))
          GoesWithItem(tagId: id, name: tagNames[id]!),
    ];
  }

  /// Tags that make a kind of side ("Salad", "Veggie"): courses and the
  /// owner's own. Cuisines, methods, diets and meals don't ("Any Oven" was
  /// on the emulator, D-115).
  static const _sideKinds = {TagKind.course, TagKind.custom};

  /// What the "Goes with" sheet offers (D-115): the recipes with the
  /// course tag Side, by name, and the course and own tags those have
  /// (not Side itself), by kind and name; and the single items, the own
  /// ingredients' one-line recipes, by name (D-108), but not restaurant
  /// food's (D-180: never a side) or drinks' (D-210). Updates live.
  Stream<SideChoices> watchSideChoices() => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {_db.recipes, _db.recipeTags, _db.tags, _db.ownFoods},
      )
      .watch()
      .asyncMap((_) async {
        final rows =
            await (_db.select(_db.recipeTags).join([
                  innerJoin(
                    _db.tags,
                    _db.tags.id.equalsExp(_db.recipeTags.tagId),
                  ),
                  innerJoin(
                    _db.recipes,
                    _db.recipes.id.equalsExp(_db.recipeTags.recipeId),
                  ),
                ])..where(
                  _db.tags.deletedAt.isNull() & _db.recipes.deletedAt.isNull(),
                ))
                .get();
        final tagsOf = <String, List<Tag>>{};
        final recipes = <String, Recipe>{};
        for (final row in rows) {
          final r = row.readTable(_db.recipes);
          recipes[r.id] = r;
          tagsOf.putIfAbsent(r.id, () => []).add(row.readTable(_db.tags));
        }
        bool isSideTag(Tag t) =>
            t.kind == TagKind.course && t.name.trim().toLowerCase() == 'side';
        final sides =
            [
              for (final e in tagsOf.entries)
                if (e.value.any(isSideTag)) recipes[e.key]!,
            ]..sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            );
        final tags = <String, Tag>{
          for (final r in sides)
            for (final t in tagsOf[r.id]!)
              if (_sideKinds.contains(t.kind) && !isSideTag(t)) t.id: t,
        };
        // Restaurant food is never a side (D-180), nor is a drink (D-210).
        final notSides = {
          for (final f
              in await (_db.select(_db.ownFoods)..where(
                    (f) =>
                        f.bought.equals(BoughtFrom.restaurant.name) |
                        f.course.equals(ItemCourse.drink.saved),
                  ))
                  .get())
            f.id,
        };
        final items = [
          for (final r
              in await (_db.select(_db.recipes)
                    ..where(
                      (r) => r.deletedAt.isNull() & r.ownFoodId.isNotNull(),
                    )
                    ..orderBy([(r) => OrderingTerm.asc(r.title.lower())]))
                  .get())
            if (!notSides.contains(r.ownFoodId)) r,
        ];
        return SideChoices(
          recipes: [for (final r in sides) (id: r.id, title: r.title)],
          items: [for (final r in items) (id: r.id, title: r.title)],
          tags: tags.values.toList()
            ..sort(
              (a, b) => a.kind.index != b.kind.index
                  ? a.kind.index - b.kind.index
                  : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            ),
        );
      });

  /// What a meal's "Drinks" can name (D-210): the drink single items
  /// (their one-line recipes) and the recipes with the course tag Drink,
  /// by name. Updates live.
  Stream<List<({String id, String title})>> watchDrinkChoices() => _db
      .customSelect(
        'SELECT r.id, r.title FROM recipes r '
        'JOIN own_foods f ON f.id = r.own_food_id '
        "WHERE r.deleted_at IS NULL AND f.deleted_at IS NULL "
        "AND f.course = 'drink' AND f.bought != 'restaurant' "
        'UNION '
        'SELECT r.id, r.title FROM recipes r '
        'JOIN recipe_tags rt ON rt.recipe_id = r.id '
        'JOIN tags t ON t.id = rt.tag_id '
        'WHERE r.deleted_at IS NULL AND r.own_food_id IS NULL '
        "AND t.deleted_at IS NULL AND t.kind = 'course' "
        "AND lower(trim(t.name)) = 'drink'",
        readsFrom: {_db.recipes, _db.recipeTags, _db.tags, _db.ownFoods},
      )
      .watch()
      .map(
        (rows) =>
            [
              for (final row in rows)
                (id: row.read<String>('id'), title: row.read<String>('title')),
            ]..sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            ),
      );

  /// Changes a recipe's sides (the page's "Goes with", D-115). Goes
  /// through [saveRecipe] like every other change to a recipe's parts.
  Future<void> setSides(
    String id, {
    required int sideCount,
    required bool onlyListedSides,
    required List<SideDraft> goesWith,
  }) => _db.transaction(() async {
    final d = await loadRecipe(id);
    if (d == null) return;
    await saveRecipe(
      d.toDraft().withSides(
        sideCount: sideCount,
        onlyListedSides: onlyListedSides,
        goesWith: goesWith,
      ),
    );
  });

  /// The name of the owner's other recipe that has the same name as
  /// [title] (by [recipeNameKey]), or null when it's free (D-027). Deleted
  /// recipes don't count; [exceptId] is the recipe being edited.
  Future<String?> sameNameAs(String title, {String? exceptId}) async {
    final key = recipeNameKey(title);
    final r = _db.recipes;
    final rows =
        await (_db.selectOnly(r)
              ..addColumns([r.id, r.title])
              ..where(
                r.deletedAt.isNull() &
                    r.ownFoodId.isNull() &
                    r.ownerId.equals(await meId()),
              ))
            .get();
    for (final row in rows) {
      final name = row.read(r.title)!;
      if (row.read(r.id) != exceptId && recipeNameKey(name) == key) {
        return name;
      }
    }
    return null;
  }

  /// Saves a new or edited recipe and returns its id. All its parts (steps,
  /// ingredients, variants, tags, tools) are replaced in one transaction
  /// (D-018). Favorite, rating and cooking history are kept. Throws
  /// [DuplicateRecipeName] when another recipe has the same name (D-027).
  ///
  /// [ownFoodId]: the recipe is the one-line recipe of that own ingredient
  /// (a single item, D-108; `OwnFoodRepository` makes them): no name check,
  /// as it's never in the Library. Without it, an edit keeps the column.
  Future<String> saveRecipe(
    RecipeDraft d, {
    String? ownFoodId,
  }) => _db.transaction(() async {
    if (ownFoodId == null) {
      if (await sameNameAs(d.title, exceptId: d.id) case final taken?) {
        throw DuplicateRecipeName(taken);
      }
    }
    final now = DateTime.now();
    final id = d.id ?? newId();
    final fields = RecipesCompanion(
      title: Value(d.title.trim()),
      description: Value(_blankToNull(d.description)),
      coverPhoto: Value(d.coverPhoto),
      servings: Value(d.servings < 1 ? 1 : d.servings),
      prepMinutes: Value(d.prepMinutes),
      cookMinutes: Value(d.cookMinutes),
      totalMinutes: Value(d.totalMinutes),
      effort: Value(d.effort),
      leadTimeMinutes: Value(d.leadTimeMinutes),
      advancePrepNotes: Value(_blankToNull(d.advancePrepNotes)),
      fridgeDays: Value(d.fridgeDays),
      freezerDays: Value(d.freezerDays),
      freezeInstructions: Value(_blankToNull(d.freezeInstructions)),
      reheatInstructions: Value(_blankToNull(d.reheatInstructions)),
      costPerServingCents: Value(d.costPerServingCents),
      caloriesPerServing: Value(d.nutrition.kcal),
      proteinGramsPerServing: Value(d.nutrition.protein),
      fatGramsPerServing: Value(d.nutrition.fat),
      carbsGramsPerServing: Value(d.nutrition.carbs),
      // No numbers, no source; numbers with none were typed in.
      nutritionSource: Value(
        d.nutrition.isEmpty
            ? null
            : d.nutritionSource ?? NutritionSource.manual,
      ),
      autoPlan: Value(d.autoPlan),
      sourceType: Value(d.sourceType),
      sourceUrl: Value(_blankToNull(d.sourceUrl)),
      notes: Value(_blankToNull(d.notes)),
      sideCount: Value(d.sideCount.clamp(0, maxSides)),
      onlyListedSides: Value(d.onlyListedSides),
      ownFoodId: ownFoodId == null ? const Value.absent() : Value(ownFoodId),
      updatedAt: Value(now),
    );

    if (d.id == null) {
      await _db
          .into(_db.recipes)
          .insert(
            fields.copyWith(
              id: Value(id),
              ownerId: Value(await meId()),
              createdAt: Value(now),
            ),
          );
    } else {
      await (_db.update(
        _db.recipes,
      )..where((r) => r.id.equals(id))).write(fields);
      await _deleteParts(id);
    }

    await _db.batch((b) {
      b.insertAll(_db.recipeTags, [
        for (final tagId in d.tagIds)
          RecipeTagsCompanion.insert(recipeId: id, tagId: tagId),
      ]);
      b.insertAll(_db.recipeVariants, [
        for (final (i, v) in d.variants.indexed)
          RecipeVariantsCompanion.insert(
            id: Value(v.id),
            recipeId: id,
            position: i,
            name: v.name,
            methodTagId: Value(v.methodTagId),
            prepMinutes: Value(v.prepMinutes),
            cookMinutes: Value(v.cookMinutes),
            totalMinutes: Value(v.totalMinutes),
          ),
      ]);
      final variantIds = {for (final v in d.variants) v.id};
      b.insertAll(_db.recipeSteps, [
        for (final (i, s) in d.steps.indexed)
          RecipeStepsCompanion.insert(
            id: Value(s.id),
            recipeId: id,
            position: i,
            body: s.text,
            groupName: Value(s.groupName),
            photo: Value(s.photo),
            timerSeconds: Value(s.timerSeconds),
            // A step can't point at a variant that was removed.
            variantId: Value(
              variantIds.contains(s.variantId) ? s.variantId : null,
            ),
          ),
      ]);
      b.insertAll(_db.recipeTools, [
        for (final (i, name) in d.tools.indexed)
          RecipeToolsCompanion.insert(recipeId: id, position: i, name: name),
      ]);
      // Each line once, and never the recipe itself.
      final sides = [
        for (final s in {...d.goesWith})
          if (s.recipeId != id && (s.recipeId ?? s.tagId) != null) s,
      ];
      b.insertAll(_db.recipeSides, [
        for (final (i, s) in sides.indexed)
          RecipeSidesCompanion.insert(
            recipeId: id,
            position: i,
            sideRecipeId: Value(s.recipeId),
            sideTagId: Value(s.recipeId == null ? s.tagId : null),
          ),
      ]);
    });

    final ingredientIds = await _canonicalIngredients(d.ingredients);
    await _db.batch((b) {
      b.insertAll(_db.recipeIngredients, [
        for (final (i, ing) in d.ingredients.indexed)
          RecipeIngredientsCompanion.insert(
            id: Value(ing.id),
            recipeId: id,
            position: i,
            groupName: Value(ing.groupName),
            quantity: Value(ing.quantity),
            quantityMax: Value(ing.quantityMax),
            unit: Value(ing.unit),
            ingredientId: Value(ingredientIds[_key(ing.name)]),
            name: ing.name,
            rawText: ing.rawText,
            note: Value(ing.note),
            optional: Value(ing.optional),
          ),
      ]);
    });
    return id;
  });

  Future<void> _deleteParts(String recipeId) async {
    // Steps first: they point at variants.
    await (_db.delete(
      _db.recipeSteps,
    )..where((t) => t.recipeId.equals(recipeId))).go();
    await (_db.delete(
      _db.recipeVariants,
    )..where((t) => t.recipeId.equals(recipeId))).go();
    await (_db.delete(
      _db.recipeIngredients,
    )..where((t) => t.recipeId.equals(recipeId))).go();
    await (_db.delete(
      _db.recipeTools,
    )..where((t) => t.recipeId.equals(recipeId))).go();
    await (_db.delete(
      _db.recipeTags,
    )..where((t) => t.recipeId.equals(recipeId))).go();
    await (_db.delete(
      _db.recipeSides,
    )..where((t) => t.recipeId.equals(recipeId))).go();
  }

  static String _key(String name) => name.trim().toLowerCase();

  /// Finds or creates the canonical ingredient for each name; returns
  /// lower-case name → id.
  Future<Map<String, String>> _canonicalIngredients(
    List<IngredientDraft> list,
  ) async {
    final names = {for (final i in list) _key(i.name)}..remove('');
    if (names.isEmpty) return {};
    final existing = await (_db.select(
      _db.ingredients,
    )..where((i) => i.name.isIn(names))).get();
    final result = {for (final i in existing) i.name: i.id};
    for (final name in names.difference(result.keys.toSet())) {
      final id = newId();
      await _db
          .into(_db.ingredients)
          .insert(IngredientsCompanion.insert(id: Value(id), name: name));
      result[name] = id;
    }
    return result;
  }

  static String? _blankToNull(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();

  // ---------------------------------------------------------------------------
  // Quick actions

  /// The ingredient names used in the owner's recipes, the most used first
  /// (one per name, any case): the "+ Add ingredient" pop-up's suggestions
  /// (D-104).
  Future<List<String>> ingredientNames() async {
    final rows = await _db
        .customSelect(
          'SELECT MIN(ri.name) AS name, COUNT(*) AS n '
          'FROM recipe_ingredients ri JOIN recipes r ON r.id = ri.recipe_id '
          // Not single items' lines (D-108): their own ingredient is
          // suggested already.
          'WHERE r.deleted_at IS NULL AND r.own_food_id IS NULL '
          'AND TRIM(ri.name) <> \'\' '
          'GROUP BY LOWER(TRIM(ri.name)) ORDER BY n DESC, name LIMIT 500',
          readsFrom: {_db.recipeIngredients, _db.recipes},
        )
        .get();
    return [for (final r in rows) r.read<String>('name').trim()];
  }

  Future<void> setFavorite(String id, bool favorite) =>
      _update(id, RecipesCompanion(isFavorite: Value(favorite)));

  Future<void> setRating(String id, int? rating) =>
      _update(id, RecipesCompanion(rating: Value(rating)));

  /// Soft delete; [restore] undoes it.
  Future<void> delete(String id) =>
      _update(id, RecipesCompanion(deletedAt: Value(DateTime.now())));

  Future<void> restore(String id) =>
      _update(id, const RecipesCompanion(deletedAt: Value(null)));

  /// Soft-deletes several recipes at once (the library's selection);
  /// [restoreAll] undoes it.
  Future<void> deleteAll(List<String> ids) {
    final now = DateTime.now();
    return (_db.update(_db.recipes)..where((r) => r.id.isIn(ids))).write(
      RecipesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  // ---------------------------------------------------------------------------
  // Sample recipes (D-021)

  /// Soft-deletes every sample recipe; returns their ids for
  /// [restoreAll].
  Future<List<String>> deleteSamples() => _db.transaction(() async {
    final rows =
        await (_db.select(_db.recipes)..where(
              (r) =>
                  r.sourceType.equalsValue(RecipeSource.sample) &
                  r.deletedAt.isNull(),
            ))
            .get();
    final ids = [for (final r in rows) r.id];
    final now = DateTime.now();
    await (_db.update(_db.recipes)..where((r) => r.id.isIn(ids))).write(
      RecipesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    return ids;
  });

  Future<void> restoreAll(List<String> ids) =>
      (_db.update(_db.recipes)..where((r) => r.id.isIn(ids))).write(
        RecipesCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> _update(String id, RecipesCompanion c) =>
      (_db.update(_db.recipes)..where((r) => r.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );

  // ---------------------------------------------------------------------------
  // Comments

  Future<void> addComment(String recipeId, String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await _db
        .into(_db.comments)
        .insert(
          CommentsCompanion.insert(
            recipeId: recipeId,
            authorId: await meId(),
            body: text,
          ),
        );
  }

  Future<void> deleteComment(String id) =>
      (_db.update(_db.comments)..where((c) => c.id.equals(id))).write(
        CommentsCompanion(
          deletedAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );

  /// Undoes [deleteComment].
  Future<void> restoreComment(String id) =>
      (_db.update(_db.comments)..where((c) => c.id.equals(id))).write(
        CommentsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now()),
        ),
      );
}
