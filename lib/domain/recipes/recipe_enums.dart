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
