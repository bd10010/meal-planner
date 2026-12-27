import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/nutrition/nutrition_label.dart';
import 'package:meal_planner/domain/receipts/receipt_ocr.dart';

void main() {
  group('Reading a Nutrition Facts label (D-200)', () {
    test("the owner's can of potatoes, today's label", () {
      final l = readNutritionLabel([
        'Nutrition Facts',
        'about 3.5 servings per container',
        'Serving size 1/2 cup (130g)',
        'Amount per serving',
        'Calories 60',
        '% Daily Value*',
        'Total Fat 0g 0%',
        'Saturated Fat 0g 0%',
        'Trans Fat 0g',
        'Cholesterol 0mg 0%',
        'Sodium 310mg 13%',
        'Total Carbohydrate 13g 5%',
        'Dietary Fiber 2g 7%',
        'Total Sugars 0g',
        'Includes 0g Added Sugars 0%',
        'Protein 2g',
        'Vitamin D 0mcg 0% Calcium 10mg 0%',
        '*The % Daily Value (DV) tells you how much a nutrient in a serving',
        'of food contributes to a daily diet. 2,000 calories a day is used',
        'for general nutrition advice.',
      ]);
      expect(l.serving!.text, '½ cup (130 g)');
      expect(l.servings, 3.5);
      expect((l.kcal, l.protein, l.fat, l.carbs), (60, 2, 0, 13));
      expect(l.missing, isEmpty);
      expect(l.hasPackage, isTrue);
      expect(l.package('can')!.text, '1 can (455 g)');
      expect(l.whole(l.kcal, kcal: true), 210);
      expect(l.whole(l.protein), 7);
      expect(l.whole(l.carbs), 45.5);
    });

    test('old labels: "Calories from Fat", "Og" and the footnote table', () {
      final l = readNutritionLabel([
        'Nutrition Facts',
        'Serving Size 2/3 cup (55g)',
        'Servings Per Container About 8',
        'Amount Per Serving',
        'Calories 230 Calories from Fat 72',
        'Total Fat 8g 12%',
        'Saturated Fat 1g 5%',
        'Trans Fat Og',
        'Total Carbohydrate 37g 12%',
        'Protein 3g',
        'Calories: 2,000 2,500',
        'Total Fat Less than 65g 80g',
        'Total Carbohydrate 300g 375g',
      ]);
      expect(l.serving!.text, '⅔ cup (55 g)');
      expect(l.servings, 8);
      expect((l.kcal, l.protein, l.fat, l.carbs), (230, 3, 8, 37));
    });

    test('"Calories" in big type with its number on a row of its own', () {
      final l = readNutritionLabel([
        'Serving size',
        '1 cup (240mL)',
        'Calories',
        '110',
        'Total Fat Og',
        'Total Carb. 26g',
        'Protein less than 1g',
      ]);
      expect(l.serving!.text, '1 cup');
      expect((l.kcal, l.protein, l.fat, l.carbs), (110, 0.5, 0, 26));
      expect(l.servings, isNull);
      expect(l.hasPackage, isFalse);
    });

    test("a small can's label, all in a few rows", () {
      final l = readNutritionLabel([
        'Nutrition Facts Servings: about 2, Serv. size: 1/2 cup (125g),',
        'Amount per serving: Calories 90, Total Fat 1g (1% DV), Sat. Fat 0g',
        '(0% DV), Sodium 400mg (17% DV), Total Carb. 17g (6% DV), Fiber 3g',
        '(11% DV), Total Sugars 1g (Incl. 0g Added Sugars, 0% DV), Protein 4g',
      ]);
      expect(l.serving!.text, '½ cup (125 g)');
      expect(l.servings, 2);
      expect((l.kcal, l.protein, l.fat, l.carbs), (90, 4, 1, 17));
    });

    test('a label with a column per serving and per container', () {
      final l = readNutritionLabel([
        '2 servings per container',
        'Serving size 1 cup (240g)',
        'Per serving Per container',
        'Calories 220 440',
        'Total Fat 5g 6% 10g 13%',
        'Total Carbohydrate 35g 13% 70g 25%',
        'Protein 9g 18g',
      ]);
      expect((l.kcal, l.protein, l.fat, l.carbs), (220, 9, 5, 35));
      expect(l.servings, 2);
      expect(l.package('package')!.text, '1 package (480 g)');
    });

    test('"2g" read as "29" is put right when the calories say so', () {
      final l = readNutritionLabel([
        'Calories 60',
        'Total Fat 0g',
        'Total Carbohydrate 13g',
        'Protein 29',
      ]);
      expect(l.protein, 2);
      // A real 29 g stays: the calories agree with it.
      final real = readNutritionLabel([
        'Calories 170',
        'Total Fat 1g',
        'Total Carbohydrate 9g',
        'Protein 29',
      ]);
      expect(real.protein, 29);
    });

    test('a single-serving package has no "whole package"', () {
      final l = readNutritionLabel([
        '1 serving per container',
        'Serving size 1 bar (40g)',
        'Calories 190',
      ]);
      expect(l.servings, 1);
      expect(l.hasPackage, isFalse);
      expect(l.missing, ['protein', 'fat', 'carbs']);
    });

    test('a photo of something else reads as nothing', () {
      final l = readNutritionLabel(['WALMART', 'BANANAS 0.62', 'TOTAL 14.82']);
      expect(l.isEmpty, isTrue);
    });

    test('rows are put back together from where the text was', () {
      OcrLine at(String text, double left, double top) => OcrLine(
        text,
        left: left,
        top: top,
        right: left + 200,
        bottom: top + 30,
      );
      final l = readNutritionLabelPage(
        OcrPage([
          at('Calories', 0, 100),
          at('Total Fat 0g', 0, 140),
          at('Protein 2g', 0, 180),
          at('Total Carbohydrate 13g', 0, 220),
          // The big number, read after the rest, at the calories' height.
          at('60', 600, 102),
        ]),
      );
      expect((l.kcal, l.protein, l.fat, l.carbs), (60, 2, 0, 13));
    });
  });

  test("ML Kit's own reading of a label photo (the emulator, 2026-12-21): "
      '"Og" for 0g, and the big "60" a line apart from "Calories"', () {
    final json =
        jsonDecode(
              File(
                'test/fixtures/labels/potatoes_mlkit.json',
              ).readAsStringSync(),
            )
            as List;
    final page = OcrPage.fromJson((json.single as Map).cast<String, Object?>());
    final l = readNutritionLabelPage(page);
    expect(l.serving!.text, '½ cup (130 g)');
    expect(l.servings, 3.5);
    expect((l.kcal, l.protein, l.fat, l.carbs), (60, 2, 0, 13));
  });

  test('the package word comes from the name', () {
    expect(packageWord('Canned potatoes'), 'can');
    expect(packageWord('Tin of tomatoes'), 'can');
    expect(packageWord('Salsa jar'), 'jar');
    expect(packageWord('Frozen peas'), 'package');
    expect(packageWord(''), 'package');
  });
}
