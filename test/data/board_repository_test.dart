import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/boards/boards.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';

import '../fake_boards.dart';
import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Discussion boards (5f) with several phones on the fake server, whose
/// rules are the real one's (`supabase/checks/boards_rls.sql`).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late Phone ben, sam;
  late BoardRepository bens, sams;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    await ben.signIn('Ben Ito');
    await sam.signIn('Sam Lee');
    bens = BoardRepository(server.as('u-ben'), userId: () async => 'u-ben');
    sams = BoardRepository(server.as('u-sam'));
  });
  tearDown(() async {
    await ben.close();
    await sam.close();
  });

  Matcher says(String message, {bool offline = false}) => throwsA(
    isA<SocialException>()
        .having((e) => e.message, 'message', message)
        .having((e) => e.offline, 'offline', offline),
  );

  test('sent again with other words after the answer got lost, the new '
      'words count', () async {
    await bens.addPost('p1', boardId: FakeBoards.questions, title: 'Rice');
    final post = await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Mushy rice?',
      text: 'Help ',
    );
    expect((post.title, post.text), ('Mushy rice?', 'Help'));
    await bens.addReply('r1', postId: 'p1', text: 'Rinse');
    final reply = await bens.addReply('r1', postId: 'p1', text: 'Rinse it');
    expect(reply.text, 'Rinse it');
    final thread = await sams.thread('p1');
    expect(thread.post.title, 'Mushy rice?');
    expect(thread.replies.single.text, 'Rinse it');
    // The same words again change nothing.
    await bens.addPost('p2', boardId: FakeBoards.questions, title: ' A  b ');
    final same = await bens.addPost(
      'p2',
      boardId: FakeBoards.questions,
      title: ' A  b ',
    );
    expect((same.title, same.edited), ('A b', false));
  });

  test('a post and its answers, as the other one sees them', () async {
    await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: ' Mushy  rice? ',
      text: 'Help',
    );
    // The answer got lost and the phone sent it again.
    await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Mushy rice?',
      text: 'Help',
    );
    final page = await sams.feed();
    expect(page.posts, hasLength(1));
    final post = page.posts.single;
    expect(post.title, 'Mushy rice?');
    expect(post.boardName, 'Questions');
    expect(post.author!.label, '@benito');
    expect((post.mine, post.canRemove, post.edited), (false, false, false));

    await sams.addReply('r1', postId: 'p1', text: 'Rinse it');
    await bens.addReply('r2', postId: 'p1', parentId: 'r1', text: 'Thanks');
    final thread = await sams.thread('p1');
    expect(thread.post.replies, 2);
    expect(
      [for (final r in thread.replies) (r.text, r.parentId, r.mine)],
      [('Rinse it', null, true), ('Thanks', 'r1', false)],
    );

    expect(await bens.voteReply('r1', 1), const BoardVotes(score: 1, mine: 1));
    expect(
      (await sams.thread('p1')).replies.first.votes,
      const BoardVotes(score: 1),
    );
    await expectLater(
      sams.voteReply('r1', 1),
      says("You can't vote on your own."),
    );
  });

  test('a recipe with a post: only who may open it learns which', () async {
    final chili = await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.sync.syncNow();
    await bens.addPost(
      'p1',
      boardId: FakeBoards.general,
      title: 'Too dry',
      recipeId: chili,
    );
    expect((await sams.feed()).posts.single.recipe!.recipe!.title, 'Chili');

    await ben.recipes.setVisibility([chili], RecipeVisibility.friends);
    await ben.sync.syncNow();
    final seen = (await sams.feed()).posts.single;
    expect(seen.recipe!.recipe, isNull);
    expect(seen.recipeId, isNull);
    // Ben can still edit the post and keep it.
    expect((await bens.thread('p1')).post.recipeId, chili);
  });

  test('who may take what down, and put it back', () async {
    await bens.createBoard('fryer', name: 'Air fryer');
    await sams.addPost('p1', boardId: 'fryer', title: 'Rude');
    await sams.addPost('p2', boardId: FakeBoards.general, title: 'Fine');

    // Ben made the board: only there.
    expect((await bens.feed(board: 'fryer')).posts.single.canRemove, isTrue);
    await bens.removePost('p1');
    await expectLater(sams.thread('p1'), says('This post is gone.'));
    await expectLater(sams.restorePost('p1'), says('This post is gone.'));
    await expectLater(
      bens.removePost('p2'),
      says("That's not yours to change."),
    );
    await bens.restorePost('p1');
    expect((await sams.feed()).posts, hasLength(2));

    // An admin, anywhere.
    server.boards.admins.add('p-ben');
    await bens.removePost('p2');
    expect((await sams.feed()).posts, hasLength(1));
  });

  test('boards: names are taken once, hiding is your own, deleting takes '
      'the posts along', () async {
    await bens.createBoard('fryer', name: 'Air fryer', about: 'Crispy');
    await expectLater(
      sams.createBoard('b2', name: 'AIRFRYER'),
      says("There's already a board with that name."),
    );
    await expectLater(
      sams.updateBoard('fryer', name: 'Mine'),
      says("That's not yours to change."),
    );
    await sams.addPost('p1', boardId: 'fryer', title: 'Fries');

    await sams.hideBoard('fryer', on: true);
    expect((await sams.feed()).posts, isEmpty);
    expect((await sams.feed(board: 'fryer')).posts, hasLength(1));
    expect((await bens.feed()).posts, hasLength(1));
    expect((await sams.boards()).last.hidden, isTrue);

    await bens.deleteBoard('fryer');
    expect((await bens.feed()).posts, isEmpty);
    expect(await sams.boards(), hasLength(2));
    await bens.restoreBoard('fryer');
    expect((await bens.feed()).posts, hasLength(1));
  });

  test('sorting, searching and the next page', () async {
    for (var i = 0; i < 32; i++) {
      await bens.addPost('p$i', boardId: FakeBoards.general, title: 'Post $i');
    }
    await sams.addReply('r', postId: 'p3', text: 'Salt it early');
    await sams.votePost('p5', 1);
    Future<String> first(BoardSort sort) async =>
        (await sams.feed(sort: sort)).posts.first.id;
    expect(await first(BoardSort.active), 'p3');
    expect(await first(BoardSort.newest), 'p31');
    expect(await first(BoardSort.top), 'p5');
    expect((await sams.feed(query: ' SALT ')).posts.single.id, 'p3');

    final one = await sams.feed(sort: BoardSort.newest);
    expect((one.posts.length, one.more), (30, true));
    final all = one.followedBy(
      await sams.feed(sort: BoardSort.newest, offset: one.posts.length),
    );
    expect((all.posts.length, all.more), (32, false));
  });

  BoardPhoto photo(int n, {String extension = '.jpg'}) =>
      BoardPhoto.picked((bytes: Uint8List.fromList([n]), extension: extension));
  Future<Uint8List?> seen(String path) =>
      server.as('u-sam').downloadPhoto(path);

  test('photos go up in their order, and everyone sees them until the post '
      'is taken down', () async {
    final post = await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Is this done?',
      photos: [
        photo(1),
        photo(2, extension: '.png'),
      ],
    );
    expect(post.photos, hasLength(2));
    expect(post.photos.last, matches(r'^u-ben/[0-9a-f-]{36}\.png$'));
    // Sam and Ben aren't friends.
    expect((await sams.feed()).posts.single.photos, post.photos);
    expect(await seen(post.photos.first), [1]);
    expect(await seen(post.photos.last), [2]);
    await bens.removePost('p1');
    expect(await seen(post.photos.first), isNull);
    await bens.restorePost('p1');
    expect(await seen(post.photos.first), [1]);
  });

  test('changing a post: the photos left stay, one taken off is deleted, a '
      'new one goes up', () async {
    final post = await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Bread',
      photos: [photo(1), photo(2)],
    );
    final [first, second] = post.photos;
    final edited = await bens.editPost(
      'p1',
      title: 'Bread',
      photos: [BoardPhoto.sent(second), photo(3)],
      had: post.photos,
    );
    await pumpEventQueue();
    expect(edited.edited, isTrue);
    expect(edited.photos.first, second);
    expect(await seen(edited.photos.last), [3]);
    expect(server.photos.keys, unorderedEquals(edited.photos));
    expect(server.photos.keys, isNot(contains(first)));
    expect(server.photoUploads, hasLength(3));
  });

  test('sent again after the answer got lost: no photo goes up twice, and '
      'one taken off meanwhile is deleted', () async {
    final a = photo(1), b = photo(2);
    server.loseAnswerTo = 'add_board_post';
    await expectLater(
      bens.addPost(
        'p1',
        boardId: FakeBoards.questions,
        title: 'Bread',
        photos: [a, b],
      ),
      says("You're offline.", offline: true),
    );
    // The post may be there with them: throwing it away leaves the files.
    await bens.dropPhotos([a, b]);
    expect(server.photos, hasLength(2));
    final post = await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Bread',
      photos: [b],
    );
    await pumpEventQueue();
    expect(post.photos, [b.remote]);
    expect(server.photoUploads, hasLength(2));
    expect(server.photos.keys, [b.remote]);
  });

  test('a post the server refuses: thrown away, its photos go too', () async {
    final a = photo(1);
    await expectLater(
      bens.addPost('p1', boardId: 'gone', title: 'Bread', photos: [a]),
      says('This board is gone.'),
    );
    expect(server.photos, hasLength(1));
    await bens.dropPhotos([a]);
    expect(server.photos, isEmpty);
    // Wanted after all: it goes up again.
    await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Bread',
      photos: [a],
    );
    expect(await seen(a.remote!), [1]);
  });

  test('a photo that can\'t be sent says which; the others aren\'t sent '
      'twice', () async {
    final good = photo(1);
    final huge = BoardPhoto.picked((
      bytes: Uint8List(10485761),
      extension: '.jpg',
    ));
    await expectLater(
      bens.addPost(
        'p1',
        boardId: FakeBoards.questions,
        title: 'Bread',
        photos: [good, huge],
      ),
      says("Photo 2 can't be sent. Try another."),
    );
    expect(server.boards.posts, isEmpty);
    await bens.addPost(
      'p1',
      boardId: FakeBoards.questions,
      title: 'Bread',
      photos: [good],
    );
    expect(server.photoUploads, hasLength(1));
  });

  test(
    'photos of a post long gone are deleted, once, at the next start',
    () async {
      final post = await bens.addPost(
        'p1',
        boardId: FakeBoards.questions,
        title: 'Bread',
        photos: [photo(1)],
      );
      await bens.removePost('p1');
      await bens.boards();
      await pumpEventQueue();
      // Undo may still come.
      expect(server.photos.keys, post.photos);
      server.boards.longGone.add('p1');
      // Not by someone else's phone.
      await sams.boards();
      await pumpEventQueue();
      expect(server.photos.keys, post.photos);
      await BoardRepository(server.as('u-ben')).boards();
      await pumpEventQueue();
      expect(server.photos, isEmpty);
      expect(server.boards.posts['p1']!['photos'], isEmpty);
    },
  );

  test('offline says so, and nothing is posted', () async {
    server.offline = true;
    await expectLater(
      bens.addPost('p1', boardId: FakeBoards.general, title: 'Hi'),
      says("You're offline.", offline: true),
    );
    server.offline = false;
    expect((await bens.feed()).posts, isEmpty);
  });
}
