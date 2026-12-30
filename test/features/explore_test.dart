import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/repositories/recipe_repository.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/library/social_parts.dart';

import '../helpers.dart';
import '../social_app.dart';
import '../sync_phone.dart';

/// Library → Explore, comments, and the bell (5e, D-310, D-311), through
/// the real app.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// Jo's Soup is quick and cheap, Jo's Roast slow and dear; Ben's Chili
  /// and Tacos have no time, and nothing to work a cost out from.
  Future<void> joCooks(Phone ben, Phone jo) async {
    await jo.recipes.saveRecipe(
      const RecipeDraft(
        title: 'Soup',
        totalMinutes: 15,
        costPerServingCents: 150,
      ),
    );
    await jo.recipes.saveRecipe(
      const RecipeDraft(
        title: 'Roast',
        totalMinutes: 120,
        costPerServingCents: 600,
      ),
    );
    await jo.sync.syncNow();
  }

  /// The tiles on screen, by the place of their names.
  List<String> tiles(WidgetTester tester) {
    final at = {
      for (final t in ['Chili', 'Tacos', 'Soup', 'Roast'])
        for (final e in find.text(t).evaluate())
          t: tester.getTopLeft(find.byWidget(e.widget)),
    };
    return at.keys.toList()..sort((a, b) {
      final row = at[a]!.dy.compareTo(at[b]!.dy);
      return row != 0 ? row : at[a]!.dx.compareTo(at[b]!.dx);
    });
  }

  Future<void> pick(WidgetTester tester, String chip, String choice) async {
    await tester.ensureVisible(find.text(chip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(chip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(choice));
    await tester.pumpAndSettle();
  }

  Future<void> resume(WidgetTester tester) async {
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
    await settle(tester);
  }

  Finder libraryNumber(String n) =>
      find.descendant(of: find.byType(NavigationBar), matching: find.text(n));

  testWidgets('sorting and the cost filter; both are still there after '
      'another tab', (tester) async {
    await SocialApp.pump(tester, before: joCooks);
    await libraryTab(tester, 'Explore');
    expect(find.byTooltip('Add a recipe'), findsNothing);
    expect(tiles(tester), hasLength(4));
    expect(find.text(r'15 min · $1.50'), findsOneWidget);

    await pick(tester, 'Sort', 'Cheapest');
    expect(tiles(tester).take(2), ['Soup', 'Roast']);
    await pick(tester, 'Cheapest', 'Newest');
    expect(tiles(tester).first, 'Roast');

    await pick(tester, 'Cost', r'Up to $2');
    expect(tiles(tester), ['Soup']);
    expect(find.text('1 recipe'), findsOneWidget);

    await tester.tap(navTab('Plan'));
    await tester.pumpAndSettle();
    await tester.tap(navTab('Recipes'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tiles(tester), ['Soup']);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(tiles(tester), hasLength(4));
    // Clearing the filters keeps the sorting.
    expect(tiles(tester).first, 'Roast');
  });

  testWidgets('a cost of your own, typed in; nothing that cheap', (
    tester,
  ) async {
    await SocialApp.pump(tester, before: joCooks);
    await libraryTab(tester, 'Explore');
    await pick(tester, 'Cost', 'Custom…');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, r'$1.25');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.text(r'Up to $1.25'), findsOneWidget);
    expect(find.text('No recipes match'), findsOneWidget);
  });

  testWidgets('signed out, Explore says what it is', (tester) async {
    await SocialApp.pump(tester, signedIn: false);
    await libraryTab(tester, 'Explore');
    expect(find.text("Explore everyone's recipes"), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.byTooltip("What's new"), findsNothing);
  });

  testWidgets('a comment from the recipe page: sent, counted on the page and '
      'the tile, deleted, and brought back', (tester) async {
    final app = await SocialApp.pump(tester);
    await libraryTab(tester, 'Explore');
    await tester.tap(find.text('Chili'));
    await settle(tester);
    // Opening it was a view.
    expect(find.text('1 view'), findsOneWidget);
    await tester.tap(find.text('Comment'));
    await settle(tester);
    expect(find.textContaining('No comments yet'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.enterText(fieldWithHint('Write a comment'), ' so good ');
    await tester.pump();
    await tester.tap(find.byTooltip('Send comment'));
    await settle(tester);
    expect(app.server.comments.values.single['body'], 'so good');
    expect(find.text('so good').hitTestable(), findsOneWidget);
    expect(find.text('You'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete comment'));
    await settle(tester);
    expect(find.text('Comment deleted'), findsOneWidget);
    expect(app.server.comments.values.single['deleted_at'], isNotNull);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(app.server.comments.values.single['deleted_at'], isNull);

    await pressBack(tester);
    await settle(tester);
    expect(find.text('1 comment'), findsOneWidget);
    await pressBack(tester);
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('1 comment')), findsOneWidget);
  });

  testWidgets('every tile says its views, likes and comments, also at 0; '
      'opening one counts at once', (tester) async {
    await SocialApp.pump(tester, before: joCooks);
    Finder counts(String text) => find.bySemanticsLabel(RegExp('$text\$'));
    // Home's small tiles, in a sideways row.
    await homeDownTo(tester, find.text('For you'));
    expect(counts('0 views, 0 likes, 0 comments'), findsWidgets);
    await libraryTab(tester, 'Explore');
    expect(counts('0 views, 0 likes, 0 comments'), findsNWidgets(4));

    await tester.ensureVisible(find.text('Chili'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chili'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Like')));
    await settle(tester);
    await pressBack(tester);
    await settle(tester);
    expect(counts('1 view, 1 like, 0 comments'), findsOneWidget);
    expect(counts('0 views, 0 likes, 0 comments'), findsNWidgets(3));
  });

  testWidgets(
    'My recipes: the same under your own recipes, asked again when the '
    'tab opens; Only me says so',
    (tester) async {
      final app = await SocialApp.pump(tester);
      Finder counts(String text) => find.bySemanticsLabel(RegExp('$text\$'));
      await libraryTab(tester, 'My recipes');
      expect(counts('0 views, 0 likes, 0 comments'), findsOneWidget);

      // Ben looks at it and likes it.
      final id = (await app.db.select(app.db.recipes).get())
          .singleWhere((r) => r.title == 'Pancakes')
          .id;
      await app.ben.social.open(id);
      await app.ben.social.like(id, on: true);
      await libraryTab(tester, 'Explore');
      await libraryTab(tester, 'My recipes');
      expect(counts('1 view, 1 like, 0 comments'), findsOneWidget);

      // Offline it keeps what it had.
      app.server.offline = true;
      await libraryTab(tester, 'Explore');
      await libraryTab(tester, 'My recipes');
      expect(counts('1 view, 1 like, 0 comments'), findsOneWidget);

      await RecipeRepository(
        app.db,
      ).setVisibility([id], RecipeVisibility.private);
      await settle(tester);
      expect(find.text('Only me'), findsOneWidget);
      expect(find.byType(SocialCounts), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('signed out, My recipes has no such line', (tester) async {
    await SocialApp.pump(tester, signedIn: false);
    await libraryTab(tester, 'My recipes');
    expect(find.text('Pancakes'), findsOneWidget);
    expect(find.byType(MyTileCounts), findsNothing);
  });

  testWidgets('the search box is as far down on My recipes as on Explore', (
    tester,
  ) async {
    await SocialApp.pump(tester);
    await libraryTab(tester, 'Explore');
    final explore = tester.getRect(find.byType(TextField));
    await libraryTab(tester, 'My recipes');
    expect(tester.getRect(find.byType(TextField)), explore);
  });

  testWidgets('big numbers and big text stay whole on a tile', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: SizedBox(
            width: 144,
            child: SocialCounts(views: 12400, likes: 1240, comments: 999),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final box = tester.getRect(find.byType(SocialCounts));
    for (final n in ['12k', '1.2k', '999']) {
      final at = tester.getRect(find.text(n));
      expect(at.right, lessThanOrEqualTo(box.right + 0.01), reason: n);
    }
  });

  testWidgets('offline, a comment stays in the box and says why; sent again '
      "it's there once", (tester) async {
    final app = await SocialApp.pump(tester);
    await libraryTab(tester, 'Explore');
    await tester.tap(find.text('Chili'));
    await settle(tester);
    await tester.tap(find.text('Comment'));
    await settle(tester);
    app.server.offline = true;
    await tester.enterText(fieldWithHint('Write a comment'), 'more salt');
    await tester.pump();
    await tester.tap(find.byTooltip('Send comment'));
    await settle(tester);
    expect(find.text("You're offline."), findsOneWidget);
    expect(find.widgetWithText(TextField, 'more salt'), findsOneWidget);
    app.server.offline = false;
    await tester.tap(find.byTooltip('Send comment'));
    await settle(tester);
    expect(find.text("You're offline."), findsNothing);
    expect(app.server.comments, hasLength(1));
  });

  testWidgets("likes on a recipe's page: friends by name, others counted", (
    tester,
  ) async {
    await SocialApp.pump(
      tester,
      before: (ben, jo) async {
        await joCooks(ben, jo);
        await befriendSam(ben.server, ben);
        final soup = ben.server
            .rows('recipes')
            .firstWhere((r) => r['title'] == 'Soup')['id']!;
        await ben.social.like(soup as String, on: true);
      },
    );
    await libraryTab(tester, 'Explore');
    await tester.tap(find.text('Soup'));
    await settle(tester);
    expect(find.text('Ben'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Like')));
    await settle(tester);
    expect(find.text('You and Ben'), findsOneWidget);
  });

  testWidgets('the bell: a comment on your recipe shows on Library, opens '
      'its comments, and the number goes', (tester) async {
    final app = await SocialApp.pump(tester);
    expect(libraryNumber('1'), findsNothing);
    final pancakes =
        app.server
                .rows('recipes')
                .firstWhere((r) => r['title'] == 'Pancakes')['id']!
            as String;
    await tester.runAsync(
      () => app.ben.social.addComment(
        (id: pancakes, isPost: false),
        'fluffy!',
        id: 'c-1',
      ),
    );
    await tester.tap(navTab('Plan'));
    await resume(tester);
    expect(libraryNumber('1'), findsOneWidget);

    await tester.tap(navTab('Recipes'));
    await settle(tester);
    await tester.tap(find.byTooltip("What's new, 1"));
    await settle(tester);
    expect(
      richText('Ben Ito commented on your Pancakes').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(richText('Ben Ito commented on your Pancakes'));
    await settle(tester);
    expect(find.text('fluffy!').hitTestable(), findsOneWidget);
    // On your own recipe you may delete anyone's.
    expect(find.byTooltip('Delete comment'), findsOneWidget);
    await tester.tap(find.text('Open recipe'));
    await settle(tester);
    expect(find.text('1 comment'), findsOneWidget);

    await pressBack(tester);
    await pressBack(tester);
    await settle(tester);
    expect(libraryNumber('1'), findsNothing);
    expect(find.byTooltip("What's new"), findsOneWidget);
  });

  testWidgets('My notes stay on the phone', (tester) async {
    final app = await SocialApp.pump(tester);
    await libraryTab(tester, 'My recipes');
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    await scrollTo(tester, find.text('My notes'));
    expect(find.text('Only you see these'), findsOneWidget);
    await scrollTo(tester, fieldWithHint('Add a note'));
    await tester.enterText(fieldWithHint('Add a note'), 'less salt');
    await tester.tap(find.byTooltip('Add note'));
    await settle(tester);
    expect(find.text('less salt'), findsOneWidget);
    expect(app.server.comments, isEmpty);
    expect('${app.server.rows('recipes')}', isNot(contains('less salt')));
  });

  testWidgets('signing out and in again with the Library open behind (L-320)', (
    tester,
  ) async {
    await SocialApp.pump(tester, friends: true);
    await libraryTab(tester, 'Explore');
    await libraryTab(tester, 'Friends');

    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    await tester.tap(find.text('Continue with Google'));
    await settle(tester);
    expect(tester.takeException(), isNull);

    await pressBack(tester);
    await openLibrary(tester);
    await settle(tester);
    expect(find.text('Ben Ito'), findsOneWidget);
    await libraryTab(tester, 'Explore');
    expect(tiles(tester), unorderedEquals(['Chili', 'Tacos']));
  });

  testWidgets('with big text: four tabs, tiles and the comments fit', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await SocialApp.pump(tester, before: joCooks);
    for (final t in ['Explore', 'My recipes', 'Friends', 'Home', 'Explore']) {
      await libraryTab(tester, t);
      final e = tester.takeException();
      expect(e is FlutterError ? '$t: ${e.toStringDeep()}' : e, isNull);
    }
    // Your own: someone else's has a button too wide for the test's font.
    await libraryTab(tester, 'My recipes');
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Comment'));
    await settle(tester);
    expect(find.textContaining('No comments yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
