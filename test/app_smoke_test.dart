import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  testWidgets('opens on the Plan tab', (tester) async {
    await pumpApp(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
  });

  testWidgets('every tab opens', (tester) async {
    await pumpApp(tester);
    const tabs = {
      'Library': 'Recipes',
      'Shopping': 'Shopping list',
      'Pantry': 'Pantry',
      'More': 'More',
      'Plan': 'Meal plan',
    };
    for (final MapEntry(key: label, value: title) in tabs.entries) {
      await tester.tap(navTab(label));
      await tester.pumpAndSettle();
      expect(visibleTitle(title), findsOneWidget, reason: 'tab $label');
    }
  });

  // Android 16 only sends back presses to Flutter while Flutter says it
  // handles them. handlePopRoute() skips that step, so this test checks
  // what the app reports to Android (L-014).
  testWidgets('tells Android it handles back on every tab but Plan', (
    tester,
  ) async {
    final reported = recordBackHandling(tester);
    await pumpApp(tester);

    for (final label in ['Shopping', 'Library', 'Pantry', 'More']) {
      await tester.tap(navTab(label));
      await tester.pumpAndSettle();
      expect(reported, isNotEmpty);
      expect(reported.last, isTrue, reason: 'on $label');
    }

    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    expect(reported.last, isFalse, reason: 'back on Plan should exit');
  });

  testWidgets('back on another tab returns to Plan (D-017)', (tester) async {
    await pumpApp(tester);
    await tester.tap(navTab('Shopping'));
    await tester.pumpAndSettle();
    expect(visibleTitle('Shopping list'), findsOneWidget);

    await pressBack(tester);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}
