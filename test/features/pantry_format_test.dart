import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/pantry/pantry.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/features/pantry/pantry_format.dart';

PantryItem milk({
  double? quantity,
  String? unit,
  double left = 1,
  PantryPlace place = PantryPlace.fridge,
  Day? addedOn,
  Day? expiresOn,
}) => PantryItem(
  id: '1',
  name: 'milk',
  key: 'milk',
  quantity: quantity,
  unit: unit,
  left: left,
  place: place,
  addedOn: addedOn ?? Day(2026, 12, 15),
  expiresOn: expiresOn,
);

void main() {
  test('dates in another month say the month; over half a year away, the '
      'year too', () {
    final tue = Day(2026, 12, 15);
    String keeps(Day until, [Day? today]) =>
        keepsText(milk(expiresOn: until), today ?? tue);
    expect(keeps(Day(2026, 12, 22)), 'Keeps until about Tue 22');
    expect(keeps(Day(2027, 1, 7)), 'Keeps until about Thu 7 Jan');

    final newYearsEve = Day(2026, 12, 31);
    expect(keeps(Day(2027, 1, 1), newYearsEve), 'Use by tomorrow');
    expect(keeps(Day(2027, 1, 2), newYearsEve), 'Use by Sat 2 Jan');
    expect(
      keeps(Day(2026, 12, 30), Day(2027, 1, 1)),
      'Past its date: Wed 30 Dec',
    );
    expect(
      keeps(Day(2026, 12, 31), Day(2027, 1, 1)),
      'Past its date: Thu 31 Dec',
    );

    String frozen(Day since) =>
        keepsText(milk(place: PantryPlace.freezer, addedOn: since), tue);
    expect(frozen(tue), 'Frozen since today');
    expect(frozen(Day(2026, 12, 1)), 'Frozen since Tue 1');
    expect(frozen(Day(2026, 9, 19)), 'Frozen since Sat 19 Sep');
    expect(frozen(Day(2026, 1, 20)), 'Frozen since Tue 20 Jan 2026');
  });

  test('the snack after "How much is left"', () {
    expect(leftChangedText(milk(quantity: 12, left: 0.5)), 'Milk: 6 left');
    expect(
      leftChangedText(milk(quantity: 1, unit: 'gallon', left: 0.5)),
      'Milk: about ½ of 1 gallon left',
    );
    expect(leftChangedText(milk(left: 0.5)), 'Milk: about ½ left');
    expect(leftChangedText(milk()), 'Milk: all of it');
  });
}
