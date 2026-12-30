import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/library/friends_view.dart';
import 'package:meal_planner/features/plan/shared/shared_format.dart';

import '../fake_sync_server.dart';
import '../helpers.dart';
import '../social_app.dart';
import '../sync_phone.dart';

/// Library → Home and Friends, people's pages and Who can see it (5d,
/// D-301, D-302), through the real app: the phone is Sam's; Ben and Jo are
/// other phones on the same fake server.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late Phone ben, jo;

  /// Pumps Sam's phone with their own Pancakes; Ben has Chili and Tacos.
  Future<AppDatabase> pumpSam(
    WidgetTester tester, {
    bool signedIn = true,
    bool friends = false,
  }) async {
    final app = await SocialApp.pump(
      tester,
      signedIn: signedIn,
      friends: friends,
    );
    server = app.server;
    ben = app.ben;
    jo = app.jo;
    return app.db;
  }

  const tab = libraryTab;

  testWidgets(
    'signed out, the Library opens on My recipes; Home says what it is '
    'and what signing in shows; then it has recipes',
    (tester) async {
      await pumpSam(tester, signedIn: false);
      expect(find.text('Pancakes'), findsOneWidget);
      expect(server.rows('recipes'), hasLength(2));

      expect(find.byTooltip('Add a recipe'), findsOneWidget);
      await tab(tester, 'Home');
      expect(find.text('See what others cook'), findsOneWidget);
      // Nothing to post with yet.
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.textContaining('everyone who uses the app'), findsOneWidget);
      await tester.tap(find.text('Continue with Google'));
      await settle(tester);
      await homeDownTo(tester, find.text('Chili'));
      // Sam's own recipe went up, for everyone.
      expect(
        server.rows('recipes').map((r) => (r['title'], r['visibility'])),
        contains(('Pancakes', 'public')),
      );
    },
  );

  testWidgets('signed in it opens on Home: a tile saves with one tap, and '
      'the note about being seen goes for good', (tester) async {
    final db = await pumpSam(tester);
    expect(find.text('Suggested for you'), findsWidgets);
    expect(find.text('Pancakes'), findsNothing);
    expect(find.text('Other people can see your recipes too'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Other people can see your recipes too'), findsNothing);

    await tester.tap(find.text('Save').first);
    await settle(tester);
    expect(find.text('Saved to your recipes'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    // Again takes it back, and Undo brings it back (D-400).
    await tester.tap(find.text('Saved'));
    await settle(tester);
    expect(find.text('Removed from your recipes'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.text('Saved'), findsOneWidget);
    await tab(tester, 'My recipes');
    final own = await tester.runAsync(
      () => RecipeRepository(db).watchLibrary(const LibraryFilter()).first,
    );
    expect(own, hasLength(2));
  });

  testWidgets('a tile opens the recipe with a like, and its owner\'s name '
      'opens their page', (tester) async {
    await pumpSam(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await homeDownTo(tester, find.text('Chili'));
    await tester.tap(find.text('Chili'));
    await settle(tester);
    expect(find.text("Ben's recipe"), findsOneWidget);
    expect(find.text('Save to my recipes'), findsOneWidget);
    expect(find.text('Add to plan'), findsNothing);
    // Read only (D-281).
    expect(find.text('Suggested sides', skipOffstage: false), findsNothing);

    await tester.tap(find.bySemanticsLabel(RegExp('^Like')));
    await settle(tester);
    expect(server.likes, hasLength(1));
    expect(
      find.bySemanticsLabel(RegExp('^Take back your like')),
      findsOneWidget,
    );

    await tester.tap(find.text("Ben's recipe"));
    await settle(tester);
    expect(find.text('2 recipes'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1 like')), findsOneWidget);
    await tester.tap(find.text('Add friend'));
    await settle(tester);
    expect(find.text('Cancel request'), findsOneWidget);
    expect(server.friendLinks.single, (
      from: 'p-sam',
      to: 'p-ben',
      accepted: false,
    ));

    // Back on Home, the post has the like too.
    await pressBack(tester);
    await pressBack(tester);
    await homeDownTo(tester, find.text('Chili'));
    expect(find.text('Liked'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
  });

  testWidgets("saved from its page, the button says it's yours", (
    tester,
  ) async {
    await pumpSam(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await homeDownTo(tester, find.text('Chili'));
    await tester.tap(find.text('Chili'));
    await settle(tester);
    expect(find.text('In your recipes'), findsNothing);
    await tester.tap(find.text('Save to my recipes'));
    await settle(tester);
    expect(find.text('In your recipes'), findsOneWidget);
    expect(find.text('Save to my recipes'), findsNothing);

    // Again takes it back (D-400).
    await tester.tap(find.text('In your recipes'));
    await settle(tester);
    expect(find.text('Removed from your recipes'), findsOneWidget);
    expect(find.text('Save to my recipes'), findsOneWidget);
  });

  /// The bookmarks on the tiles.
  Finder bookmark(String tooltip) => find.byTooltip(tooltip);

  Future<List<String>> mine(WidgetTester tester, AppDatabase db) async => [
    for (final c in (await tester.runAsync(
      () => RecipeRepository(db).watchLibrary(const LibraryFilter()).first,
    ))!)
      c.title,
  ];

  testWidgets("a friend's page: the bookmark saves, a second tap takes the "
      'copy back, Undo brings it back (D-400)', (tester) async {
    final db = await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    expect(bookmark('Save to my recipes'), findsNWidgets(2));
    await tester.tap(bookmark('Save to my recipes').first);
    await settle(tester);
    final saved = await mine(tester, db);
    expect(saved, hasLength(2));

    await tester.tap(bookmark('Remove from my recipes'));
    await settle(tester);
    expect(find.text('Removed from your recipes'), findsOneWidget);
    expect(bookmark('Save to my recipes'), findsNWidgets(2));
    expect(await mine(tester, db), ['Pancakes']);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(bookmark('Remove from my recipes'), findsOneWidget);
    expect(await mine(tester, db), saved);

    // And once more, then saved afresh.
    await tester.tap(bookmark('Remove from my recipes'));
    await settle(tester);
    await tester.tap(bookmark('Save to my recipes').first);
    await settle(tester);
    expect(find.text('Saved to your recipes'), findsOneWidget);
    expect(await mine(tester, db), hasLength(2));
  });

  testWidgets('a recipe of your own with the same name is never removed by '
      'the bookmark (D-400)', (tester) async {
    final db = await pumpSam(tester, friends: true);
    await addRecipe(db, 'Chili');
    await tab(tester, 'Friends');
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    await tester.tap(bookmark('Remove from my recipes'));
    await settle(tester);
    expect(
      find.text('You have your own recipe called “Chili”'),
      findsOneWidget,
    );
    expect(await mine(tester, db), unorderedEquals(['Pancakes', 'Chili']));
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.text('Add to plan'), findsOneWidget);
  });

  testWidgets('search on Explore finds by ingredient, and says when nothing '
      'matches', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Explore');
    await tester.enterText(fieldWithHint("Search everyone's"), 'beef');
    await settle(tester);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Tacos'), findsNothing);
    await tester.enterText(fieldWithHint("Search everyone's"), 'zzz');
    await settle(tester);
    expect(find.text('No recipes match "zzz"'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(find.text('Tacos'), findsOneWidget);
  });

  testWidgets('offline, Home keeps what it had; a search says so, and Try '
      'again works', (tester) async {
    await pumpSam(tester);
    server.offline = true;
    await tester.fling(
      find.text('What did you make?'),
      const Offset(0, 400),
      1000,
    );
    await settle(tester);
    // What was there stays.
    await homeDownTo(tester, find.text('Chili'));
    await tab(tester, 'Explore');
    await tester.enterText(fieldWithHint("Search everyone's"), 'chili');
    await settle(tester);
    expect(find.text("You're offline"), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('Chili'), findsOneWidget);
  });

  testWidgets('Friends: a search box, and the people under it, not recipes; '
      'it finds someone by name and asks them (D-306)', (tester) async {
    final handles = recordBackHandling(tester);
    await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    expect(find.byTooltip('Add a recipe'), findsNothing);
    expect(find.text('Ben Ito'), findsOneWidget);
    expect(find.text('@benito'), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
    expect(find.text('Add your first friend'), findsNothing);
    // Opening it brings up no keyboard.
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.enterText(fieldWithHint('Search people'), 'jo');
    await settle(tester);
    expect(find.text('Jo Park'), findsOneWidget);
    expect(find.text('Ben Ito'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await settle(tester);
    expect(find.text('Asked'), findsOneWidget);
    expect(server.friendLinks.last.to, 'p-jo');

    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(find.text('Waiting for an answer'), findsOneWidget);
    expect(find.text('Ben Ito'), findsOneWidget);
    // Android sends back to the app, not out of it (L-014).
    expect(handles.last, isTrue);
    await pressBack(tester);
    expect(find.text('Waiting for an answer').hitTestable(), findsNothing);
  });

  testWidgets('nobody yet: Friends says how to add someone', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Friends');
    expect(find.text('Add your first friend'), findsOneWidget);
    expect(find.text('Send my code').hitTestable(), findsOneWidget);
    expect(find.text("Enter a friend's code").hitTestable(), findsOneWidget);
  });

  testWidgets('codes and My page are in the menu on Friends, not under the '
      'people (D-340)', (tester) async {
    await pumpSam(tester, friends: true);
    final menu = find.byTooltip('Friend codes and my page');
    expect(menu, findsNothing); // Home
    await tab(tester, 'Friends');
    expect(find.text('Ben Ito'), findsOneWidget);
    for (final t in ["Enter a friend's code", 'Send my code', 'My page']) {
      expect(find.text(t, skipOffstage: false), findsNothing);
    }

    Future<String> code() async {
      final mine = await tester.runAsync(
        () => server.as('user-sam').rpc('my_friends', {}),
      );
      return (mine! as Map)['code'] as String;
    }

    final old = await code();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('My page').hitTestable(), findsOneWidget);
    expect(find.text(codeText(old)).hitTestable(), findsOneWidget);
    await tester.tap(find.text('Make a new code'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'New code'));
    await settle(tester);
    final fresh = await code();
    expect(fresh, isNot(old));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text(codeText(fresh)).hitTestable(), findsOneWidget);

    await tester.tap(find.text("Enter a friend's code"));
    await tester.pumpAndSettle();
    expect(find.text('Add a friend'), findsOneWidget);
  });

  testWidgets('signed out, Friends has no menu', (tester) async {
    await pumpSam(tester, signedIn: false);
    await tab(tester, 'Friends');
    expect(find.text('Add your friends'), findsOneWidget);
    expect(find.byTooltip('Friend codes and my page'), findsNothing);
  });

  testWidgets('Friends offline: says so, and Try again brings the people', (
    tester,
  ) async {
    await pumpSam(tester, friends: true);
    server.offline = true;
    // Asked for since the app started (the tab's badge): asked again here.
    await tab(tester, 'Friends');
    expect(find.text('Ben Ito'), findsOneWidget); // what was there stays
    await tester.enterText(fieldWithHint('Search people'), 'jo');
    await settle(tester);
    expect(find.text("You're offline."), findsOneWidget);
    server.offline = false;
    await tester.fling(
      find.text("You're offline."),
      const Offset(0, 400),
      1000,
    );
    await settle(tester);
    expect(find.text('Jo Park'), findsOneWidget);
  });

  testWidgets('a request shows on the tab; Accept makes you friends, and '
      "their friends-only recipe shows up", (tester) async {
    await pumpSam(tester);
    final secret = await tester.runAsync(() async {
      final id = await ben.recipe('Secret stew');
      await ben.recipes.setVisibility([id], RecipeVisibility.friends);
      await ben.sync.syncNow();
      await ben.social.request('p-sam');
      return id;
    });
    expect(secret, isNotNull);
    // Opening the tab asks again; no pulling down.
    await tab(tester, 'Friends');
    expect(find.text('Friend requests'), findsOneWidget);
    // Found by name, Ben isn't listed as a friend yet.
    await tester.enterText(fieldWithHint('Search people'), 'ben');
    await settle(tester);
    expect(find.text('Friend requests'), findsOneWidget);
    expect(find.text('Friends'), findsOneWidget); // the tab
    await tester.enterText(fieldWithHint('Search people'), '');
    await settle(tester);
    expect(find.text('Wants to be friends'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(TabBar), matching: find.text('1')),
      findsOneWidget,
    );
    // Light on the dark button, not the ListTile's own color.
    final accept = find.descendant(
      of: find.byTooltip('Accept'),
      matching: find.byIcon(Icons.check),
    );
    final context = tester.element(accept);
    expect(
      IconTheme.of(context).color,
      Theme.of(context).colorScheme.onPrimary,
    );
    await tester.tap(find.byTooltip('Accept'));
    await settle(tester);
    expect(find.text('Friend requests'), findsNothing);
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    expect(find.text('Secret stew'), findsOneWidget);
    expect(server.friendLinks.single.accepted, isTrue);
  });

  testWidgets('a request sent while Friends is open shows after pulling '
      'down', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Friends');
    await tester.runAsync(() => jo.social.request('p-sam'));
    await tester.fling(
      find.text('Add your first friend'),
      const Offset(0, 400),
      1000,
    );
    await settle(tester);
    expect(find.text('Wants to be friends'), findsOneWidget);
  });

  testWidgets('back in the app after a moment, a new request shows on the '
      'tab', (tester) async {
    await pumpSam(tester);
    await tester.runAsync(() => jo.social.request('p-sam'));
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
    expect(
      find.descendant(of: find.byType(TabBar), matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets('a friend\'s code: a wrong one says so in place, the right one '
      'makes you friends', (tester) async {
    await pumpSam(tester);
    final code = await tester.runAsync(
      () async => (await jo.social.myFriends()).code,
    );
    await tab(tester, 'Friends');
    await tester.tap(find.text("Enter a friend's code"));
    await tester.pumpAndSettle();
    await tester.enterText(fieldWithHint('K7QM'), 'ZZZZZZZZ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Nobody has that friend code.'), findsOneWidget);
    await tester.enterText(fieldWithHint('K7QM'), code!);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await settle(tester);
    expect(server.friendLinks.single.accepted, isTrue);
    await tester.tap(find.text('Jo Park'));
    await settle(tester);
    // Jo has no recipes, so nothing to search.
    expect(find.text('No recipes to show'), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsNothing);
  });

  testWidgets('Visibility: from the recipe\'s menu, and for several at '
      'once in the Library, with Undo', (tester) async {
    final db = await pumpSam(tester);
    Future<RecipeVisibility> now() async => (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Pancakes'))).getSingle()).visibility;
    await tab(tester, 'My recipes');
    await tester.tap(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton).last);
    await tester.pumpAndSettle();
    expect(find.text('Everyone'), findsOneWidget);
    await tester.tap(find.text('Visibility'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Friends').last);
    await settle(tester);
    expect(find.text('Only your friends can see it'), findsOneWidget);
    expect(await now(), RecipeVisibility.friends);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Visibility'));
    await tester.pumpAndSettle();
    // The tick is at what it is now.
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'People you added as friends'),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Only me'));
    await settle(tester);
    expect(await now(), RecipeVisibility.private);
    expect(find.text('1 selected'), findsNothing);
    expect(
      server
          .rows('recipes')
          .where((r) => r['owner_id'] == 'p-sam')
          .single['title'],
      'Recipe',
    );
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await now(), RecipeVisibility.friends);
  });

  testWidgets('More → Account: Private account shows a stranger nothing, and '
      'My page counts what friends see', (tester) async {
    await pumpSam(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await settle(tester);
    expect(
      find.text('Everyone who uses the app can see your recipes'),
      findsOneWidget,
    );
    await tester.tap(find.text('Private account'));
    await settle(tester);
    expect(find.text('Only friends can see your recipes'), findsOneWidget);
    final page = await tester.runAsync(() => ben.social.personPage('p-sam'));
    expect((page!.person.canLook, page.recipes.length), (false, 0));
  });

  testWidgets('two people with one name: search, the friends list and their '
      'pages show usernames; "@" finds one (D-305)', (tester) async {
    await pumpSam(tester);
    server.addProfile('p-jo2', 'user-jo2', 'Jo Park');
    await tab(tester, 'Friends');
    await tester.enterText(fieldWithHint('Search people'), 'jo');
    await settle(tester);
    expect(find.text('Jo Park'), findsNWidgets(2));
    expect(find.text('@jopark'), findsOneWidget);
    expect(find.text('@jopark2'), findsOneWidget);

    // One letter after the @ isn't enough to search.
    await tester.enterText(fieldWithHint('Search people'), '@j');
    await settle(tester);
    expect(find.text('Type 2 letters or more'), findsOneWidget);
    expect(find.text('Jo Park'), findsNothing);

    await tester.enterText(fieldWithHint('Search people'), '@JoPark2');
    await settle(tester);
    expect(find.text('@jopark'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await settle(tester);
    expect(server.friendLinks.single.to, 'p-jo2');
    await tester.enterText(fieldWithHint('Search people'), '');
    await settle(tester);
    // Under "Waiting for an answer".
    expect(find.text('@jopark2'), findsOneWidget);
    await tester.tap(find.text('@jopark2'));
    await settle(tester);
    expect(find.text('@jopark2').hitTestable(), findsOneWidget);
    expect(find.text('Cancel request'), findsOneWidget);
  });

  testWidgets('a request from someone with a long username fits, all of it '
      'readable', (tester) async {
    await pumpSam(tester);
    server
      ..addProfile('p-long', 'user-long', 'Bartholomew Montgomery-Smith')
      ..usernames['p-long'] = 'bartholomewmontgome2';
    await tester.runAsync(
      () =>
          server.as('user-long').rpc('request_friend', {'p_profile': 'p-sam'}),
    );
    await tab(tester, 'Friends');
    await tester.enterText(fieldWithHint('Search people'), 'barth');
    await settle(tester);
    expect(find.text('Wants to be friends'), findsOneWidget);
    expect(find.byTooltip('Accept'), findsOneWidget);
    final shown = tester.renderObject<RenderParagraph>(
      find.text('@bartholomewmontgome2'),
    );
    expect(shown.overflow, isNot(TextOverflow.ellipsis));
    expect(shown.maxLines, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More → Account: your username, and changing it; what is wrong '
      'is said in place (D-305)', (tester) async {
    await pumpSam(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await settle(tester);
    expect(find.text('@samlee'), findsOneWidget);
    await tester.tap(find.text('Username'));
    await tester.pumpAndSettle();
    final box = find.byType(TextField);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<TextField>(box).controller!.text, 'samlee');

    // Capitals and spaces are tidied away as you type.
    await tester.enterText(box, 'Jo Park');
    expect(tester.widget<TextField>(box).controller!.text, 'jopark');
    await tester.tap(save);
    await settle(tester);
    expect(find.text('Someone else has that one.'), findsOneWidget);
    await tester.enterText(box, '2sam');
    await tester.pumpAndSettle();
    expect(find.text('Someone else has that one.'), findsNothing);
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Start with a letter.'), findsOneWidget);
    await tester.enterText(box, 'sa');
    await tester.pump();
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Use 3 letters or more.'), findsOneWidget);
    expect(server.usernames['p-sam'], 'samlee');

    await tester.enterText(box, 'sammy_cooks');
    await tester.pump();
    await tester.tap(save);
    await settle(tester);
    expect(server.usernames['p-sam'], 'sammy_cooks');
    expect(find.text("You're @sammy_cooks now"), findsOneWidget);
    expect(find.text('@sammy_cooks'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('someone private: their page says so and offers Add friend', (
    tester,
  ) async {
    await pumpSam(tester);
    await tester.runAsync(() => ben.social.setPrivate(true));
    await tab(tester, 'Friends');
    await tester.enterText(fieldWithHint('Search people'), 'ito');
    await settle(tester);
    expect(find.text('Private account'), findsOneWidget);
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    expect(find.text("Ben's account is private"), findsOneWidget);
    expect(find.text('Add friend'), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
  });

  testWidgets('Remove friend asks first', (tester) async {
    await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Friends'));
    await tester.pumpAndSettle();
    expect(find.text('Stop being friends with Ben?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(server.friendLinks, hasLength(1));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Friends'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove friend'));
    await settle(tester);
    expect(server.friendLinks, isEmpty);
    expect(find.text('Add friend'), findsOneWidget);
  });

  /// Ben's page. Chili (beef) and Tacos (tortillas) have no time and no
  /// tags; Bean soup is Mexican, 60 min; Ramen Japanese, 20 min; Tofu bowl
  /// takes 15 min.
  Future<void> openBen(WidgetTester tester) async {
    await pumpSam(tester, friends: true);
    await tester.runAsync(() async {
      final mexican = await tagId(ben.db, 'Mexican');
      final japanese = await tagId(ben.db, 'Japanese');
      await addRecipe(
        ben.db,
        'Bean soup',
        ingredients: '1 can beans',
        minutes: 60,
        tagIds: {mexican},
      );
      await addRecipe(ben.db, 'Ramen', minutes: 20, tagIds: {japanese});
      await addRecipe(ben.db, 'Tofu bowl', minutes: 15);
      await ben.sync.syncNow();
    });
    await tab(tester, 'Friends');
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
  }

  /// The recipes on Ben's page, on screen or below it.
  Set<String> shown() => {
    for (final t in ['Chili', 'Tacos', 'Bean soup', 'Ramen', 'Tofu bowl'])
      if (find.text(t, skipOffstage: false).evaluate().isNotEmpty) t,
  };

  testWidgets("a friend's page: search by name or ingredient, time and tags, "
      'as under My recipes (D-306)', (tester) async {
    await openBen(tester);
    expect(find.text('5 recipes'), findsOneWidget);
    expect(find.text('Clear filters'), findsNothing);
    await tester.enterText(fieldWithHint('Search recipes'), 'BEEF');
    await tester.pumpAndSettle();
    expect(shown(), {'Chili'});
    expect(find.text('1 recipe'), findsOneWidget);
    await tester.enterText(fieldWithHint('Search recipes'), 'zzz');
    await tester.pumpAndSettle();
    expect(shown(), isEmpty);
    expect(find.text('No recipes match'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('zzz'), findsNothing);
    expect(find.text('Clear filters'), findsNothing);

    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Less than 30 min'));
    await tester.pumpAndSettle();
    expect(shown(), {'Ramen', 'Tofu bowl'});

    // Only the cuisines Ben's recipes have; both can be on.
    await tester.drag(find.text('Less than 30 min'), const Offset(-250, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cuisine'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Italian'), findsNothing);
    await tester.tap(find.widgetWithText(FilterChip, 'Mexican'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'Japanese'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Cuisine · 2'), findsOneWidget);
    expect(shown(), {'Ramen'});
    // None of them has a method, so there's nothing to pick.
    expect(find.text('Method', skipOffstage: false), findsNothing);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Cuisine'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
  });

  testWidgets("a friend's page: Liked shows the ones you like, right after "
      'liking one; the filter is still there on coming back', (tester) async {
    await openBen(tester);
    await tester.tap(find.text('Liked'));
    await tester.pumpAndSettle();
    expect(find.text('No recipes match'), findsOneWidget);
    await tester.tap(find.text('Liked'));
    await tester.pumpAndSettle();
    await tester.enterText(fieldWithHint('Search recipes'), 'ramen');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ramen'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Like')));
    await settle(tester);
    await pressBack(tester);
    expect(shown(), {'Ramen'});
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liked'));
    await tester.pumpAndSettle();
    expect(shown(), {'Ramen'});
  });

  testWidgets("a friend's page: the search stays on screen while scrolling, "
      'and a search shows its results from the top', (tester) async {
    await openBen(tester);
    await tester.runAsync(() async {
      for (var i = 0; i < 20; i++) {
        await addRecipe(ben.db, 'Stew $i');
      }
      await ben.sync.syncNow();
    });
    await tester.fling(find.text('Time'), const Offset(0, 400), 1000);
    await settle(tester);
    expect(find.text('25 recipes'), findsOneWidget);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    expect(find.text('25 recipes').hitTestable(), findsNothing);
    final box = fieldWithHint('Search recipes');
    expect(box.hitTestable(), findsOneWidget);
    final at = tester.getTopLeft(box);
    // A tap in the box leaves the list where it is (L-313).
    final list = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView).last)
        .controller!;
    final before = list.offset;
    await tester.tap(box);
    await tester.pumpAndSettle();
    expect(list.offset, before);
    await tester.enterText(box, 'stew');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(box), at);
    // The bar above it keeps the page's color.
    final bar = tester.widget<Material>(
      find
          .descendant(
            of: find.widgetWithText(AppBar, 'Ben Ito'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(bar.color, Theme.of(tester.element(box)).scaffoldBackgroundColor);
    // The newest is first, and in full view.
    expect(find.text('Stew 19').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  final benTabs = find.byType(TabBar);
  Finder pageTab(String name) =>
      find.descendant(of: benTabs, matching: find.text(name));

  testWidgets("a friend's page: Posts has what they shared, and the recipes "
      'keep their search (D-395)', (tester) async {
    await openBen(tester);
    await tester.runAsync(() async {
      final id = await ben.recipe('Stew');
      await ben.sync.syncNow();
      for (var i = 0; i < 8; i++) {
        await ben.social.sendPost(PostDraft(), recipeId: id, text: 'Pot $i');
      }
    });
    await tester.enterText(fieldWithHint('Search recipes'), 'beef');
    await tester.pumpAndSettle();
    await tester.tap(pageTab('Posts'));
    await settle(tester);
    expect(fieldWithHint('Search recipes'), findsNothing);
    expect(richText('Ben Ito made Stew'), findsWidgets);
    expect(find.text('Pot 7'), findsOneWidget);

    // His name doesn't open his page over itself.
    await tester.tap(richText('Ben Ito made Stew').first);
    await settle(tester);
    await tester.tap(find.text('Like').first);
    await settle(tester);
    expect(server.postLikes, hasLength(1));

    // The tabs stay while scrolling; the other one starts at its top.
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pot 7').hitTestable(), findsNothing);
    await tester.tap(pageTab('Recipes'));
    await settle(tester);
    expect(shown(), {'Chili'});
    expect(find.text('beef').hitTestable(), findsOneWidget);
    expect(find.text('Chili').hitTestable(), findsOneWidget);
    await pressBack(tester);
    expect(fieldWithHint('Search people'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a friend's page: no posts yet, offline and Try again; tabs only "
      'while friends', (tester) async {
    await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    server.offline = true;
    await tester.tap(pageTab('Posts'));
    await settle(tester);
    expect(find.text("You're offline"), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('No posts yet'), findsOneWidget);
    // Pulling down asks again.
    await tester.runAsync(() async {
      final id = (await ben.db.select(ben.db.recipes).get())
          .firstWhere((r) => r.title == 'Chili')
          .id;
      await ben.social.sendPost(PostDraft(), recipeId: id);
    });
    await tester.fling(
      find.byType(CustomScrollView).last,
      const Offset(0, 400),
      1000,
    );
    await settle(tester);
    expect(richText('Ben Ito made Chili'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Friends'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove friend'));
    await settle(tester);
    expect(benTabs, findsNothing);
    expect(richText('Ben Ito made Chili'), findsNothing);
    expect(find.text('Chili'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My page: your own posts, and deleting one there with Undo', (
    tester,
  ) async {
    final db = await pumpSam(tester);
    await tester.runAsync(() async {
      final id = (await db.select(db.recipes).get()).single.id;
      await server.as('user-sam').rpc('add_post', {
        'p_id': 'post-1',
        'p_title': 'Pancakes',
        'p_recipe': id,
      });
    });
    await tab(tester, 'Friends');
    await tester.tap(find.byTooltip('Friend codes and my page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My page'));
    await settle(tester);
    await tester.tap(pageTab('Posts'));
    await settle(tester);
    expect(richText('You made Pancakes'), findsOneWidget);
    await tester.tap(find.byTooltip('Post options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete post'));
    await settle(tester);
    expect(find.text('No posts yet'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(richText('You made Pancakes'), findsOneWidget);
  });

  testWidgets('My page: search and filters too, without Liked', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Friends');
    await tester.tap(find.byTooltip('Friend codes and my page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My page'));
    await settle(tester);
    expect(find.text('Pancakes').hitTestable(), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('Liked'), findsNothing);
    await tester.enterText(fieldWithHint('Search recipes'), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No recipes match'), findsOneWidget);
  });

  testWidgets('a like the server refuses is taken back', (tester) async {
    await pumpSam(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await homeDownTo(tester, find.text('Chili'));
    await tester.tap(find.text('Chili'));
    await settle(tester);
    server.offline = true;
    await tester.tap(find.bySemanticsLabel(RegExp('^Like')));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('^Like')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Take back')), findsNothing);
    expect(server.likes, isEmpty);
  });

  testWidgets('things change while another tab is open: Home and Friends '
      'wake up without errors (L-305)', (tester) async {
    final db = await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    await tab(tester, 'Home');
    await tester.tap(navTab('Shopping'));
    await settle(tester);
    // A recipe called Chili of Sam's own: Home's post is one Sam has now.
    await addRecipe(db, 'Chili');
    await settle(tester);
    await openLibrary(tester);
    await settle(tester);
    expect(tester.takeException(), isNull);
    // Still on Home, the tab picked last.
    expect(find.text('What did you make?').hitTestable(), findsOneWidget);
    await homeDownTo(tester, find.text('Saved'));
    await tab(tester, 'Friends');
    expect(tester.takeException(), isNull);
    expect(find.text('Ben Ito'), findsOneWidget);
  });

  test('what Send my code sends', () {
    expect(
      friendCodeText('K7QM4X2P'),
      endsWith("Enter a friend's code: K7QM-4X2P"),
    );
  });
}
