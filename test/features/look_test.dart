import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/looks.dart';
import 'package:meal_planner/data/providers.dart';

import '../helpers.dart';

/// How far apart two colors are, 1 to 21 (WCAG): 4.5 is easy to read.
double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
}

ThemeData shown(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).last));

void main() {
  for (final look in AppLook.values) {
    for (final brightness in Brightness.values) {
      test('${look.name}, ${brightness.name}: everything can be read', () {
        final c = schemeFor(look, brightness);
        void readable(String what, Color text, Color on, [double min = 4.5]) =>
            expect(contrast(text, on), greaterThanOrEqualTo(min), reason: what);

        readable('primary', c.onPrimary, c.primary);
        readable('secondary', c.onSecondary, c.secondary);
        readable('tertiary', c.onTertiary, c.tertiary);
        readable(
          'primaryContainer',
          c.onPrimaryContainer,
          c.primaryContainer,
          7,
        );
        readable(
          'secondaryContainer',
          c.onSecondaryContainer,
          c.secondaryContainer,
        );
        readable(
          'tertiaryContainer',
          c.onTertiaryContainer,
          c.tertiaryContainer,
        );
        readable('error', c.onError, c.error);
        for (final (name, back) in [
          ('page', c.surface),
          ('lowest', c.surfaceContainerLowest),
          ('container', c.surfaceContainer),
          ('high', c.surfaceContainerHigh),
          ('highest', c.surfaceContainerHighest),
        ]) {
          readable('text on $name', c.onSurface, back, 7);
          readable('grey text on $name', c.onSurfaceVariant, back);
          readable('links on $name', c.primary, back);
          readable('second color on $name', c.tertiary, back);
          readable('errors on $name', c.error, back);
        }
        // Today's block (D-061): its heading and its small grey labels.
        readable('today', c.onSurface, c.primaryContainer, 7);
        readable('today, primary', c.primary, c.primaryContainer);
        // A text box's line.
        readable('line', c.outline, c.surface, 3);
      });
    }
  }

  test('the original look is the theme from before, wallpaper and all', () {
    for (final wallpaper in [null, const Color(0xFF7B4FA3)]) {
      for (final brightness in Brightness.values) {
        expect(
          themeFor(AppLook.original, brightness, wallpaper: wallpaper),
          ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: wallpaper ?? const Color(0xFF3B7A57),
              brightness: brightness,
            ),
            appBarTheme: const AppBarTheme(centerTitle: false),
            snackBarTheme: const SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
            ),
          ),
        );
      }
    }
  });

  test('titles, tabs and buttons keep Material\'s sizes', () {
    final t = themeFor(AppLook.standard, Brightness.light);
    expect(t.appBarTheme.titleTextStyle!.fontSize, 22);
    expect(t.dialogTheme.titleTextStyle!.fontSize, 22);
    expect(t.tabBarTheme.labelStyle!.fontSize, 14);
    expect(t.filledButtonTheme.style!.textStyle!.resolve({})!.fontSize, 14);
    expect(t.navigationBarTheme.labelTextStyle!.resolve({})!.fontSize, 12);
  });

  test('a saved name nobody knows gives the standard look', () {
    expect(AppLook.of(null), AppLook.standard);
    expect(AppLook.of('mustard'), AppLook.standard);
    expect(AppLook.of('blueberry'), AppLook.blueberry);
  });

  testWidgets('More → Theme: a tap changes the app, and Original undoes it', (
    tester,
  ) async {
    final db = await pumpApp(tester);
    final standard = schemeFor(AppLook.standard, Brightness.light);
    expect(shown(tester).colorScheme.primary, standard.primary);

    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    // Below the fold since More got Meal formulas (D-415).
    await scrollTo(tester, find.text('Theme'));
    expect(find.text('Matcha'), findsOneWidget);
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    for (final look in AppLook.values) {
      expect(find.text(look.label).hitTestable(), findsOneWidget);
    }

    await tester.tap(find.text('Raspberry'));
    await tester.pumpAndSettle();
    final raspberry = schemeFor(AppLook.raspberry, Brightness.light);
    expect(shown(tester).colorScheme.primary, raspberry.primary);
    expect(await SettingsRepository(db).look(), 'raspberry');

    await tester.tap(find.text('Original'));
    await tester.pumpAndSettle();
    final original = themeFor(AppLook.original, Brightness.light);
    expect(shown(tester).colorScheme, original.colorScheme);
    expect(shown(tester).cardTheme, original.cardTheme);
    expect(
      shown(tester).textTheme.titleLarge?.fontFamily,
      original.textTheme.titleLarge?.fontFamily,
    );

    // Through all of them and back, light and dark, without a hitch: the
    // looks' text styles have to blend into each other (L-431).
    for (final look in [...AppLook.values, ...AppLook.values.reversed]) {
      await tester.tap(find.text(look.label));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: look.name);
    }
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpAndSettle();
    expect(
      shown(tester).colorScheme.primary,
      schemeFor(AppLook.matcha, Brightness.dark).primary,
    );
    await tester.tap(find.text('Original'));
    await tester.pumpAndSettle();
    expect(shown(tester).colorScheme.brightness, Brightness.dark);

    // Back out: More says which one it is.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Original'), findsOneWidget);
  });

  testWidgets('the app opens in the look picked last time', (tester) async {
    final db = testDatabase();
    await SettingsRepository(db).setLook(AppLook.blueberry.name);
    await pumpApp(tester, db: db);
    expect(
      shown(tester).colorScheme.primary,
      schemeFor(AppLook.blueberry, Brightness.light).primary,
    );
  });

  testWidgets('a search box has no line around it in the new look', (
    tester,
  ) async {
    final db = testDatabase();
    await addRecipe(db, 'Chili');
    await pumpApp(tester, db: db);
    await openLibrary(tester);
    await tester.tap(find.text('My recipes'));
    await tester.pumpAndSettle();
    final box = tester.widget<TextField>(find.byType(TextField).first);
    expect(box.decoration!.enabledBorder!.borderSide, BorderSide.none);
    expect(box.decoration!.focusedBorder!.borderSide, BorderSide.none);
  });
}
