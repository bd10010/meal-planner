// Timers on screen (1f, D-070, D-071): the Timers screen and its cards, the
// timer bar, the chips on a recipe's steps, the recipe page's Timer button,
// cook mode, asking for notifications, and the ways a notification reaches
// the app (a tap, a button, coming back to the app).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/data/timers/timer_repository.dart';
import 'package:meal_planner/domain/timers/cook_timer.dart';
import 'package:meal_planner/features/timers/timer_providers.dart';
import 'package:meal_planner/features/timers/timer_widgets.dart';
import 'package:meal_planner/features/timers/timers_screen.dart';
import 'package:meal_planner/services/timer_alerts.dart';

import '../helpers.dart';

/// The app's clock. Each test starts at 18:00 and moves it with [wait].
late DateTime now;
final clock = clockProvider.overrideWithValue(() => now);

/// Moves the clock on, then gives the countdowns time to catch up
/// (`TimerTicker` looks at the clock every 250 ms).
Future<void> wait(WidgetTester tester, Duration d) async {
  now = now.add(d);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Notifications as the tests want them, recording what the app asks.
class FakeAlerts extends NoTimerAlerts {
  FakeAlerts({this.on = false, this.allow = false});

  /// Whether Android lets the app notify.
  bool on;

  /// The answer to "Allow notifications?".
  final bool allow;

  int asked = 0, settingsOpened = 0, syncs = 0;

  /// What `showing()` reports.
  Set<int>? showingIds;

  @override
  Future<bool> enabled() async => on;

  @override
  Future<bool> requestPermission() async {
    asked++;
    on = allow;
    return allow;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<void> sync(List<CookTimer> timers, DateTime now) async => syncs++;

  @override
  Future<Set<int>?> showing() async => showingIds;
}

/// The app as it starts when a timer's notification was tapped
/// (`main.dart` asks before the app is built).
class OpenedFromTimer extends OpenTimersRequest {
  @override
  int build() => 1;
}

Finder inBar(Finder f) =>
    find.descendant(of: find.byType(TimerBar), matching: f);

Finder onCard(Finder f) => find.descendant(of: find.byType(Card), matching: f);

Finder inChips(String text) =>
    find.descendant(of: find.byType(StepTimerChips), matching: find.text(text));

/// Something filled with [color]: the bar's or a card's background.
Color? colorOf(WidgetTester tester, Finder f) {
  final w = tester.widget(f);
  return w is Card ? w.color : (w as Material).color;
}

ColorScheme schemeOf(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).last)).colorScheme;

/// The bar's own background (its first `Material`).
Finder barMaterial() => find
    .descendant(of: find.byType(TimerBar), matching: find.byType(Material))
    .first;

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

Future<void> openTimersFromMore(WidgetTester tester) async {
  await tester.tap(navTab('More'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Timers'));
  await tester.pumpAndSettle();
}

/// New timer → (a name) → one of the quick lengths.
Future<void> newTimer(
  WidgetTester tester,
  String length, {
  String? name,
}) async {
  await tester.tap(find.widgetWithText(FloatingActionButton, 'New timer'));
  await tester.pumpAndSettle();
  if (name != null) {
    await tester.enterText(fieldLabelled('Name (optional)'), name);
  }
  final chip = find.widgetWithText(ActionChip, length);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

Future<void> openRecipe(WidgetTester tester, String title) async {
  await openLibrary(tester);
  await tester.tap(
    find.descendant(of: find.byType(GridView), matching: find.text(title)),
  );
  await tester.pumpAndSettle();
}

/// Enough ingredients that the recipe page has to scroll.
const longIngredients =
    '1 lb ground beef\n1 onion\n2 cloves garlic\n1 bell pepper\n'
    '1 can kidney beans\n1 can black beans\n1 can crushed tomatoes\n'
    '2 tbsp chili powder\n1 tsp cumin\n1 tsp oregano\n1 tsp salt\n'
    '1 cup beef broth\n1 tbsp olive oil\n1 cup cheddar\n1 lime';

void main() {
  setUp(() => now = DateTime(2026, 12, 16, 18));

  testWidgets('More → Timers → New timer starts a named timer; the bar above '
      'the tabs and More count it; the bar opens Timers', (tester) async {
    await pumpApp(tester, overrides: [clock]);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    expect(find.text('Kitchen timers, several at once'), findsOneWidget);
    expect(inBar(find.byType(InkWell)), findsNothing);

    await tester.tap(find.text('Timers'));
    await tester.pumpAndSettle();
    expect(find.byType(TimersScreen), findsOneWidget);
    expect(find.text('No timers running'), findsOneWidget);

    await newTimer(tester, '10 min', name: 'Rice');
    expect(find.text('Started Rice · 10 min'), findsOneWidget);
    expect(onCard(find.text('Rice')), findsOneWidget);
    expect(onCard(find.text('10:00')), findsOneWidget);
    expect(find.text('No timers running'), findsNothing);

    await pressBack(tester);
    expect(find.byType(TimersScreen), findsNothing);
    expect(find.text('1 timer'), findsOneWidget);
    expect(inBar(find.text('Rice')), findsOneWidget);
    expect(inBar(find.text('10:00')), findsOneWidget);
    expect(inBar(find.text('+1')), findsNothing);
    // Above the tabs, on every tab.
    expect(
      tester.getRect(find.byType(TimerBar)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
    );
    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    expect(inBar(find.text('Rice')), findsOneWidget);

    await tester.tap(inBar(find.text('Rice')));
    await tester.pumpAndSettle();
    expect(find.byType(TimersScreen), findsOneWidget);
  });

  testWidgets("a timer's card: pause, resume, + 1 min, reset, cancel with "
      'Undo', (tester) async {
    await pumpApp(tester, overrides: [clock]);
    await openTimersFromMore(tester);
    await newTimer(tester, '10 min', name: 'Rice');

    await wait(tester, const Duration(minutes: 4));
    expect(onCard(find.text('6:00')), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(onCard(find.text('Paused')), findsOneWidget);
    await wait(tester, const Duration(minutes: 10));
    expect(onCard(find.text('6:00')), findsOneWidget);

    await tester.tap(find.byTooltip('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsNothing);
    await wait(tester, const Duration(minutes: 1));
    expect(onCard(find.text('5:00')), findsOneWidget);

    await tester.tap(find.text('1 min'));
    await tester.pumpAndSettle();
    expect(onCard(find.text('6:00')), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(onCard(find.text('10:00')), findsOneWidget);
    expect(onCard(find.text('Paused')), findsOneWidget);
    expect(find.byTooltip('Resume'), findsOneWidget);
    // Already at its start.
    expect(find.text('Reset'), findsNothing);

    await tester.tap(find.byTooltip('Cancel timer'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelled Rice'), findsOneWidget);
    expect(find.text('No timers running'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(onCard(find.text('Rice')), findsOneWidget);
    expect(onCard(find.text('10:00')), findsOneWidget);
  });

  testWidgets("past its end a timer says Time's up, turns red with Stop on "
      'its card and on the bar; Stop removes it', (tester) async {
    await pumpApp(tester, overrides: [clock]);
    await openTimersFromMore(tester);
    await newTimer(tester, '10 min', name: 'Rice');
    await newTimer(tester, '3 min', name: 'Tea');

    await wait(tester, const Duration(minutes: 3));
    final scheme = schemeOf(tester);
    // Tea rings, on top, red, with Stop instead of ✕; Rice runs on.
    final top = find.byType(Card).first;
    expect(
      find.descendant(of: top, matching: find.text('Tea')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: top, matching: find.text(timesUp)),
      findsOneWidget,
    );
    expect(colorOf(tester, top), scheme.errorContainer);
    expect(
      find.descendant(
        of: top,
        matching: find.widgetWithText(FilledButton, 'Stop'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Cancel timer'), findsOneWidget);
    expect(onCard(find.text('7:00')), findsOneWidget);
    expect(
      colorOf(tester, find.byType(Card).last),
      isNot(scheme.errorContainer),
    );

    // Both ringing. The bar shows the one that ended first.
    await wait(tester, const Duration(minutes: 8));
    await pressBack(tester);
    expect(inBar(find.text('Tea')), findsOneWidget);
    expect(inBar(find.text('+1')), findsOneWidget);
    expect(inBar(find.text(timesUp)), findsOneWidget);
    expect(colorOf(tester, barMaterial()), scheme.errorContainer);
    await tester.tap(inBar(find.widgetWithText(FilledButton, 'Stop')));
    await tester.pumpAndSettle();
    expect(inBar(find.text('Tea')), findsNothing);
    expect(inBar(find.text('Rice')), findsOneWidget);
    expect(inBar(find.text('+1')), findsNothing);

    await tester.tap(inBar(find.text('Rice')));
    await tester.pumpAndSettle();
    await tester.tap(onCard(find.widgetWithText(FilledButton, 'Stop')));
    await tester.pumpAndSettle();
    expect(find.text('No timers running'), findsOneWidget);
    await pressBack(tester);
    expect(inBar(find.byType(InkWell)), findsNothing);
  });

  testWidgets("a step's time on the recipe page starts its timer, which the "
      'chip then shows; the bar sits at the foot of the page', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(
      db,
      'Chili',
      ingredients: longIngredients,
      steps: ['Brown the beef.', 'Simmer 20 to 25 minutes.'],
    );
    await openRecipe(tester, 'Chili');
    final chip = find.byTooltip('Start a 20 min timer');
    await scrollTo(tester, chip);
    expect(find.byType(StepTimerChips), findsNWidgets(2));
    expect(inChips('20 min'), findsOneWidget);
    // No timers, no bar.
    expect(find.byType(TimerBar), findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Started Chili · step 2 · 20 min'), findsOneWidget);
    expect(chip, findsNothing);
    expect(inChips('20:00'), findsOneWidget);
    expect(inBar(find.text('Chili · step 2')), findsOneWidget);
    expect(inBar(find.text('20:00')), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(chip, findsOneWidget);
    expect(find.byType(TimerBar), findsNothing);

    // Again: the chip counts down, and opens the timers.
    await tester.tap(chip);
    await tester.pumpAndSettle();
    await wait(tester, const Duration(minutes: 5));
    expect(inChips('15:00'), findsOneWidget);
    // The message floats above the corner button; it's gone in seconds.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open timers'));
    await tester.pumpAndSettle();
    expect(find.byType(TimersScreen), findsOneWidget);
    expect(onCard(find.text('Chili · step 2')), findsOneWidget);
    expect(onCard(find.text('Simmer 20 to 25 minutes.')), findsOneWidget);
    await pressBack(tester);

    // The page's last line still scrolls above the bar.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(fieldWithHint('Add a note')).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(TimerBar)).top),
    );
  });

  testWidgets("the recipe page's Timer button: a step's time, or a custom "
      'length', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(
      db,
      'Chili',
      steps: ['Brown the beef.', 'Simmer 20 to 25 minutes.'],
    );
    await openRecipe(tester, 'Chili');

    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    expect(find.text('Timer for Chili'), findsOneWidget);
    expect(find.text('From the steps'), findsOneWidget);
    expect(fieldLabelled('Name (optional)'), findsNothing);
    await tester.tap(
      find.descendant(of: find.byType(ListTile), matching: find.text('20 min')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Timer for Chili'), findsNothing);
    expect(find.text('Started Chili · step 2 · 20 min'), findsOneWidget);
    expect(inBar(find.text('Chili · step 2')), findsOneWidget);
    // The step's own chip knows it's running.
    await scrollTo(tester, inChips('20:00'));
    expect(inChips('20:00'), findsOneWidget);

    await scrollTo(tester, find.text('Timer'));
    await tester.tap(find.text('Timer'));
    await tester.pumpAndSettle();
    final custom = find.widgetWithText(ActionChip, 'Custom…');
    await tester.ensureVisible(custom);
    await tester.pumpAndSettle();
    await tester.tap(custom);
    await tester.pumpAndSettle();
    expect(find.text('Timer length'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '2.5',
    );
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Timer length'), findsNothing);
    expect(find.text('Timer for Chili'), findsNothing);
    expect(find.text('Started Chili · 2 min 30 s'), findsOneWidget);
    // The shorter one is on the bar now.
    expect(inBar(find.text('Chili')), findsOneWidget);
    expect(inBar(find.text('2:30')), findsOneWidget);
    expect(inBar(find.text('+1')), findsOneWidget);
  });

  testWidgets('the clock in the corner of a recipe stays while scrolling and '
      'starts a timer (D-385)', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(
      db,
      'Chili',
      steps: ['Brown the beef.', 'Simmer 20 to 25 minutes.'],
    );
    await openRecipe(tester, 'Chili');
    final clockButton = find.byTooltip('New timer');
    Rect button() => tester.getRect(clockButton);
    final atTop = button();
    expect(atTop.right, greaterThan(384 - 24));
    expect(atTop.bottom, greaterThan(832 - 100));

    // At the end of the page it's still there, clear of the note box.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(button(), atTop);
    final note = fieldWithHint('Add a note');
    expect(tester.getRect(note).bottom, lessThanOrEqualTo(button().top));

    // Out of the way while the keyboard is up.
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    expect(clockButton, findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    await tester.tap(clockButton);
    await tester.pumpAndSettle();
    expect(find.text('Timer for Chili'), findsOneWidget);
    await tester.tap(find.widgetWithText(ActionChip, '10 min'));
    await tester.pumpAndSettle();
    expect(find.text('Started Chili · 10 min'), findsOneWidget);
    expect(inBar(find.text('10:00')), findsOneWidget);
    // Above the bar, and the message above it: nothing covers Undo.
    expect(
      button().bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(TimerBar)).top),
    );
    expect(
      tester.getRect(find.text('Undo')).bottom,
      lessThanOrEqualTo(button().top),
    );
  });

  testWidgets("cook mode: a step's time starts a timer, and the bar sits "
      'above Back and Next', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', steps: ['Simmer 20 to 25 minutes.', 'Serve.']);
    await openRecipe(tester, 'Chili');
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cook mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(inBar(find.byType(InkWell)), findsNothing);

    await tester.tap(find.byTooltip('Start a 20 min timer'));
    await tester.pumpAndSettle();
    expect(find.text('Started Chili · step 1 · 20 min'), findsOneWidget);
    expect(inChips('20:00'), findsOneWidget);
    expect(inBar(find.text('Chili · step 1')), findsOneWidget);

    Rect button(String label) => tester.getRect(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
          )
          .first,
    );
    final bar = tester.getRect(find.byType(TimerBar));
    expect(bar.height, greaterThanOrEqualTo(48));
    expect(bar.bottom, lessThanOrEqualTo(button('Back').top));
    expect(bar.bottom, lessThanOrEqualTo(button('Next').top));
    // The snack's Undo floats above them, not over Next (L-073).
    expect(
      tester.getRect(find.byType(SnackBar)).bottom,
      lessThanOrEqualTo(bar.top),
    );

    // It stays while going through the steps (Next taps through the snack's
    // time on screen).
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 2'), findsOneWidget);
    expect(inBar(find.text('Chili · step 1')), findsOneWidget);
  });

  testWidgets('notifications refused: the timer runs anyway; a snack and the '
      "banner say they're off; Turn on opens the settings", (tester) async {
    final alerts = FakeAlerts(allow: false);
    await pumpApp(
      tester,
      overrides: [clock, timerAlertsProvider.overrideWithValue(alerts)],
    );
    await openTimersFromMore(tester);
    const banner = "Notifications are off, so timers can't ring.";
    const snack = "Notifications are off, so timers can't ring";
    expect(find.text(banner), findsOneWidget);

    await newTimer(tester, '1 min');
    expect(alerts.asked, 1);
    expect(onCard(find.text('1 min timer')), findsOneWidget);
    expect(find.text(snack), findsOneWidget);
    await tester.tap(find.widgetWithText(SnackBarAction, 'Turn on'));
    await tester.pumpAndSettle();
    expect(alerts.settingsOpened, 1);

    // The banner's Turn on, once Android has been asked: the settings.
    expect(find.text(snack), findsNothing);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(alerts.settingsOpened, 2);
    expect(find.text(banner), findsOneWidget);

    // Android is asked once per run of the app.
    await newTimer(tester, '3 min');
    expect(alerts.asked, 1);
    expect(find.text(snack), findsOneWidget);
  });

  testWidgets('notifications allowed when asked: no snack, and the '
      'notifications are made at once', (tester) async {
    final alerts = FakeAlerts(allow: true);
    await pumpApp(
      tester,
      overrides: [clock, timerAlertsProvider.overrideWithValue(alerts)],
    );
    await openTimersFromMore(tester);
    final syncs = alerts.syncs;

    await newTimer(tester, '1 min');
    expect(alerts.asked, 1);
    // One for the start, one more once allowed.
    expect(alerts.syncs, syncs + 2);
    expect(find.text('Started 1 min timer · 1 min'), findsOneWidget);
    expect(find.textContaining('Notifications are off'), findsNothing);
  });

  testWidgets("the banner's Turn on asks Android first", (tester) async {
    final alerts = FakeAlerts(allow: true);
    await pumpApp(
      tester,
      overrides: [clock, timerAlertsProvider.overrideWithValue(alerts)],
    );
    await openTimersFromMore(tester);
    final syncs = alerts.syncs;
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(alerts.asked, 1);
    expect(alerts.settingsOpened, 0);
    expect(alerts.syncs, syncs + 1);
    expect(find.textContaining('Notifications are off'), findsNothing);

    await newTimer(tester, '1 min');
    expect(alerts.asked, 1);
    expect(find.text('Started 1 min timer · 1 min'), findsOneWidget);
  });

  testWidgets("a tap on a timer's notification opens Timers over what's "
      'showing, only once', (tester) async {
    final db = await pumpApp(tester, overrides: [clock]);
    await addRecipe(db, 'Chili', steps: ['Simmer 20 minutes.']);
    await openRecipe(tester, 'Chili');
    final requests = containerOf(
      tester,
    ).read(openTimersRequestProvider.notifier);

    requests.request();
    await tester.pumpAndSettle();
    expect(find.byType(TimersScreen), findsOneWidget);
    requests.request();
    await tester.pumpAndSettle();
    expect(find.byType(TimersScreen, skipOffstage: false), findsOneWidget);

    await pressBack(tester);
    expect(find.byType(TimersScreen, skipOffstage: false), findsNothing);
    expect(find.text('Simmer 20 minutes.'), findsOneWidget);
  });

  testWidgets("the app started by a tap on a timer's notification opens on "
      'Timers', (tester) async {
    await pumpApp(
      tester,
      overrides: [
        clock,
        openTimersRequestProvider.overrideWith(OpenedFromTimer.new),
      ],
    );
    expect(find.byType(TimersScreen), findsOneWidget);
    await pressBack(tester);
    expect(find.byType(TimersScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets("a notification's button changes the file; the app shows it "
      'once told to reload', (tester) async {
    await pumpApp(tester, overrides: [clock]);
    await openTimersFromMore(tester);
    await newTimer(tester, '10 min', name: 'Rice');
    final container = containerOf(tester);
    final id = container.read(timersProvider).single.id;
    // What the button's own engine does: its own repository, same file.
    final button = TimerRepository(
      FileTimerStore(container.read(documentsDirProvider)),
      const NoTimerAlerts(),
      now: () => now,
    );

    button.press(TimerButton.plusMinute, id);
    await tester.pump();
    expect(onCard(find.text('10:00')), findsOneWidget);
    container.read(timersProvider.notifier).reload();
    await tester.pumpAndSettle();
    expect(onCard(find.text('11:00')), findsOneWidget);

    button.press(TimerButton.stop, id);
    container.read(timersProvider.notifier).reload();
    await tester.pumpAndSettle();
    expect(find.text('No timers running'), findsOneWidget);
  });

  testWidgets('back in the app, a timer that rang and was dealt with from '
      'its notification is gone', (tester) async {
    final alerts = FakeAlerts(on: true);
    await pumpApp(
      tester,
      overrides: [clock, timerAlertsProvider.overrideWithValue(alerts)],
    );
    await openTimersFromMore(tester);
    await newTimer(tester, '1 min', name: 'Tea');
    await newTimer(tester, '10 min', name: 'Rice');
    final rice = containerOf(
      tester,
    ).read(timersProvider).firstWhere((t) => t.label == 'Rice');

    // Tea rang and was stopped from the shade; Rice's countdown shows.
    await wait(tester, const Duration(minutes: 2));
    expect(onCard(find.text(timesUp)), findsOneWidget);
    alerts.showingIds = {rice.id};
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(onCard(find.text('Tea')), findsNothing);
    expect(onCard(find.text('Rice')), findsOneWidget);
    expect(onCard(find.text('8:00')), findsOneWidget);
  });
}
