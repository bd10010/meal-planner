import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';

import '../fake_account_backend.dart';
import '../helpers.dart';

/// Signing in ties the phone's own profile to the account (5b, D-277).
void main() {
  late AppDatabase db;
  late FakeAccountBackend server;
  late AccountRepository account;

  setUp(() {
    db = testDatabase();
    server = FakeAccountBackend(next: sam);
    account = AccountRepository(db, server);
  });
  tearDown(() => db.close());

  Future<Profile> me() =>
      (db.select(db.profiles)..where((p) => p.isMe.equals(true))).getSingle();

  test('first sign-in: the phone\'s profile goes up with its own id and '
      'Google\'s name', () async {
    final before = await me();
    expect(await account.signIn(), same(sam));

    final after = await me();
    expect(
      (after.id, after.userId, after.displayName),
      (before.id, 'user-sam', 'Sam Lee'),
    );
    expect(server.saved, hasLength(1));
    final up = server.saved.single;
    expect(
      (up.id, up.userId, up.displayName),
      (before.id, 'user-sam', 'Sam Lee'),
    );
  });

  test('a name changed on the phone stays', () async {
    await (db.update(db.profiles)..where((p) => p.isMe.equals(true))).write(
      const ProfilesCompanion(displayName: Value('Sammy')),
    );
    await account.signIn();
    expect((await me()).displayName, 'Sammy');
    expect(server.saved.single.displayName, 'Sammy');
  });

  test(
    'signing in again on the same phone changes nothing on the server',
    () async {
      await account.signIn();
      final id = (await me()).id;
      await account.signOut();
      await account.signIn();
      expect((await me()).id, id);
      expect(server.saved, hasLength(1));
    },
  );

  test('an account made on another phone: this phone takes its id and '
      'name, and its recipes move with it', () async {
    final chili = await addRecipe(db, 'Chili');
    final old = (await me()).id;
    server.profiles['user-sam'] = const RemoteProfile(
      id: 'profile-from-other-phone',
      userId: 'user-sam',
      displayName: 'Sam L.',
    );

    await account.signIn();

    final after = await me();
    expect(
      (after.id, after.userId, after.displayName),
      ('profile-from-other-phone', 'user-sam', 'Sam L.'),
    );
    expect(server.saved, isEmpty);
    expect(await db.select(db.profiles).get(), hasLength(1));
    final recipe = await (db.select(
      db.recipes,
    )..where((r) => r.id.equals(chili))).getSingle();
    expect(recipe.ownerId, 'profile-from-other-phone');
    expect(old, isNot('profile-from-other-phone'));

    // Saving and the Library still work with the new id.
    await addRecipe(db, 'Tacos');
    final mine = await RecipeRepository(db).meId();
    expect(mine, 'profile-from-other-phone');
    final owners = await db.select(db.recipes).get();
    expect(owners.map((r) => r.ownerId).toSet(), {'profile-from-other-phone'});
  });

  test('a different account with no profile yet gets a new id, never the '
      'first account\'s', () async {
    await addRecipe(db, 'Chili');
    await account.signIn();
    final first = (await me()).id;
    await account.signOut();

    server.next = const AccountUser(id: 'user-alex', name: 'Alex');
    await account.signIn();

    final after = await me();
    expect(after.id, isNot(first));
    expect((after.userId, after.displayName), ('user-alex', 'Sam Lee'));
    expect(server.profiles['user-alex']!.id, after.id);
    expect(server.profiles['user-sam']!.id, first);
    final recipe = await db.select(db.recipes).getSingle();
    expect(recipe.ownerId, after.id);
  });

  test('backing out of Google\'s picker changes nothing', () async {
    server.next = null;
    expect(await account.signIn(), isNull);
    expect((await me()).userId, isNull);
    expect(server.saved, isEmpty);
  });

  test(
    'if the profile can\'t be set up, the person is signed out again',
    () async {
      server.failFetch = Exception('offline');
      await expectLater(account.signIn(), throwsA(isA<AccountException>()));
      expect(server.signOuts, 1);
      expect(server.currentUser, isNull);
      expect((await me()).userId, isNull);
    },
  );
}
