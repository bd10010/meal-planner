import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

import '../helpers.dart';
import 'editor_test.dart' show openEditor;

/// The Library's Meal filter sheet (the chip row scrolls sideways, L-025).
Future<void> openMealSheet(WidgetTester tester) async {
  final chip = find.widgetWithText(FilterChip, 'Meal', skipOffstage: false);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

/// The text box in [askText]'s dialog (the library has its search box too).
final dialogField = find.descendant(
  of: find.byType(Dialog),
  matching: find.byType(TextField),
);

Future<void> holdTag(WidgetTester tester, String name) async {
  final chip = find.widgetWithText(FilterChip, name, skipOffstage: false);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.longPress(chip);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a tag added in the editor can be deleted there with a long '
      'press, and comes off the recipe (D-031)', (tester) async {
    final db = await pumpApp(tester);
    final date = await TagRepository(db).addTag(TagKind.custom, 'Date night');
    await addRecipe(db, 'Pasta', tagIds: {date.id});
    await openEditor(tester, 'Pasta');

    await scrollTo(
      tester,
      find.text('Press and hold a tag to rename or delete it.'),
    );
    await holdTag(tester, 'Date night');
    expect(
      find.text(
        '1 recipe has this tag. Deleting the tag takes it off that '
        'recipe.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Date night'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Date night'), findsNothing);
    final row = await (db.select(
      db.tags,
    )..where((t) => t.id.equals(date.id))).getSingle();
    expect(row.deletedAt, isNotNull);
  });

  testWidgets('in a filter sheet: rename a tag, refuse a taken name, and a '
      'deleted tag leaves the filter', (tester) async {
    final db = await pumpApp(tester);
    await addRecipe(db, 'Toast');
    await openLibrary(tester);
    await openMealSheet(tester);
    expect(
      find.text('Press and hold a tag to rename or delete it.'),
      findsOneWidget,
    );

    await holdTag(tester, 'Lunch');
    expect(find.text('No recipes have this tag.'), findsOneWidget);
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(dialogField, 'Midday');
    await tester.tap(find.widgetWithText(TextButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Midday'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Lunch'), findsNothing);

    await holdTag(tester, 'Midday');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(dialogField, 'dinner');
    await tester.tap(find.widgetWithText(TextButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(
      find.text('There\'s already a tag called "dinner".'),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Midday'), findsOneWidget);

    // A selected tag that's deleted no longer filters the library.
    await tester.tap(find.widgetWithText(FilterChip, 'Dinner'));
    await tester.pumpAndSettle();
    await holdTag(tester, 'Dinner');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Dinner'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Meal · 1'), findsNothing);
    expect(
      find.widgetWithText(FilterChip, 'Meal', skipOffstage: false),
      findsOneWidget,
    );
  });
}
