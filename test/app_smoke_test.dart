import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/app.dart';

/// Pumps the real app on the owner's phone screen: 1080×2340 px at
/// devicePixelRatio 2.8125 = 384×832 dp (L-012). Wallpaper colors off (L-006).
Future<void> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.8125;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const ProviderScope(child: MealPlannerApp(dynamicColor: false)),
  );
  await tester.pumpAndSettle();
}

Finder navTab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

/// The visible tab's app bar title. Tabs left in the background stay in the
/// tree (IndexedStack) but aren't hit-testable.
Finder visibleTitle(String title) => find
    .descendant(of: find.byType(AppBar), matching: find.text(title))
    .hitTestable();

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
  // handles them. handlePopRoute() below skips that step, so this test checks
  // what the app reports to Android (L-014).
  testWidgets('tells Android it handles back on every tab but Plan', (
    tester,
  ) async {
    final reported = <bool>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          reported.add(call.arguments as bool);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    // The app only reports this once it knows it's running.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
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

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });
}
