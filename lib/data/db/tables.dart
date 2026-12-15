import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/recipes/recipe_enums.dart';

const _uuid = Uuid();

/// A new random UUID (v4) for a row key (D-005).
String newId() => _uuid.v4();

/// UUID key, timestamps and soft delete: every table that is its own thing
/// (D-005). Ready to sync later.
mixin SyncedRow on Table {
  TextColumn get id => text().clientDefault(newId)();
  DateTimeColumn get createdAt => dateTime().clientDefault(DateTime.now)();
  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Part of a recipe (a step, an ingredient, …). These rows are replaced
/// whenever the recipe is saved, so they have no timestamps of their own:
/// the recipe is the unit that changes and, later, syncs (D-018).
mixin RecipeChild on Table {
  TextColumn get id => text().clientDefault(newId)();
  TextColumn get recipeId => text().references(Recipes, #id)();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// People. For now only the owner ("me"); others arrive with sharing.
class Profiles extends Table with SyncedRow {
  TextColumn get displayName => text()();
  BoolColumn get isMe => boolean().withDefault(const Constant(false))();
}

class Recipes extends Table with SyncedRow {
  TextColumn get ownerId => text().references(Profiles, #id)();
  TextColumn get visibility => textEnum<RecipeVisibility>().withDefault(
    Constant(RecipeVisibility.private.name),
  )();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();

  /// Relative to the app's documents folder: `photos/<uuid>.jpg`.
  TextColumn get coverPhoto => text().nullable()();
  IntColumn get servings => integer().withDefault(const Constant(4))();
  IntColumn get prepMinutes => integer().nullable()();
  IntColumn get cookMinutes => integer().nullable()();
  IntColumn get totalMinutes => integer().nullable()();
  TextColumn get effort => textEnum<Effort>().nullable()();
  IntColumn get leadTimeMinutes => integer().nullable()();
  TextColumn get advancePrepNotes => text().nullable()();
  IntColumn get fridgeDays => integer().nullable()();
  IntColumn get freezerDays => integer().nullable()();
  TextColumn get freezeInstructions => text().nullable()();
  TextColumn get reheatInstructions => text().nullable()();
  IntColumn get costPerServingCents => integer().nullable()();
  IntColumn get rating => integer().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get autoPlan => boolean().withDefault(const Constant(true))();
  IntColumn get timesCooked => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastCookedAt => dateTime().nullable()();
  TextColumn get sourceType => textEnum<RecipeSource>().withDefault(
    Constant(RecipeSource.manual.name),
  )();
  TextColumn get sourceUrl => text().nullable()();
  TextColumn get notes => text().nullable()();
}

class Tags extends Table with SyncedRow {
  TextColumn get kind => textEnum<TagKind>()();
  TextColumn get name => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {kind, name},
  ];
}

class RecipeTags extends Table {
  TextColumn get recipeId => text().references(Recipes, #id)();
  TextColumn get tagId => text().references(Tags, #id)();

  @override
  Set<Column> get primaryKey => {recipeId, tagId};
}

/// Another way to cook a recipe, e.g. "Air fryer" next to "Oven".
class RecipeVariants extends Table with RecipeChild {
  TextColumn get name => text()();
  TextColumn get methodTagId => text().nullable().references(Tags, #id)();
  IntColumn get prepMinutes => integer().nullable()();
  IntColumn get cookMinutes => integer().nullable()();
  IntColumn get totalMinutes => integer().nullable()();
}

class RecipeSteps extends Table with RecipeChild {
  TextColumn get body => text()();
  TextColumn get groupName => text().nullable()();
  TextColumn get photo => text().nullable()();
  IntColumn get timerSeconds => integer().nullable()();

  /// Null = the step applies to every variant.
  TextColumn get variantId =>
      text().nullable().references(RecipeVariants, #id)();
}

/// The canonical list of ingredients ("flour"), shared by all recipes. The
/// shopping list (1d) and the pantry (Phase 2) build on it.
class Ingredients extends Table with SyncedRow {
  /// Lower-case, trimmed.
  TextColumn get name => text().unique()();

  /// Store aisle, for grouping the shopping list (filled in from 1d).
  TextColumn get aisle => text().nullable()();
}

class RecipeIngredients extends Table with RecipeChild {
  TextColumn get groupName => text().nullable()();
  RealColumn get quantity => real().nullable()();
  RealColumn get quantityMax => real().nullable()();

  /// A unit key from `domain/ingredients/units.dart`.
  TextColumn get unit => text().nullable()();
  TextColumn get ingredientId =>
      text().nullable().references(Ingredients, #id)();

  /// As written in the recipe ("large onion").
  TextColumn get name => text()();

  /// The line as typed, shown again in the editor.
  TextColumn get rawText => text()();
  TextColumn get note => text().nullable()();
  BoolColumn get optional => boolean().withDefault(const Constant(false))();
}

class RecipeTools extends Table with RecipeChild {
  TextColumn get name => text()();
}

class Comments extends Table with SyncedRow {
  TextColumn get recipeId => text().references(Recipes, #id)();
  TextColumn get authorId => text().references(Profiles, #id)();
  TextColumn get body => text()();
}

/// Unused in the UI until sharing exists (the owner's own "like" is the
/// favorite flag), but here so the data model is ready (D-005).
class Likes extends Table with SyncedRow {
  TextColumn get recipeId => text().references(Recipes, #id)();
  TextColumn get authorId => text().references(Profiles, #id)();

  @override
  List<Set<Column>> get uniqueKeys => [
    {recipeId, authorId},
  ];
}
