import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/sharing/shared_servings.dart';

/// Servings to cook a shared dish (D-281).
void main() {
  test('one serving per person eating: members not tapped off and guests', () {
    expect(sharedServings(membersEating: 3, guests: 2), (
      people: 5,
      servings: 5,
    ));
  });

  test('the people eating its leftovers and the cook\'s extra add servings, '
      'not people', () {
    expect(
      sharedServings(membersEating: 2, guests: 0, leftoverPeople: 2, extra: 1),
      (people: 2, servings: 5),
    );
  });

  test('never fewer than 1 person or 1 serving: everyone tapped off, a '
      'negative extra, a negative guest count', () {
    expect(sharedServings(membersEating: 0, guests: 0), (
      people: 1,
      servings: 1,
    ));
    expect(sharedServings(membersEating: 2, guests: -3, extra: -5), (
      people: 2,
      servings: 1,
    ));
  });
}
