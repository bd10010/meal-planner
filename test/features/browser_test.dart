import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/import/browser_page.dart';

import '../data/recipe_importer_test.dart' show recipePage;
import '../helpers.dart';
import 'import_test.dart'
    show
        chiliLink,
        fakeClipboard,
        fakeShares,
        fakeWeb,
        fieldText,
        importThroughPlusSheet,
        photoFiles,
        sendShareWaiting;

/// The in-app browser's page without a WebView: [pages] maps addresses to
/// their HTML, and [progress] is how far loading has got.
class FakeBrowserPage implements BrowserPage {
  FakeBrowserPage(this.events, this.pages);

  final BrowserEvents events;
  final Map<String, String> pages;
  final history = <Uri>[];
  int progress = 100;

  @override
  Widget get view => Center(child: Text('Showing ${history.lastOrNull}'));

  /// Also what following a link on the page does.
  @override
  Future<void> open(Uri url) async {
    await Future<void>.value();
    history.add(url);
    events.onAddress(url);
    events.onProgress(progress);
  }

  @override
  Future<String> html() async =>
      pages['${history.last}'] ?? '<html><body>Hello</body></html>';

  @override
  Future<Uri?> address() async => history.lastOrNull;

  @override
  Future<bool> back() async {
    if (history.length < 2) return false;
    history.removeLast();
    events.onAddress(history.last);
    return true;
  }
}

/// The browser's fake page, once it's open.
FakeBrowserPage? page;

Override fakeBrowser(Map<String, String> pages) => browserPageProvider
    .overrideWithValue((events) => page = FakeBrowserPage(events, pages));

const listLink = 'https://site.example/chili-recipes';

Future<void> openThePage(WidgetTester tester) async {
  await tester.tap(find.text('Open the page'));
  await tester.pumpAndSettle();
  expect(find.text('Get recipe'), findsOneWidget);
}

void main() {
  setUp(() => page = null);

  test("javaScriptString undoes Android's JSON quoting", () {
    expect(
      javaScriptString('"<p class=\\"a\\">½</p>\\n"'),
      '<p class="a">½</p>\n',
    );
    expect(javaScriptString('<html></html>'), '<html></html>');
    expect(javaScriptString('"unfinished'), '"unfinished');
    expect(javaScriptString(42), '42');
  });

  test('only web pages open in the in-app browser', () {
    expect(isWebAddress('https://www.foodnetwork.com/recipes/a'), isTrue);
    expect(isWebAddress('http://site.example/'), isTrue);
    expect(isWebAddress('intent://open#Intent;scheme=app;end'), isFalse);
    expect(isWebAddress('market://details?id=x'), isFalse);
    expect(isWebAddress('mailto:a@b.example'), isFalse);
  });

  test('samePage ignores query, fragment, www and a trailing slash', () {
    final a = Uri.parse('https://www.site.example/recipes/chili/');
    expect(
      samePage(a, Uri.parse('https://site.example/recipes/chili')),
      isTrue,
    );
    expect(
      samePage(a, Uri.parse('https://site.example/recipes/chili?x=1#c')),
      isTrue,
    );
    expect(
      samePage(a, Uri.parse('https://site.example/recipes/chili-2')),
      isFalse,
    );
    expect(
      samePage(a, Uri.parse('https://other.example/recipes/chili')),
      isFalse,
    );
  });

  testWidgets('a site that refuses apps: "Open the page", then "Get recipe" '
      'fills in the editor; Save keeps it with its photo', (tester) async {
    fakeClipboard(tester, chiliLink);
    final db = await pumpApp(
      tester,
      overrides: [
        httpClientProvider.overrideWithValue(fakeWeb(status: 403)),
        fakeBrowser({chiliLink: recipePage()}),
      ],
    );
    await importThroughPlusSheet(tester);
    expect(
      find.textContaining('Open the page here instead, then tap Get recipe'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Type it in instead'), findsOneWidget);

    await openThePage(tester);
    expect(page!.history, [Uri.parse(chiliLink)]);
    expect(find.text('site.example'), findsOneWidget);
    expect(photoFiles(tester), isEmpty);

    await tester.tap(find.text('Get recipe'));
    await tester.pumpAndSettle();
    expect(find.text('New recipe'), findsOneWidget);
    expect(
      find.text('From site.example. Check it over, then Save.'),
      findsOneWidget,
    );
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Weeknight Chili');
    expect(photoFiles(tester), hasLength(1));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Simmer 30 minutes.'));
    final saved = await db.select(db.recipes).getSingle();
    expect(saved.sourceType, RecipeSource.url);
    expect(saved.sourceUrl, chiliLink);
    expect(saved.coverPhoto, isNotNull);

    // Back from the new recipe goes to the library, not the browser.
    await pressBack(tester);
    expect(visibleTitle('Recipes'), findsOneWidget);
  });

  testWidgets('"Get recipe" says when the page is loading or has no recipe; '
      'a followed link is what gets read; back goes back in the page, '
      'then closes', (tester) async {
    final reported = recordBackHandling(tester);
    final share = fakeShares(tester);
    await pumpApp(
      tester,
      overrides: [
        httpClientProvider.overrideWithValue(fakeWeb(status: 403)),
        fakeBrowser({chiliLink: recipePage(name: 'Smoky Chili')}),
      ],
    );
    share(listLink);
    await sendShareWaiting(tester);
    await tester.tap(find.text('Open the page'));
    await tester.pump();
    page!.events.onProgress(40);
    await tester.pumpAndSettle();
    expect(reported.last, isTrue);

    // Still loading, with nothing to read yet.
    await tester.tap(find.text('Get recipe'));
    await tester.pumpAndSettle();
    expect(find.textContaining('The page is still loading'), findsOneWidget);

    // Loaded, but it's a list of recipes.
    page!.events.onProgress(100);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get recipe'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No recipe on this page'), findsOneWidget);

    // The owner taps through to the recipe, then changes their mind.
    await page!.open(Uri.parse(chiliLink));
    await tester.pumpAndSettle();
    expect(find.text('Showing $chiliLink'), findsOneWidget);
    await pressBack(tester);
    expect(find.text('Showing $listLink'), findsOneWidget);
    expect(find.text('Get recipe'), findsOneWidget);

    // Forward again, and this time take it.
    await page!.open(Uri.parse(chiliLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get recipe'));
    await tester.pumpAndSettle();
    expect(fieldText(tester, fieldLabelled('Recipe name')), 'Smoky Chili');
    await scrollTo(tester, fieldLabelled('Source link'));
    expect(fieldText(tester, fieldLabelled('Source link')), chiliLink);

    // Discarding leaves the import altogether.
    await pressBack(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Get recipe'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
    expect(photoFiles(tester), isEmpty);
  });

  testWidgets('back on the first page closes the browser, even after the '
      'page added history of its own; ✕ closes at once', (tester) async {
    final share = fakeShares(tester);
    await pumpApp(
      tester,
      overrides: [
        httpClientProvider.overrideWithValue(fakeWeb(status: 403)),
        fakeBrowser({}),
      ],
    );
    share(listLink);
    await sendShareWaiting(tester);
    await openThePage(tester);
    await pressBack(tester);
    expect(find.text('Get recipe'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);

    // The first page adds a history entry of its own: back still leaves.
    share(listLink);
    await sendShareWaiting(tester);
    await openThePage(tester);
    await page!.open(Uri.parse('$listLink?sort=new#top'));
    await tester.pumpAndSettle();
    await pressBack(tester);
    expect(find.text('Get recipe'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);

    share(listLink);
    await sendShareWaiting(tester);
    await openThePage(tester);
    await page!.open(Uri.parse(chiliLink));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Get recipe'), findsNothing);
    expect(visibleTitle('Meal plan'), findsOneWidget);
  });

  testWidgets('a missing page offers no browser', (tester) async {
    final share = fakeShares(tester);
    await pumpApp(
      tester,
      overrides: [httpClientProvider.overrideWithValue(fakeWeb(status: 404))],
    );
    share(chiliLink);
    await sendShareWaiting(tester);
    expect(find.textContaining("doesn't exist"), findsOneWidget);
    expect(find.text('Open the page'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
}
