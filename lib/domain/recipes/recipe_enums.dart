/// Enums shared by the database and the domain. They're stored by name
/// (drift `textEnum`), so renaming a value needs a migration; adding one
/// doesn't.
library;

/// Who can see a recipe (D-270, D-301), once its owner is signed in: only
/// them, their friends, or everyone who uses the app. A private account's
/// recipes are never seen by more than friends, whatever this says.
enum RecipeVisibility {
  private('Only me'),
  friends('Friends'),
  public('Everyone');

  const RecipeVisibility(this.label);
  final String label;
}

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
