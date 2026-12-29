import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/sharing/social.dart';
import 'package:meal_planner/features/library/friends_view.dart';

import '../fake_account_backend.dart';
import '../fake_sync_server.dart';
import '../helpers.dart';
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
    server = FakeSyncServer()..addProfile('p-sam', 'user-sam', 'Sam Lee');
    final account = FakeAccountBackend(next: sam)
      ..profiles['user-sam'] = const RemoteProfile(
        id: 'p-sam',
        userId: 'user-sam',
        displayName: 'Sam Lee',
      );
    ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    jo = Phone(server, profileId: 'p-jo', userId: 'user-jo');
    addTearDown(() => ben.close());
    addTearDown(() => jo.close());
    await ben.signIn('Ben Ito');
    await jo.signIn('Jo Park');
    await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.recipe('Tacos', lines: ['tortillas']);
    await ben.sync.syncNow();
    if (friends) await _befriend(server, ben);

    final db = testDatabase();
    await addRecipe(db, 'Pancakes');
    if (signedIn) await AccountRepository(db, account).signIn();
    await pumpApp(
      tester,
      db: db,
      overrides: [
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as('user-sam')),
      ],
    );
    await settle(tester);
    await openLibrary(tester);
    await settle(tester);
    return db;
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(of: find.byType(TabBar), matching: find.text(name)),
    );
    await settle(tester);
  }

  testWidgets('signed out, the Library opens on Mine; Home says what it is '
      'and what signing in shows; then it has recipes', (tester) async {
    await pumpSam(tester, signedIn: false);
    expect(find.text('Pancakes'), findsOneWidget);
    expect(server.rows('recipes'), hasLength(2));

    await tab(tester, 'Home');
    expect(find.text('See what others cook'), findsOneWidget);
    expect(find.textContaining('everyone who uses the app'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await settle(tester);
    expect(find.text('Chili'), findsOneWidget);
    // Sam's own recipe went up, for everyone.
    expect(
      server.rows('recipes').map((r) => (r['title'], r['visibility'])),
      contains(('Pancakes', 'public')),
    );
  });

  testWidgets('signed in it opens on Home: a tile saves with one tap, and '
      'the note about being seen goes for good', (tester) async {
    final db = await pumpSam(tester);
    expect(find.text('For you'), findsOneWidget);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Pancakes'), findsNothing);
    expect(find.text('Other people can see your recipes too'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Other people can see your recipes too'), findsNothing);

    await tester.tap(find.byTooltip('Save to my recipes').first);
    await settle(tester);
    expect(find.text('Saved to your recipes'), findsOneWidget);
    expect(find.byTooltip('In your recipes'), findsOneWidget);
    await tab(tester, 'Mine');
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
    await tester.tap(find.text('Chili'));
    await settle(tester);
    expect(find.text("Ben's recipe"), findsOneWidget);
    expect(find.text('Save to my recipes'), findsOneWidget);
    expect(find.text('Add to plan'), findsNothing);
    // Read only (D-281).
    expect(find.text('Goes with', skipOffstage: false), findsNothing);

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
    expect(find.text('♥ 1'), findsOneWidget);
    await tester.tap(find.text('Add friend'));
    await settle(tester);
    expect(find.text('Cancel request'), findsOneWidget);
    expect(server.friendLinks.single, (
      from: 'p-sam',
      to: 'p-ben',
      accepted: false,
    ));

    // Back on Home, the tile has the like too.
    await pressBack(tester);
    await pressBack(tester);
    expect(find.text('♥ 1'), findsOneWidget);
  });

  testWidgets("saved from its page, the button says it's yours", (
    tester,
  ) async {
    await pumpSam(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chili'));
    await settle(tester);
    expect(find.text('In your recipes'), findsNothing);
    await tester.tap(find.text('Save to my recipes'));
    await settle(tester);
    expect(find.text('In your recipes'), findsOneWidget);
    expect(find.text('Save to my recipes'), findsNothing);
  });

  testWidgets('search on Home finds by ingredient, and says when nothing '
      'matches', (tester) async {
    await pumpSam(tester);
    await tester.enterText(fieldWithHint("Search everyone's"), 'beef');
    await settle(tester);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Tacos'), findsNothing);
    await tester.enterText(fieldWithHint("Search everyone's"), 'zzz');
    await settle(tester);
    expect(find.text('No recipes match "zzz"'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(find.text('For you'), findsOneWidget);
  });

  testWidgets('offline, Home says so, and My recipes and Try again work', (
    tester,
  ) async {
    await pumpSam(tester);
    server.offline = true;
    await tester.fling(find.text('For you'), const Offset(0, 400), 1000);
    await settle(tester);
    // What was there stays.
    expect(find.text('Chili'), findsOneWidget);
    await tester.enterText(fieldWithHint("Search everyone's"), 'chili');
    await settle(tester);
    expect(find.text("You're offline"), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('Chili'), findsOneWidget);
  });

  testWidgets('Friends: the panel finds someone by name and asks them; back '
      'closes the panel first, then leaves the tab', (tester) async {
    final handles = recordBackHandling(tester);
    await pumpSam(tester);
    await tab(tester, 'Friends');
    expect(find.text('Add your first friend'), findsOneWidget);
    expect(find.byTooltip('Add a recipe'), findsNothing);

    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsPanel), findsOneWidget);
    await tester.enterText(fieldWithHint('Search people'), 'jo');
    await settle(tester);
    expect(find.text('Jo Park'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await settle(tester);
    expect(find.text('Asked'), findsOneWidget);
    expect(server.friendLinks.single.to, 'p-jo');

    await pressBack(tester);
    expect(find.byType(FriendsPanel), findsNothing);
    expect(find.text('Waiting for an answer'), findsOneWidget);
    // Android still sends back to the app, not out of it (L-014).
    expect(handles.last, isTrue);
    await pressBack(tester);
    expect(find.text('Waiting for an answer').hitTestable(), findsNothing);
    expect(navTab('Plan'), findsOneWidget);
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
    expect(find.text('Ben wants to be friends'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );
    await tester.tap(find.text('Ben wants to be friends'));
    await tester.pumpAndSettle();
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
    await pressBack(tester);
    expect(find.text('Secret stew'), findsOneWidget);
    expect(server.friendLinks.single.accepted, isTrue);
  });

  testWidgets('a request sent while Friends is open shows when the panel '
      'opens', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Friends');
    await tester.runAsync(() => jo.social.request('p-sam'));
    await tester.tap(find.byTooltip('Friends and people'));
    await settle(tester);
    expect(find.text('Wants to be friends'), findsOneWidget);
    // Not opened to search: no keyboard.
    expect(tester.testTextInput.isVisible, isFalse);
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
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets('Search opens the panel ready to type; its own button '
      'doesn\'t bring up the keyboard', (tester) async {
    await pumpSam(tester);
    await tab(tester, 'Friends');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsPanel), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    await pressBack(tester);
    expect(find.byType(FriendsPanel), findsNothing);
    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
    expect(find.byType(FriendsPanel), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a friend\'s code: a wrong one says so in place, the right one '
      'makes you friends', (tester) async {
    await pumpSam(tester);
    final code = await tester.runAsync(
      () async => (await jo.social.myFriends()).code,
    );
    await tab(tester, 'Friends');
    await tester.tap(find.text('Type a code'));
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
    expect(find.text('Jo'), findsOneWidget);
    // Jo has no recipes.
    expect(find.text('No recipes yet'), findsOneWidget);
  });

  testWidgets('Who can see it: from the recipe\'s menu, and for several at '
      'once in the Library, with Undo', (tester) async {
    final db = await pumpSam(tester);
    Future<RecipeVisibility> now() async => (await (db.select(
      db.recipes,
    )..where((r) => r.title.equals('Pancakes'))).getSingle()).visibility;
    await tab(tester, 'Mine');
    await tester.tap(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is PopupMenuButton).last);
    await tester.pumpAndSettle();
    expect(find.text('Everyone'), findsOneWidget);
    await tester.tap(find.text('Who can see it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Friends').last);
    await settle(tester);
    expect(find.text('Only your friends can see it'), findsOneWidget);
    expect(await now(), RecipeVisibility.friends);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Pancakes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Who can see these'));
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
    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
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
    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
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
    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
    await tester.enterText(fieldWithHint('Search people'), 'ito');
    await settle(tester);
    expect(find.text('Private account'), findsOneWidget);
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    expect(find.text("Ben's account is private"), findsOneWidget);
    expect(find.text('Add friend'), findsOneWidget);
    expect(find.text('Chili'), findsNothing);
  });

  testWidgets('friends: the row names them, and Remove friend asks first', (
    tester,
  ) async {
    await pumpSam(tester, friends: true);
    await tab(tester, 'Friends');
    expect(find.text('Ben'), findsNWidgets(3)); // the row and two tiles
    await tester.tap(find.byTooltip('Friends and people'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ben Ito'));
    await settle(tester);
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    expect(find.text('Stop being friends with Ben?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(server.friendLinks, hasLength(1));
    await tester.tap(find.text('Friends'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove friend'));
    await settle(tester);
    expect(server.friendLinks, isEmpty);
    expect(find.text('Add friend'), findsOneWidget);
  });

  testWidgets('a like the server refuses is taken back', (tester) async {
    await pumpSam(tester);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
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
    // A recipe called Chili of Sam's own: Home's tile is one Sam has now.
    await addRecipe(db, 'Chili');
    await settle(tester);
    await openLibrary(tester);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('In your recipes'), findsOneWidget);
    // Still on Home, the tab picked last.
    expect(find.text('For you').hitTestable(), findsOneWidget);
    await tab(tester, 'Friends');
    expect(tester.takeException(), isNull);
    expect(find.text('Chili'), findsOneWidget);
  });

  test('the words for friends and requests', () {
    Person p(String name) => Person(id: name, name: name);
    expect(friendsText([p('Sam Lee')]), 'Sam');
    expect(friendsText([p('Sam'), p('Alex')]), 'Sam and Alex');
    expect(
      friendsText([p('Sam'), p('Alex'), p('Jo'), p('Bo')]),
      'Sam, Alex and 2 more',
    );
    expect(requestsText([p('Jo Park')]), 'Jo wants to be friends');
    expect(requestsText([p('Jo'), p('Bo')]), '2 people want to be friends');
    expect(friendCodeText('K7QM4X2P'), endsWith('Type a code: K7QM-4X2P'));
  });
}

Future<void> _befriend(FakeSyncServer server, Phone ben) async {
  final code = (await ben.social.myFriends()).code;
  await server.as('user-sam').rpc('add_friend_by_code', {'p_code': code});
}
