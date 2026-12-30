import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/repositories/social_repository.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/sharing/social.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// "I made this" posts and people you may know (5e, D-312, D-313): Sam is
/// Ben's friend, Jo is Sam's; Ben and Jo don't know each other.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeSyncServer server;
  late Phone ben, sam, jo;
  late String chili;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'user-sam');
    jo = Phone(server, profileId: 'p-jo', userId: 'user-jo');
    await ben.signIn('Ben Ito');
    await sam.signIn('Sam Lee');
    await jo.signIn('Jo Park');
    chili = await ben.recipe('Chili');
    await ben.sync.syncNow();
    await sam.social.addByCode((await ben.social.myFriends()).code);
    await jo.social.addByCode((await sam.social.myFriends()).code);
  });
  tearDown(() async {
    for (final p in [ben, sam, jo]) {
      await p.close();
    }
  });

  final PostPhoto photo = (
    bytes: Uint8List.fromList([1, 2, 3]),
    extension: '.jpg',
  );
  PostPhoto other(int byte) =>
      (bytes: Uint8List.fromList([byte]), extension: '.jpg');
  Matcher says(String message) => throwsA(
    isA<SocialException>().having((e) => e.message, 'message', message),
  );
  Future<String> savedChili(Phone p) async {
    await p.social.open(chili);
    return (await p.files.saveAsMine(chili))!;
  }

  test("a saved copy's post leads to the recipe it came from; friends see "
      'it with its photo, nobody else', () async {
    final copy = await savedChili(sam);
    final sent = await sam.social.sendPost(
      PostDraft(),
      recipeId: copy,
      text: ' so good ',
      photos: [photo],
    );
    expect((sent.mine, sent.text, sent.recipeId), (true, 'so good', chili));
    expect(sent.recipe!.ownerName, 'Ben Ito');
    expect(sent.photos.single, startsWith('user-sam/'));

    final forBen = (await ben.social.posts()).single;
    expect((forBen.authorName, forBen.recipeTitle), ('Sam Lee', 'Chili'));
    expect(await ben.backend.downloadPhoto(sent.photos.single), [1, 2, 3]);
    // Ben hears that Sam made it.
    final made = (await ben.social.activity()).lines.firstWhere(
      (a) => a.kind == ActivityKind.made,
    );
    expect((made.personName, made.postId), ('Sam Lee', sent.id));
    // The sync leaves the photo alone: no recipe has it.
    await sam.recipe('Tea');
    await sam.sync.syncNow();
    expect(server.photos, contains(sent.photos.single));

    await sam.social.remove('p-ben');
    expect(await ben.social.posts(), isEmpty);
    expect(await ben.backend.downloadPhoto(sent.photos.single), isNull);
  });

  test("a friend's page has their posts alone, newest first; a stranger's "
      'none (D-395)', () async {
    final tea = await sam.recipe('Tea');
    final soup = await sam.recipe('Soup');
    final bread = await jo.recipe('Bread');
    await sam.sync.syncNow();
    await sam.social.sendPost(PostDraft(), recipeId: tea);
    await jo.social.sendPost(PostDraft(), recipeId: bread);
    final gone = await sam.social.sendPost(PostDraft(), recipeId: tea);
    await sam.social.removePost(gone.id);
    await sam.social.sendPost(PostDraft(), recipeId: soup);

    Future<List<String>> on(Phone viewer, String page) async => [
      for (final p in await viewer.social.personPosts(page)) p.recipeTitle,
    ];
    expect(await on(ben, 'p-sam'), ['Soup', 'Tea']);
    expect(await on(sam, 'p-sam'), ['Soup', 'Tea']);
    expect(await on(sam, 'p-jo'), ['Bread']);
    // Friends of a friend.
    expect(await on(ben, 'p-jo'), isEmpty);
    await ben.social.remove('p-sam');
    expect(await on(ben, 'p-sam'), isEmpty);
  });

  test('an Only me recipe: friends see its name, not the recipe', () async {
    final id = await sam.recipe('Secret soup');
    await sam.recipes.setVisibility([id], RecipeVisibility.private);
    await sam.sync.syncNow();
    await sam.social.sendPost(PostDraft(), recipeId: id);
    final p = (await jo.social.posts()).single;
    expect((p.recipeTitle, p.recipe, p.recipeId), ('Secret soup', null, null));
  });

  test('sent again after a lost answer it is there once; given up, the '
      'photo goes again', () async {
    final id = await sam.recipe('Tea');
    final draft = PostDraft();
    server.offline = true;
    await expectLater(
      sam.social.sendPost(draft, recipeId: id, photos: [photo]),
      says("You're offline."),
    );
    server.offline = false;
    await sam.social.sendPost(draft, recipeId: id, photos: [photo]);
    await sam.social.sendPost(draft, recipeId: id, photos: [photo], text: 'hm');
    expect(server.photoUploads, hasLength(1));
    expect((await sam.social.posts()).single.text, 'hm');

    final refused = PostDraft();
    await expectLater(
      sam.social.sendPost(
        refused,
        recipeId: id,
        photos: [photo],
        text: 'x' * 1001,
      ),
      says('A post can have up to 1,000 characters.'),
    );
    expect(server.photos, hasLength(2));
    await sam.social.dropPost(refused);
    expect(server.photos, hasLength(1));
    // Another photo for the same post: the first one goes.
    await sam.social.sendPost(
      draft,
      recipeId: id,
      photos: [
        (bytes: Uint8List.fromList([9]), extension: '.png'),
      ],
    );
    expect(server.photos.values.single, [9]);
    expect(server.photos.keys.single, endsWith('.png'));
  });

  test('several photos: in their order, only the changed ones go up or away; '
      'friends open each', () async {
    final id = await sam.recipe('Tea');
    final draft = PostDraft();
    final a = other(1), b = other(2), c = other(3);
    server.refusePosts = true;
    await expectLater(
      sam.social.sendPost(draft, recipeId: id, photos: [a, b]),
      throwsA(isA<SocialException>()),
    );
    expect(server.photoUploads, hasLength(2));
    server.refusePosts = false;
    // One taken out, another added in front.
    final sent = await sam.social.sendPost(draft, recipeId: id, photos: [c, b]);
    expect(server.photoUploads, hasLength(3));
    expect(server.photos.keys, unorderedEquals(sent.photos));

    final forBen = (await ben.social.posts()).single;
    expect(
      [
        for (final p in forBen.photos)
          (await ben.backend.downloadPhoto(p))!.single,
      ],
      [3, 2],
    );
    await jo.social.remove('p-sam');
    expect(await jo.backend.downloadPhoto(sent.photos.last), isNull);
  });

  test('one of several photos refused: it says which, and the others go '
      'again when the post is given up', () async {
    final id = await sam.recipe('Tea');
    final draft = PostDraft();
    // Over the bucket's limit.
    final PostPhoto huge = (bytes: Uint8List(10485761), extension: '.jpg');
    await expectLater(
      sam.social.sendPost(
        draft,
        recipeId: id,
        photos: [other(1), huge, other(3)],
      ),
      says("Photo 2 can't be sent. Try another."),
    );
    expect(server.posts, isEmpty);
    expect(server.photos, hasLength(2));
    await sam.social.dropPost(draft);
    expect(server.photos, isEmpty);
  });

  test('likes and comments on a post; its author may delete any, with undo; '
      'a removed post goes, and its photo later', () async {
    final id = await sam.recipe('Tea');
    final post = await sam.social.sendPost(
      PostDraft(),
      recipeId: id,
      photos: [photo, other(7)],
    );
    final likes = await ben.social.likePost(post.id, on: true);
    expect((likes.count, likes.mine), (1, true));
    await expectLater(
      sam.social.likePost(post.id, on: true),
      throwsA(isA<SocialException>()),
    );
    await jo.social.addComment(post.place, 'yum', id: 'c-jo');
    // Jo and Ben don't know each other: Ben is counted, not named.
    final forJo = await jo.social.openPost(post.id);
    expect(forJo.likes.count, 1);
    expect(forJo.likes.friends, isEmpty);
    expect(forJo.comments, 1);
    expect((await sam.social.comments(post.place)).single.canDelete, isTrue);
    expect((await ben.social.comments(post.place)).single.canDelete, isFalse);
    expect(
      (await sam.social.activity()).lines
          .where((a) => a.postId == post.id)
          .map((a) => a.kind),
      unorderedEquals([ActivityKind.comment, ActivityKind.likes]),
    );
    await sam.social.removeComment('c-jo');
    await sam.social.restoreComment('c-jo');

    await sam.social.removePost(post.id);
    expect(await ben.social.posts(), isEmpty);
    await expectLater(ben.social.openPost(post.id), says('This post is gone.'));
    await sam.social.restorePost(post.id);
    expect(await ben.social.posts(), hasLength(1));

    await sam.social.removePost(post.id);
    server.oldRemoval = true;
    // The app's next start.
    await SocialRepository(sam.db, sam.backend, sam.sync).posts();
    await pumpEventQueue();
    expect(server.photos, isEmpty);
    expect(server.posts, isEmpty);
  });

  test('people you may know: friends of friends first; private only with a '
      'friend in common; not once asked', () async {
    server.addProfile('p-al', 'user-al', 'Al Open');
    server.addProfile('p-di', 'user-di', 'Di Private');
    await server.as('user-di').rpc('set_account_private', {'p_private': true});
    await jo.social.setPrivate(true);
    List<(String, int)> seen(List<MaybeFriend> people) => [
      for (final p in people) (p.person.name, p.inCommon),
    ];
    expect(seen(await ben.social.peopleYouMayKnow()), [
      ('Jo Park', 1),
      ('Al Open', 0),
    ]);
    await ben.social.request('p-jo');
    expect(seen(await ben.social.peopleYouMayKnow()), [('Al Open', 0)]);
  });

  test('looking at the bell clears kinds this app does not know', () async {
    await ben.social.markActivitySeen(DateTime.utc(2000));
    final page = await ben.social.activity();
    expect(page.newest, page.lines.first.at);
    expect(page.anyNew, isTrue);
    await ben.social.markActivitySeen(page.newest!);
    expect(await ben.social.activityCount(), 0);
  });
}
