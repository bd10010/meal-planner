import 'package:drift/drift.dart';

import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/shopping/shopping_list.dart';
import '../db/database.dart';

/// A recipe on the shopping list without a day (1d2, D-300).
class ChosenRecipe {
  const ChosenRecipe({
    required this.id,
    required this.recipe,
    required this.servings,
    required this.bought,
    required this.ingredients,
    required this.addedAt,
  });

  final String id;
  final Recipe recipe;

  /// How many servings to buy for.
  final int servings;

  /// The shopping keys already bought for it.
  final Set<String> bought;
  final List<RecipeIngredient> ingredients;

  /// When it was put on the list.
  final DateTime addedAt;

  String get title => recipe.title;

  /// What it needs, bought on [day].
  List<ShoppingSource> sources(Day day) =>
      sourcesOf(recipe, ingredients, servings: servings, day: day, id: id);

  /// What [servings] servings of [recipe] need, bought on [day] and used
  /// fresh: nothing to freeze, as no day says when it's cooked.
  static List<ShoppingSource> sourcesOf(
    Recipe recipe,
    List<RecipeIngredient> ingredients, {
    required int servings,
    required Day day,
    required String id,
  }) => [
    for (final i in ingredients)
      ShoppingSource(
        mealId: id,
        chosenId: id,
        day: day,
        addedOn: day,
        slot: MealSlot.dinner,
        recipeTitle: recipe.title,
        name: i.name,
        quantity: i.quantity,
        quantityMax: i.quantityMax,
        unit: i.unit,
        factor: recipe.servings <= 0 ? 1 : servings / recipe.servings,
        optional: i.optional,
      ),
  ];
}

/// What [ChosenRecipeRepository.choose] changed, for Undo.
typedef ChosenUndo = ({List<String> added, List<ChosenRecipeRow> before});

/// The recipes the owner shops for without planning them on days (1d2,
/// D-300). Each stays until removed, and keeps what was bought for it.
class ChosenRecipeRepository {
  ChosenRecipeRepository(this._db);

  final AppDatabase _db;

  /// The chosen recipes, in the order they were chosen; not those whose
  /// recipe is deleted.
  Stream<List<ChosenRecipe>> watch() {
    final c = _db.chosenRecipes, r = _db.recipes, i = _db.recipeIngredients;
    final q =
        _db.select(c).join([
            innerJoin(r, r.id.equalsExp(c.recipeId)),
            leftOuterJoin(i, i.recipeId.equalsExp(r.id)),
          ])
          ..where(c.deletedAt.isNull() & r.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(c.createdAt),
            OrderingTerm.asc(c.rowId),
            OrderingTerm.asc(i.position),
          ]);
    return q.watch().map((rows) {
      final byId = <String, ChosenRecipe>{};
      for (final row in rows) {
        final chosen = row.readTable(c);
        final one = byId.putIfAbsent(
          chosen.id,
          () => ChosenRecipe(
            id: chosen.id,
            recipe: row.readTable(r),
            servings: chosen.servings,
            bought: chosen.bought,
            ingredients: [],
            addedAt: chosen.createdAt,
          ),
        );
        if (row.readTableOrNull(i) case final line?) one.ingredients.add(line);
      }
      return byId.values.toList();
    });
  }

  /// Puts recipes on the shopping list: recipe id → servings (null: as
  /// many as the recipe makes). One that's there already isn't added
  /// twice: it gets the new servings, and starts unbought again.
  Future<ChosenUndo> choose(Map<String, int?> recipes) =>
      _db.transaction(() async {
        final added = <String>[], before = <ChosenRecipeRow>[];
        for (final MapEntry(key: recipeId, value: wanted) in recipes.entries) {
          final recipe = await (_db.select(
            _db.recipes,
          )..where((r) => r.id.equals(recipeId))).getSingleOrNull();
          if (recipe == null) continue;
          final servings = wanted ?? recipe.servings;
          final there =
              await (_db.select(_db.chosenRecipes)..where(
                    (c) => c.deletedAt.isNull() & c.recipeId.equals(recipeId),
                  ))
                  .getSingleOrNull();
          if (there != null) {
            before.add(there);
            await _update(
              there.id,
              ChosenRecipesCompanion(
                servings: Value(servings),
                bought: const Value({}),
              ),
            );
            continue;
          }
          final id = newId();
          await _db
              .into(_db.chosenRecipes)
              .insert(
                ChosenRecipesCompanion.insert(
                  id: Value(id),
                  recipeId: recipeId,
                  servings: servings,
                ),
              );
          added.add(id);
        }
        return (added: added, before: before);
      });

  /// Undoes [choose].
  Future<void> undoChoose(ChosenUndo undo) => _db.transaction(() async {
    for (final id in undo.added) {
      await remove(id);
    }
    for (final row in undo.before) {
      await _update(
        row.id,
        ChosenRecipesCompanion(
          servings: Value(row.servings),
          bought: Value(row.bought),
        ),
      );
    }
  });

  Future<void> setServings(String id, int servings) =>
      _update(id, ChosenRecipesCompanion(servings: Value(servings)));

  /// Takes it off the list (soft delete); [restore] undoes it.
  Future<void> remove(String id) =>
      _update(id, ChosenRecipesCompanion(deletedAt: Value(DateTime.now())));

  Future<void> restore(String id) =>
      _update(id, const ChosenRecipesCompanion(deletedAt: Value(null)));

  /// Marks the item [key] bought, or not, for the chosen recipes [ids].
  Future<void> setBought(Set<String> ids, String key, bool on) =>
      _db.transaction(() async {
        for (final row in await (_db.select(
          _db.chosenRecipes,
        )..where((c) => c.id.isIn(ids))).get()) {
          if (row.bought.contains(key) == on) continue;
          await _update(
            row.id,
            ChosenRecipesCompanion(
              bought: Value(
                on ? {...row.bought, key} : ({...row.bought}..remove(key)),
              ),
            ),
          );
        }
      });

  /// Nothing bought for any of [ids] any more; returns what was, for Undo
  /// ([restoreBought]).
  Future<Map<String, Set<String>>> clearBought(Iterable<String> ids) =>
      _db.transaction(() async {
        final had = {
          for (final row in await (_db.select(
            _db.chosenRecipes,
          )..where((c) => c.id.isIn(ids))).get())
            if (row.bought.isNotEmpty) row.id: row.bought,
        };
        await restoreBought({for (final id in had.keys) id: const {}});
        return had;
      });

  Future<void> restoreBought(Map<String, Set<String>> bought) =>
      _db.transaction(() async {
        for (final MapEntry(key: id, value: keys) in bought.entries) {
          await _update(id, ChosenRecipesCompanion(bought: Value(keys)));
        }
      });

  Future<void> _update(String id, ChosenRecipesCompanion c) =>
      (_db.update(_db.chosenRecipes)..where((t) => t.id.equals(id))).write(
        c.copyWith(updatedAt: Value(DateTime.now())),
      );
}
