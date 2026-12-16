import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/display.dart';

void main() {
  test('kcal to 10, grams to 1, cents to 10 (D-082)', () {
    expect(roundKcal(523.4), 520);
    expect(roundKcal(525), 530);
    expect(roundGrams(31.6), 32);
    expect(roundCents(212), 210);
    expect(roundCents(215), 220);
  });

  test('a little that would round to nothing says so', () {
    expect(kcalNumber(3), '<10');
    expect(kcalText(3), '<10 kcal');
    expect(kcalText(0), '0 kcal');
    expect(kcalText(523), '520 kcal');
    expect(gramsText(0.3), '<1 g');
    expect(gramsText(0), '0 g');
    expect(gramsText(18.2), '18 g');
  });
}
