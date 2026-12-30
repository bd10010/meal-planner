import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';

import 'fake_account_backend.dart';
import 'fake_sync_server.dart';
import 'helpers.dart';
import 'sync_phone.dart';

/// The real app on Sam's phone, open on the Library, with Ben and Jo on
/// other phones of the same fake server (5d, 5e).
class SocialApp {
  SocialApp._(this.server, this.ben, this.jo, this.db);

  final FakeSyncServer server;
  final Phone ben, jo;

  /// Sam's phone.
  final AppDatabase db;

  /// Sam has their own Pancakes; Ben has Chili and Tacos. [before]: more
  /// for the server, before Sam's app starts.
  static Future<SocialApp> pump(
    WidgetTester tester, {
    bool signedIn = true,
    bool friends = false,
    Future<void> Function(Phone ben, Phone jo)? before,
    List<Override> overrides = const [],
  }) async {
    final server = FakeSyncServer()..addProfile('p-sam', 'user-sam', 'Sam Lee');
    final account = FakeAccountBackend(next: sam)
      ..profiles['user-sam'] = const RemoteProfile(
        id: 'p-sam',
        userId: 'user-sam',
        displayName: 'Sam Lee',
      );
    final ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    final jo = Phone(server, profileId: 'p-jo', userId: 'user-jo');
    addTearDown(() => ben.close());
    addTearDown(() => jo.close());
    await ben.signIn('Ben Ito');
    await jo.signIn('Jo Park');
    await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.recipe('Tacos', lines: ['tortillas']);
    await ben.sync.syncNow();
    if (friends) await befriendSam(server, ben);
    await before?.call(ben, jo);

    final db = testDatabase();
    await addRecipe(db, 'Pancakes');
    if (signedIn) await AccountRepository(db, account).signIn();
    await pumpApp(
      tester,
      db: db,
      overrides: [
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as('user-sam')),
        ...overrides,
      ],
    );
    await settle(tester);
    await openLibrary(tester);
    await settle(tester);
    return SocialApp._(server, ben, jo, db);
  }
}

/// [phone]'s person and Sam are friends.
Future<void> befriendSam(FakeSyncServer server, Phone phone) async {
  await phone.social.request('p-sam');
  await server.as('user-sam').rpc('accept_friend', {
    'p_profile': phone.profileId,
  });
}

/// Scrolls the Library's Home until [f] is in sight, from the top: two
/// recipes with the same score are sorted by their random ids, so [f] can
/// be above where the list stands (L-332).
Future<void> homeDownTo(WidgetTester tester, Finder f) async {
  final list = find
      .descendant(
        of: find.byKey(const PageStorageKey('library-home')),
        matching: find.byType(Scrollable),
      )
      .first;
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(f, 200, scrollable: list);
  await tester.pumpAndSettle();
}

/// Taps a tab at the top of the Library.
Future<void> libraryTab(WidgetTester tester, String name) async {
  await tester.tap(
    find.descendant(of: find.byType(TabBar), matching: find.text(name)),
  );
  await settle(tester);
}
