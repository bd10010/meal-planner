import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/sharing/social.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Comments, views, friends' names on likes and the bell (5e, D-310), with
/// three phones on the fake server. The rules themselves are checked on the
/// real one: `supabase/checks/explore_rls.sql`.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late Phone ben, sam, jo;
  late String chili;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    jo = Phone(server, profileId: 'p-jo', userId: 'u-jo');
    await ben.signIn('Ben Ito');
    await sam.signIn('Sam Lee');
    await jo.signIn('Jo Park');
    chili = await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.sync.syncNow();
    await sam.social.addByCode((await ben.social.myFriends()).code);
  });
  tearDown(() async {
    for (final p in [ben, sam, jo]) {
      await p.close();
    }
  });

  Future<SocialComment> say(Phone p, String text) => p.social.addComment(
    (id: chili, isPost: false),
    text,
    id: p.social.newCommentId(),
  );
  Future<List<String>> bell(Phone p) async => [
    for (final a in (await p.social.activity()).lines)
      '${a.kind.name}${a.isNew ? '!' : ''} '
          '${a.personName}${a.recipeTitle.isEmpty ? '' : ' ${a.recipeTitle}'}',
  ];
  Matcher says(String message) => throwsA(
    isA<SocialException>().having((e) => e.message, 'message', message),
  );

  test('everyone who may see it reads and writes comments, oldest first; '
      'whose they are decides who may delete', () async {
    await say(sam, '  so good ');
    await say(jo, 'more salt');
    final forSam = await sam.social.comments((id: chili, isPost: false));
    expect(forSam.map((c) => c.body), ['so good', 'more salt']);
    expect(forSam.map((c) => c.authorName), ['Sam Lee', 'Jo Park']);
    expect(forSam.map((c) => c.canDelete), [true, false]);
    final forBen = await ben.social.comments((id: chili, isPost: false));
    expect(forBen.map((c) => (c.mine, c.canDelete)), [
      (false, true),
      (false, true),
    ]);
    expect((await ben.social.socialOf(chili)).comments, 2);
  });

  test('sent twice after a lost answer, a comment is there once', () async {
    final id = jo.social.newCommentId();
    await jo.social.addComment((id: chili, isPost: false), 'yum', id: id);
    await jo.social.addComment((id: chili, isPost: false), 'yum', id: id);
    expect(await jo.social.comments((id: chili, isPost: false)), hasLength(1));
  });

  test("deleting and Undo; the writer can't bring back what the recipe's "
      'owner took away', () async {
    final c = await say(jo, 'more salt');
    await expectLater(
      sam.social.removeComment(c.id),
      says('This comment is gone.'),
    );
    await ben.social.removeComment(c.id);
    expect(await jo.social.comments((id: chili, isPost: false)), isEmpty);
    await expectLater(
      jo.social.restoreComment(c.id),
      says('This comment is gone.'),
    );
    await ben.social.restoreComment(c.id);
    expect(await jo.social.comments((id: chili, isPost: false)), hasLength(1));
  });

  test('nothing typed, or far too much, says why; offline too', () async {
    await expectLater(
      say(jo, 'x' * (maxCommentLength + 1)),
      says('A comment can have up to 1,000 characters.'),
    );
    server.offline = true;
    await expectLater(say(jo, 'hi'), says("You're offline."));
  });

  test(
    'a view is a person, never the owner; hidden, all of it is gone',
    () async {
      await jo.social.open(chili);
      await jo.social.open(chili);
      await sam.social.open(chili);
      await ben.social.open(chili);
      expect((await ben.social.socialOf(chili)).views, 2);
      expect((await jo.social.browse()).all.single.views, 2);

      await ben.recipes.setVisibility([chili], RecipeVisibility.private);
      await ben.sync.syncNow();
      await expectLater(
        jo.social.comments((id: chili, isPost: false)),
        says("You can't see this recipe any more."),
      );
      await expectLater(
        say(jo, 'hi'),
        says("You can't see this recipe any more."),
      );
    },
  );

  test("likes name your friends, and only count the others'", () async {
    await jo.social.like(chili, on: true);
    await sam.social.like(chili, on: true);
    expect((await ben.social.socialOf(chili)).likes.friends, ['Sam Lee']);
    expect((await ben.social.socialOf(chili)).likes.count, 2);
    expect((await jo.social.socialOf(chili)).likes.friends, isEmpty);
    await ben.social.remove('p-sam');
    expect((await ben.social.socialOf(chili)).likes.friends, isEmpty);
  });

  test("the bell: comments and likes on yours, who asks and who joined; "
      'quiet once looked at', () async {
    expect(await bell(ben), ['friends! Sam Lee']);
    await sam.social.like(chili, on: true);
    await say(sam, 'so good');
    await say(ben, 'thanks');
    await jo.social.request('p-ben');
    expect(await bell(ben), [
      'request! Jo Park',
      'comment! Sam Lee Chili',
      'likes!  Chili',
      'friends! Sam Lee',
    ]);
    expect(await ben.social.activityCount(), 4);
    // Ben answered after Sam's: Sam hears of it. Jo said nothing.
    expect(await bell(sam), ['comment! Ben Ito Chili']);
    expect(await bell(jo), isEmpty);

    await ben.social.markActivitySeen((await ben.social.activity()).newest!);
    expect(await ben.social.activityCount(), 0);
    expect((await bell(ben)).first, 'request Jo Park');
    await say(jo, 'me too');
    expect(await ben.social.activityCount(), 1);
  });

  test("Home's picks and Explore's list come from one answer", () async {
    await sam.recipe('Chili'); // Sam has one of that name already.
    final got = await sam.social.browse();
    expect(got.all.map((r) => r.title), ['Chili']);
    expect(got.forYou, isEmpty);
  });
}
