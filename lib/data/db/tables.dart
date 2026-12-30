import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/body/weight.dart';
import '../../domain/leftovers/leftovers.dart';
import '../../domain/pantry/pantry.dart';
import '../../domain/planner/day.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/receipts/receipt_match.dart';
import '../../domain/reminders/meal_reminders.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/shopping/aisles.dart';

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

  /// The account this profile belongs to (Supabase's user id), once
  /// signed in (5b, D-272). Null on a phone that never signed in.
  TextColumn get userId => text().nullable()();
}

class Recipes extends Table with SyncedRow {
  TextColumn get ownerId => text().references(Profiles, #id)();

  /// Who can see it (D-301). The column's own default is Only me, so a row
  /// nobody thought about is never shown: `RecipeRepository` sets Everyone
  /// on a new recipe of yours.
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

  // Added in schema v5, so they come last, as the upgrade adds them.

  /// The recipe's own nutrition per serving, from its site or typed in;
  /// null = the estimate (D-083, D-085).
  RealColumn get caloriesPerServing => real().nullable()();
  RealColumn get proteinGramsPerServing => real().nullable()();
  RealColumn get fatGramsPerServing => real().nullable()();
  RealColumn get carbsGramsPerServing => real().nullable()();

  /// Null when there are no numbers of its own.
  TextColumn get nutritionSource => textEnum<NutritionSource>().nullable()();

  // Added in schema v13 (1c3, D-115).

  /// How many sides the planner adds when it picks this recipe; 0 = none.
  IntColumn get sideCount => integer().withDefault(const Constant(0))();

  /// Its sides come only from [RecipeSides] ("Only these sides"), even
  /// when a plan asks for random sides (D-115).
  BoolColumn get onlyListedSides =>
      boolean().withDefault(const Constant(false))();

  // Added in schema v14 (1m, D-108).

  /// Set on the one-line recipe that stands for one of the owner's own
  /// ingredients as a single item (chips, a banana): the planner, the
  /// shopping list and the food log treat it as a recipe, but it's never
  /// shown in the Library ([OwnFoods.meals]). No foreign key: the own
  /// ingredient keeps it in step (`OwnFoodRepository`).
  TextColumn get ownFoodId => text().nullable()();

  // Added in schema v18 (1y, D-230).

  /// The versions of one dish (Chili A, B, C) share it: the id of the
  /// recipe that was A when the dish was made, a plain key with no foreign
  /// key (it stays valid after A is deleted). Null: no versions.
  TextColumn get dishId => text().nullable()();

  /// The order versions were added: their letters, among those not
  /// deleted (D-230).
  IntColumn get versionOrder => integer().withDefault(const Constant(0))();

  // Added in schema v25 (5e, D-312).

  /// The recipe this one was saved from ("Save to my recipes"), so what you
  /// share about cooking it can lead there. A plain key, as [dishId]: that
  /// recipe may be gone from this phone. Kept on this phone only.
  TextColumn get copiedFrom => text().nullable()();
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

/// One line of a recipe's "Goes with" list (D-115): a side recipe, or a
/// tag that stands for every recipe with it ("Veggie"). Exactly one of the
/// two is set. Rows pointing at a deleted recipe or tag are kept, so Undo
/// brings them back; readers skip them.
class RecipeSides extends Table with RecipeChild {
  TextColumn get sideRecipeId => text().nullable().references(Recipes, #id)();
  TextColumn get sideTagId => text().nullable().references(Tags, #id)();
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

/// A calendar date as ISO text (`2026-12-21`), with no time or time zone
/// (D-020, D-032).
class DayConverter extends TypeConverter<Day, String> {
  const DayConverter();

  @override
  Day fromSql(String fromDb) => Day.parse(fromDb);

  @override
  String toSql(Day value) => value.iso;
}

/// Saved plan settings ("School week"), D-009. [settings] is
/// `PlanSettings` JSON, relative to the week (weekdays, the shopping day),
/// never fixed dates, so a preset works for any week.
class PlanPresets extends Table with SyncedRow {
  TextColumn get name => text()();
  TextColumn get settings => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  /// The automatic "Last used" preset: one row, overwritten by every plan.
  BoolColumn get isLastUsed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();
}

/// A meal formula (D-105, D-415, schema v27): "Sandwich lunch" = a sandwich
/// and 3 lunch sides, which plans fill in. Only this phone's; it isn't
/// synced. Rows are `MealFormulaRow`: `MealFormula` is the domain's (L-039).
@DataClassName('MealFormulaRow')
class MealFormulas extends Table with SyncedRow {
  TextColumn get name => text()();

  /// The meals plans use it for: [MealSlot] names, comma-joined, as
  /// [OwnFoods.meals].
  TextColumn get meals => text().withDefault(const Constant(''))();

  /// Its parts in order, as JSON (`partsToText`): how many dishes each
  /// picks, and from which recipes, simple foods and tags. Ids of deleted
  /// ones stay, so Undo brings them back; readers skip them.
  TextColumn get parts => text().withDefault(const Constant('[]'))();
}

/// One generated plan: the days it covers and the settings it was made
/// with, so it can be generated again.
class MealPlans extends Table with SyncedRow {
  TextColumn get startDay => text().map(const DayConverter())();
  TextColumn get endDay => text().map(const DayConverter())();

  /// The day the shopping for this plan is done, shown on the calendar.
  TextColumn get shoppingDay => text().map(const DayConverter())();
  TextColumn get settings => text()();
  IntColumn get seed => integer()();
  TextColumn get presetId => text().nullable().references(PlanPresets, #id)();
}

/// A meal on the calendar (D-032).
@TableIndex(name: 'planned_meals_day', columns: {#day})
class PlannedMeals extends Table with SyncedRow {
  TextColumn get day => text().map(const DayConverter())();
  TextColumn get slot => textEnum<MealSlot>()();

  /// Order within the slot, when a slot has more than one dish.
  IntColumn get position => integer().withDefault(const Constant(0))();
  TextColumn get mode => textEnum<MealMode>()();

  /// Null for a meal without a recipe (eat out, skip, or just a [title]).
  TextColumn get recipeId => text().nullable().references(Recipes, #id)();

  /// The way to cook it, or null for the recipe's own. No foreign key: a
  /// recipe's variants are replaced on every save (D-018); an id that's
  /// gone means the recipe's own way.
  TextColumn get variantId => text().nullable()();

  /// What to show for a meal without a recipe ("Pizza with friends").
  TextColumn get title => text().nullable()();

  /// Servings to cook (twice [people] when it makes leftovers) or to eat.
  IntColumn get servings => integer()();

  /// The owner's servings of it (D-140): ½ to 2, set by a plan aiming at
  /// targets or by hand; everyone else eats 1. [servings] includes it,
  /// rounded up.
  RealColumn get portion => real().withDefault(const Constant(1.0))();

  /// How many people eat it; the calendar shows people fed each day.
  IntColumn get people => integer()();

  /// Kept when the week is planned again.
  BoolColumn get locked => boolean().withDefault(const Constant(false))();
  TextColumn get status =>
      textEnum<MealStatus>().withDefault(Constant(MealStatus.planned.name))();

  /// For leftovers: the cooked meal they come from.
  TextColumn get leftoverOfId =>
      text().nullable().references(PlannedMeals, #id)();

  /// The generated plan this meal came from; null for one added by hand.
  TextColumn get planId => text().nullable().references(MealPlans, #id)();
  TextColumn get note => text().nullable()();

  // Added in schema v21 (5c-1, D-280, D-281).

  /// The shared plan this dish is on; null: one of your own. A shared
  /// dish's [people] and [servings] are worked out on the phone from who's
  /// eating, [guests] and [extraServings] (D-281); its [portion] is yours.
  TextColumn get sharedPlanId =>
      text().nullable().references(SharedPlans, #id)();

  /// The profile that tapped "I'll make it": the dish is on their list.
  TextColumn get claimedBy => text().nullable()();

  /// People eating a shared dish who aren't in the app.
  IntColumn get guests => integer().withDefault(const Constant(0))();

  /// Servings the cook adds to a shared dish's worked-out ones.
  IntColumn get extraServings => integer().withDefault(const Constant(0))();
}

/// A plan shared with other people (5c-1, D-278 to D-281). Written only by
/// the sync service, from the server (whose RPCs make and change plans).
@DataClassName('SharedPlanRow')
class SharedPlans extends Table with SyncedRow {
  TextColumn get name => text()();
  TextColumn get startDay => text().map(const DayConverter())();
  TextColumn get endDay => text().map(const DayConverter())();

  /// The owner's profile. No foreign key: profiles of other people arrive
  /// in their own pull, and readers skip what's missing.
  TextColumn get ownerId => text()();

  /// 8 characters, shown as `K7QM-4X2P`.
  TextColumn get inviteCode => text()();
}

/// Someone in a shared plan ([deletedAt]: they left). Written only by the
/// sync service.
@DataClassName('PlanMemberRow')
class PlanMembers extends Table with SyncedRow {
  TextColumn get planId => text().references(SharedPlans, #id)();

  /// No foreign key, as for [SharedPlans.ownerId].
  TextColumn get profileId => text()();
}

/// Who's eating a shared dish: no row = eating (D-278, D-281). The id is a
/// UUIDv5 of the dish and the person, so every phone makes the same one.
@DataClassName('MealEaterRow')
class MealEaters extends Table with SyncedRow {
  TextColumn get mealId => text().references(PlannedMeals, #id)();
  TextColumn get profileId => text()();
  BoolColumn get eating => boolean().withDefault(const Constant(true))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {mealId, profileId},
  ];
}

/// Rows waiting to go up to the server (D-271). Filled by the triggers in
/// `sync.drift`, never by Dart code. [version] goes up each time the row
/// is queued again, so a push removes the entry only if it wasn't queued
/// again while sending.
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  /// The table's name (`planned_meals`, `meal_eaters`, `recipes`,
  /// `pantry_items`).
  TextColumn get rowTable => text()();
  TextColumn get rowId => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get queuedAt => text()();

  @override
  Set<Column> get primaryKey => {rowTable, rowId};
}

/// The last `server_updated_at` the phone has pulled, per server table
/// (D-271).
@DataClassName('SyncStateRow')
class SyncState extends Table {
  /// The server table's name.
  TextColumn get serverTable => text()();

  /// The server's timestamp, as it sent it (ISO 8601).
  TextColumn get cursor => text()();

  @override
  Set<Column> get primaryKey => {serverTable};
}

/// A row here while the sync service applies server rows, so the
/// triggers don't queue them back up (D-271).
@DataClassName('SyncApplyingRow')
class SyncApplying extends Table {
  IntColumn get id => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A shopping period (D-040): the days from [startDay] to [endDay], both
/// included, shopped for on the first. Periods never overlap (the
/// repository checks). Rows are `ShoppingPeriodRow`: `ShoppingPeriod` is
/// the domain's (L-039).
@DataClassName('ShoppingPeriodRow')
class ShoppingPeriods extends Table with SyncedRow {
  TextColumn get startDay => text().map(const DayConverter())();
  TextColumn get endDay => text().map(const DayConverter())();
}

/// What the owner does on the shopping list: ticks, and items added by
/// hand (D-036). The list itself is worked out from the planned meals
/// every time, so only these are stored.
@TableIndex(name: 'shopping_items_trip', columns: {#tripEnd})
class ShoppingItems extends Table with SyncedRow {
  /// The last day of the shopping trip it belongs to.
  TextColumn get tripEnd => text().map(const DayConverter())();

  /// The shopping key it ticks; for an item added by hand, its own.
  TextColumn get itemKey => text()();

  /// As typed, for an item added by hand ("2 lemons"); null for a tick on
  /// an item from the planned meals.
  TextColumn get name => text().nullable()();

  /// When it was ticked; null while it's still to buy.
  DateTimeColumn get checkedAt => dateTime().nullable()();
}

/// The owner's choices about an item on the shopping list, by shopping
/// key (D-036). Rows are `ShoppingPrefRow`: `ShoppingPref` is the domain's.
@DataClassName('ShoppingPrefRow')
class ShoppingPrefs extends Table with SyncedRow {
  TextColumn get itemKey => text()();

  /// True: always have it (a staple). False: not a staple, even one of the
  /// defaults. Null: the defaults decide.
  BoolColumn get staple => boolean().nullable()();

  /// The aisle the owner moved it to; null: guessed from the name.
  TextColumn get aisle => textEnum<Aisle>().nullable()();
}

/// A set of words as a JSON list, in order, so equal sets read the same.
class WordSetConverter extends TypeConverter<Set<String>, String> {
  const WordSetConverter();

  @override
  Set<String> fromSql(String fromDb) => {
    ...(jsonDecode(fromDb) as List).cast<String>(),
  };

  @override
  String toSql(Set<String> value) => jsonEncode(value.toList()..sort());
}

/// A recipe to shop for without planning it on a day (1d2, D-300). It
/// stays on the shopping list until the owner removes it.
@DataClassName('ChosenRecipeRow')
class ChosenRecipes extends Table with SyncedRow {
  TextColumn get recipeId => text().references(Recipes, #id)();
  IntColumn get servings => integer()();

  /// The shopping keys already bought for it. Kept here and not as a
  /// period's ticks ([ShoppingItems]): it's on no period of its own, and
  /// what was bought for it says nothing about a planned meal's share.
  TextColumn get bought =>
      text().map(const WordSetConverter()).withDefault(const Constant('[]'))();
}

/// A pantry shared with other people (5c-3, schema v22, D-290, D-291):
/// "Apartment". Written only by the sync service, from the server; it has
/// no owner. My pantry isn't one: its items have no [PantryItems.sharedPantryId].
@DataClassName('SharedPantryRow')
class SharedPantries extends Table with SyncedRow {
  TextColumn get name => text()();

  /// 8 characters, shown as `K7QM-4X2P`.
  TextColumn get inviteCode => text()();
}

/// Someone in a shared pantry ([deletedAt]: they left). Written only by
/// the sync service.
@DataClassName('PantryMemberRow')
class PantryMembers extends Table with SyncedRow {
  TextColumn get pantryId => text().references(SharedPantries, #id)();

  /// No foreign key, as for [SharedPlans.ownerId].
  TextColumn get profileId => text()();
}

/// Something at home (2a, schema v6, D-065). Rows are `PantryItemRow`:
/// `PantryItem` is the domain's (L-039).
@DataClassName('PantryItemRow')
class PantryItems extends Table with SyncedRow {
  /// What it is, as typed without its amount ("chicken thighs").
  TextColumn get name => text()();

  /// Its shopping key, so the shopping list finds it.
  TextColumn get itemKey => text()();

  /// How much was added, in [unit] (a units.dart key; null: a plain
  /// count). Null: no amount given ("some").
  RealColumn get quantity => real().nullable()();
  TextColumn get unit => text().nullable()();

  /// The share still there, 1 down to 0 (the domain's `left`).
  RealColumn get shareLeft => real().withDefault(const Constant(1.0))();
  TextColumn get place => textEnum<PantryPlace>()();
  TextColumn get addedOn => text().map(const DayConverter())();

  /// The last day it's good on; null: it keeps.
  TextColumn get expiresOn => text().nullable().map(const DayConverter())();

  /// When it was used up or thrown out, and which; null while it's there.
  /// Gone items stay as a record ([deletedAt] is for mistakes).
  DateTimeColumn get goneAt => dateTime().nullable()();
  TextColumn get goneReason => textEnum<PantryGone>().nullable()();

  // Added in schema v22 (5c-3, D-291).

  /// The shared pantry it's in; null: My pantry, never sent anywhere.
  /// Never changed once set: moving it makes a copy (`PantryRepository.move`).
  TextColumn get sharedPantryId =>
      text().nullable().references(SharedPantries, #id)();

  /// Who put it in the shared pantry (a profile's id). No foreign key, as
  /// for [SharedPlans.ownerId].
  TextColumn get addedBy => text().nullable()();
}

/// What marking a meal Made took from the pantry (D-065), so un-marking
/// it puts back exactly that. Rows are `PantryUseRow`.
@DataClassName('PantryUseRow')
@TableIndex(name: 'pantry_uses_meal', columns: {#mealId})
class PantryUses extends Table with SyncedRow {
  TextColumn get mealId => text().references(PlannedMeals, #id)();
  TextColumn get itemId => text().references(PantryItems, #id)();

  /// A share of the item as added (what its share left went down by).
  RealColumn get taken => real()();

  /// It used the item up (and marked it gone).
  BoolColumn get finished => boolean().withDefault(const Constant(false))();
}

/// A cooked dish that's left over (3a, schema v26, D-350): servings of a
/// meal marked Made that nobody ate, or one added by hand. Rows are
/// `LeftoverRow`: `LeftoverDish` is the domain's (L-039). Only this
/// phone's; it isn't synced.
@DataClassName('LeftoverRow')
@TableIndex(name: 'leftovers_meal', columns: {#mealId})
class Leftovers extends Table with SyncedRow {
  /// As shown, kept as it was cooked ("Chili (B)").
  TextColumn get title => text()();
  TextColumn get recipeId => text().nullable().references(Recipes, #id)();

  /// The cooked meal it comes from; null: added by hand.
  TextColumn get mealId => text().nullable().references(PlannedMeals, #id)();

  /// The servings [mealId] left when it was last counted, so a later
  /// change to the meal moves [servingsLeft] by the difference only.
  RealColumn get counted => real().withDefault(const Constant(0.0))();
  RealColumn get servingsLeft => real()();
  TextColumn get madeOn => text().map(const DayConverter())();

  /// The fridge or the freezer.
  TextColumn get place => textEnum<PantryPlace>()();

  /// The last day it's good on; null: no date (frozen).
  TextColumn get expiresOn => text().nullable().map(const DayConverter())();

  /// When it was eaten up or thrown out, and which; null while it's there.
  DateTimeColumn get goneAt => dateTime().nullable()();
  TextColumn get goneReason => textEnum<LeftoverGone>().nullable()();
}

/// What a leftovers meal marked Made took from a dish (D-350), so
/// un-marking it puts back exactly that.
@DataClassName('LeftoverUseRow')
@TableIndex(name: 'leftover_uses_meal', columns: {#mealId})
class LeftoverUses extends Table with SyncedRow {
  TextColumn get mealId => text().references(PlannedMeals, #id)();
  TextColumn get leftoverId => text().references(Leftovers, #id)();

  /// Servings.
  RealColumn get taken => real()();

  /// It ate the last of it (and marked it gone).
  BoolColumn get finished => boolean().withDefault(const Constant(false))();
}

/// Settings of this phone, by [name] (D-065). Not a [SyncedRow]: they
/// belong to the phone, not to the owner's data.
@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get name => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime().clientDefault(DateTime.now)();

  @override
  Set<Column> get primaryKey => {name};
}

/// A scanned receipt (2b, schema v7, D-067). Rows are `ReceiptScanRow`:
/// the domain has a `ReceiptRow` (a printed row, L-039).
@DataClassName('ReceiptScanRow')
class Receipts extends Table with SyncedRow {
  /// The store, as the app or the owner named it; null: not known.
  TextColumn get store => text().nullable()();

  /// The day shopped: the day printed on it, else the day scanned.
  TextColumn get shoppedOn => text().map(const DayConverter())();

  /// The total printed on it (tax included), if one was read.
  IntColumn get totalCents => integer().nullable()();

  /// What text recognition read, as JSON (a list of `OcrPage`s), so the
  /// rules can read it again once they get better, and be calibrated on
  /// real receipts.
  TextColumn get ocr => text().nullable()();
}

/// One line of a scanned receipt, as the owner left it on the review: what
/// was paid for what. The price history (D-067). Rows are
/// `ReceiptLineRow`.
@DataClassName('ReceiptLineRow')
@TableIndex(name: 'receipt_lines_key', columns: {#itemKey})
class ReceiptLines extends Table with SyncedRow {
  TextColumn get receiptId => text().references(Receipts, #id)();
  IntColumn get position => integer()();

  /// As printed ("KRO WHOLE MILK GAL").
  TextColumn get printed => text()();

  /// Paid, savings taken off; and the savings.
  IntColumn get cents => integer()();
  IntColumn get savedCents => integer().withDefault(const Constant(0))();

  /// Food (added to the pantry), not food, or unknown (left unanswered,
  /// so skipped).
  TextColumn get kind => textEnum<ReceiptKind>()();

  /// For food: what it was called, its shopping key, and how much.
  TextColumn get name => text().nullable()();
  TextColumn get itemKey => text().nullable()();
  RealColumn get quantity => real().nullable()();
  TextColumn get unit => text().nullable()();

  /// The pantry item it added.
  TextColumn get pantryItemId =>
      text().nullable().references(PantryItems, #id)();
}

/// What the owner said a receipt text is, by store (D-004, D-067): the
/// next receipt with the same text is read the same way. Rows are
/// `ReceiptAliasRow`.
@DataClassName('ReceiptAliasRow')
@TableIndex(name: 'receipt_aliases_text', columns: {#store, #printedKey})
class ReceiptAliases extends Table with SyncedRow {
  /// The store's name; '' when it wasn't known.
  TextColumn get store => text()();

  /// The printed text as `receiptTextKey` makes it.
  TextColumn get printedKey => text()();

  /// What it is; null: not food.
  TextColumn get name => text().nullable()();
}

/// The food log (3b, schema v8, D-090): food eaten off the plan, and what
/// was eaten of a planned meal ([mealId]) once its day is over, with its
/// numbers as they were then, so changing a recipe later doesn't change
/// past days. A planned meal with no row counts as one serving, as its
/// recipe has it now. Rows are `FoodLogRow`: the domain has `LoggedFood`.
@DataClassName('FoodLogRow')
@TableIndex(name: 'food_log_day', columns: {#day})
class FoodLog extends Table with SyncedRow {
  TextColumn get day => text().map(const DayConverter())();
  TextColumn get slot => textEnum<MealSlot>()();

  /// The planned meal it is; null for food off the plan.
  TextColumn get mealId => text().nullable().references(PlannedMeals, #id)();

  /// The recipe eaten, if it was one.
  TextColumn get recipeId => text().nullable().references(Recipes, #id)();

  /// As shown: the recipe's title, or what was typed ("1 apple").
  TextColumn get name => text()();

  /// How much was eaten, in servings of the numbers below.
  RealColumn get servings => real().withDefault(const Constant(1.0))();

  /// One serving's calories, grams of protein, fat and carbs, and cost in
  /// cents; null when not known.
  RealColumn get kcal => real().nullable()();
  RealColumn get protein => real().nullable()();
  RealColumn get fat => real().nullable()();
  RealColumn get carbs => real().nullable()();
  RealColumn get cents => real().nullable()();

  /// Some of the numbers are the app's estimate.
  BoolColumn get estimated => boolean().withDefault(const Constant(false))();

  /// The food table's id for typed food ("apple"), if it matched one.
  TextColumn get foodId => text().nullable()();
}

/// A meal's own time on one day (D-091, schema v8): when it's eaten or
/// when cooking starts, and whether it reminds. A meal with no row has the
/// usual time (in `app_settings`) and reminds. One live row per day and
/// meal (the repository keeps it so). Rows are `MealTimeRow`: the domain
/// has `MealTime` (L-039).
@DataClassName('MealTimeRow')
@TableIndex(name: 'meal_times_day', columns: {#day})
class MealTimes extends Table with SyncedRow {
  TextColumn get day => text().map(const DayConverter())();
  TextColumn get slot => textEnum<MealSlot>()();
  TextColumn get kind => textEnum<MealTimeKind>()();

  /// From midnight.
  IntColumn get minutes => integer()();
  BoolColumn get remind => boolean().withDefault(const Constant(true))();
}

/// A day's weight (3c, schema v9, D-102), in whole grams. One live row a
/// day: the repository soft-deletes the old one when another is typed.
/// Rows are `WeightRow`: the domain has `WeighIn` (L-039).
@DataClassName('WeightRow')
@TableIndex(name: 'weight_log_day', columns: {#day})
class WeightLog extends Table with SyncedRow {
  TextColumn get day => text().map(const DayConverter())();
  IntColumn get grams => integer()();
  TextColumn get source =>
      textEnum<WeightSource>().withDefault(const Constant('app'))();
}

/// The owner's own ingredients (schema v10, D-104): a name, the nutrition
/// on its label for an amount, and maybe a price. Rows are `OwnFoodRow`:
/// the domain has `OwnFood` (L-039).
@DataClassName('OwnFoodRow')
class OwnFoods extends Table with SyncedRow {
  TextColumn get name => text()();

  /// The amount the numbers are for, as typed ("1 bar", "2 tbsp (32 g)").
  TextColumn get amount => text()();

  /// Calories, and protein, fat and carbs in grams, for [amount]. Null:
  /// left blank, not known, so never counted as 0 (nullable since v19,
  /// D-241).
  RealColumn get kcal => real().nullable()();
  RealColumn get protein => real().nullable()();
  RealColumn get fat => real().nullable()();
  RealColumn get carbs => real().nullable()();

  /// The price in cents, for [priceAmount] (as typed; null: for [amount]).
  IntColumn get priceCents => integer().nullable()();
  TextColumn get priceAmount => text().nullable()();

  // Added in schema v14 (1m, D-108).

  /// The meals a plan may use it for as a single item (a side, or part of
  /// a meal of single items), as `MealSlot` names joined by commas; empty:
  /// never planned on its own.
  TextColumn get meals => text().withDefault(const Constant(''))();

  // Added in schema v16 (1t, D-180).

  /// Where it's bought ("McDonald's", "Walmart"); empty: not said.
  TextColumn get place => text().withDefault(const Constant(''))();

  /// `BoughtFrom` by name ("store", "restaurant"); empty: one of My foods,
  /// not bought ready to eat.
  TextColumn get bought => text().withDefault(const Constant(''))();

  // Added in schema v17 (1w, D-210).

  /// What a plan uses it as (`ItemCourse` by name): '' a food (a side, or
  /// part of a meal of single items), 'drink' a meal's drink.
  TextColumn get course => text().withDefault(const Constant(''))();
}
