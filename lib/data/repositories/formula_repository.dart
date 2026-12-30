import 'package:drift/drift.dart';

import '../../domain/nutrition/own_food.dart';
import '../../domain/planner/planner.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../db/database.dart';
import '../sharing/shared_meals.dart' show meQuery;

/// Meal formulas (D-105, D-415): meals built from parts, which plans fill
/// in. Only on this phone, like the presets.
class FormulaRepository {
  FormulaRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  SimpleSelectStatement<$MealFormulasTable, MealFormulaRow> _live() =>
      _db.select(_db.mealFormulas)
        ..where((f) => f.deletedAt.isNull())
        ..orderBy([
          (f) => OrderingTerm.asc(f.name.lower()),
          (f) => OrderingTerm.asc(f.createdAt),
        ]);

  static MealFormula _of(MealFormulaRow r) => MealFormula(
    id: r.id,
    name: r.name,
    meals: mealsFromText(r.meals),
    parts: partsFromText(r.parts),
  );

  /// Every formula, by name.
  Stream<List<MealFormula>> watchAll() =>
      _live().watch().map((rows) => [for (final r in rows) _of(r)]);

  Future<List<MealFormula>> all() async => [
    for (final r in await _live().get()) _of(r),
  ];

  /// Null when there's none, or it was deleted.
  Future<MealFormula?> byId(String id) async {
    final row = await (_live()..where((f) => f.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _of(row);
  }

  /// Saves [f] (a new one when its id is empty); returns its id.
  Future<String> save(MealFormula f) async {
    final id = f.id.isEmpty ? newId() : f.id;
    await _db
        .into(_db.mealFormulas)
        .insertOnConflictUpdate(
          MealFormulasCompanion(
            id: Value(id),
            name: Value(f.name.trim()),
            meals: Value(mealsText(f.meals)),
            parts: Value(partsToText(f.parts)),
            updatedAt: Value(_now()),
            deletedAt: const Value(null),
          ),
        );
    return id;
  }

  /// Deletes it (soft); [restore] brings it back.
  Future<void> delete(String id) => _setDeleted(id, _now());

  Future<void> restore(String id) => _setDeleted(id, null);

  Future<void> _setDeleted(String id, DateTime? at) =>
      (_db.update(_db.mealFormulas)..where((f) => f.id.equals(id))).write(
        MealFormulasCompanion(deletedAt: Value(at), updatedAt: Value(_now())),
      );

  /// What a formula's parts can pick from, with the names to show them by.
  /// Updates live.
  Stream<FormulaChoices> watchChoices() => _db
      .customSelect(
        // A text of its own: watchers of one text share a stream (L-410).
        "SELECT 'formula choices'",
        readsFrom: {
          _db.recipes,
          _db.recipeTags,
          _db.tags,
          _db.ownFoods,
          _db.profiles,
        },
      )
      .watch()
      .asyncMap((_) async {
        final r = _db.recipes, t = _db.tags, l = _db.recipeTags;
        // Restaurant food is never a part of one (D-180).
        final eatenOut = {
          for (final f in await (_db.select(
            _db.ownFoods,
          )..where((f) => f.bought.equals(BoughtFrom.restaurant.name))).get())
            f.id,
        };
        final recipes = [
          for (final row
              in await (_db.select(r)
                    ..where(
                      (r) =>
                          r.deletedAt.isNull() &
                          r.ownerId.isInQuery(meQuery(_db)),
                    )
                    ..orderBy([(r) => OrderingTerm.asc(r.title.lower())]))
                  .get())
            if (!eatenOut.contains(row.ownFoodId)) row,
        ];
        final titles = {for (final row in recipes) row.id: row.title};
        final tagged = <String, Set<String>>{};
        for (final link in await _db.select(l).get()) {
          if (titles.containsKey(link.recipeId)) {
            tagged.putIfAbsent(link.tagId, () => {}).add(link.recipeId);
          }
        }
        final tags =
            await (_db.select(t)
                  ..where((t) => t.deletedAt.isNull())
                  ..orderBy([(t) => OrderingTerm.asc(t.name.lower())]))
                .get();
        return FormulaChoices(
          titles: titles,
          items: [
            for (final row in recipes)
              if (row.ownFoodId != null) (id: row.id, title: row.title),
          ],
          tags: [
            for (final kind in _kinds)
              for (final tag in tags)
                if (tag.kind == kind &&
                    tagged.containsKey(tag.id) &&
                    !_isSide(tag))
                  tag,
          ],
          tagNames: {for (final tag in tags) tag.id: tag.name},
          tagged: tagged,
        );
      });

  /// The tags worth picking a dish by, the owner's own first ("Sandwich",
  /// "Seasoning"); not how it's cooked, the meal or a diet.
  static const _kinds = [TagKind.custom, TagKind.course, TagKind.cuisine];

  /// "Any side" stands for it, simple foods included.
  static bool _isSide(Tag t) =>
      t.kind == TagKind.course && t.name.trim().toLowerCase() == 'side';
}

/// What a formula's parts can pick from ([FormulaRepository.watchChoices]).
class FormulaChoices {
  const FormulaChoices({
    this.titles = const {},
    this.items = const [],
    this.tags = const [],
    this.tagNames = const {},
    this.tagged = const {},
  });

  /// The owner's recipes and simple foods, by id, with no restaurant food.
  final Map<String, String> titles;

  /// The simple foods among them, by name.
  final List<({String id, String title})> items;

  /// The tags to offer: those with a recipe.
  final List<Tag> tags;

  /// Every tag's name, by id.
  final Map<String, String> tagNames;

  /// The recipes with each tag, by the tag's id.
  final Map<String, Set<String>> tagged;

  /// How many dishes [part] can pick from; null with "Any side", which
  /// depends on the meal.
  int? countOf(FormulaPart part) => part.anySide
      ? null
      : {
          for (final id in part.recipeIds)
            if (titles.containsKey(id)) id,
          for (final id in part.tagIds)
            if (tagNames.containsKey(id)) ...?tagged[id],
        }.length;

  /// Whether [part] picks more dishes than it has to pick from, so no plan
  /// can fill it.
  bool tooFew(FormulaPart part) => switch (countOf(part)) {
    final n? => n < part.count,
    null => false,
  };
}
