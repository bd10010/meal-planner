/// Enums shared by the database and the domain. They're stored by name
/// (drift `textEnum`), so renaming a value needs a migration; adding one
/// doesn't.
library;

/// Who can see a recipe once sharing exists (D-005). Everything is private
/// for now.
enum RecipeVisibility { private, public }

enum Effort {
  easy('Easy'),
  medium('Medium'),
  hard('Hard');

  const Effort(this.label);
  final String label;
}

/// Where a recipe came from. `sample`: one of the built-in sample recipes,
/// which can be removed all at once (D-021).
enum RecipeSource { manual, url, photo, sample }

/// What a row of `recipes` is (D-106, schema v11): a recipe, or a meal
/// part, a small food put together without steps (a PB&J sandwich, cereal
/// and milk). Meal parts have their own view in the Library and aren't
/// planned on their own; meal formulas (D-105) will build meals from them.
enum RecipeKind { recipe, part }

/// Where a recipe's own nutrition numbers came from (D-083, D-085):
/// `site`, the imported page's JSON-LD; `manual`, typed in the editor. No
/// numbers of its own (null) = the app's estimate.
enum NutritionSource { site, manual }

/// The kinds of tags. A recipe can have any number of each (several
/// cuisines, for example).
enum TagKind {
  cuisine('Cuisine'),
  method('Method'),
  mealType('Meal'),
  course('Course'),
  diet('Diet'),
  custom('Other');

  const TagKind(this.label);
  final String label;
}
