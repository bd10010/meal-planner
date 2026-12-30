import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/boards/boards.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/boards/board_parts.dart';
import 'package:meal_planner/features/library/post_photos.dart';

import '../fake_account_backend.dart';
import '../fake_boards.dart';
import '../fake_sync_server.dart';
import '../helpers.dart';
import '../sync_phone.dart';

/// The Boards tab, a post's page and writing (5f, D-320, D-322), through
/// the real app: the phone is Sam's; Ben and Jo are on the same fake
/// server.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late BoardRepository bens, jos;
  late AppDatabase db;
  late String pancakes;

  /// How many photos the gallery gives, whatever it's asked for, and the
  /// limits it was asked to keep to.
  late int picked;
  late List<int> limits;

  /// How far the phone's clock is ahead.
  late Duration later;

  /// Sam's phone, on the Boards tab. Ben asked about rice in Questions.
  Future<void> pumpSam(
    WidgetTester tester, {
    bool signedIn = true,
    bool post = true,
  }) async {
    later = Duration.zero;
    picked = 1;
    limits = [];
    server = FakeSyncServer()
      ..addProfile('p-sam', 'user-sam', 'Sam Lee')
      ..addProfile('p-ben', 'user-ben', 'Ben Ito')
      ..addProfile('p-jo', 'user-jo', 'Jo Park');
    bens = BoardRepository(server.as('user-ben'));
    jos = BoardRepository(server.as('user-jo'));
    if (post) {
      await bens.addPost(
        'rice',
        boardId: FakeBoards.questions,
        title: 'Why is my rice always mushy?',
        text: 'I follow the bag, see https://rice.org/how',
      );
    }
    final account = FakeAccountBackend(next: sam)
      ..profiles['user-sam'] = const RemoteProfile(
        id: 'p-sam',
        userId: 'user-sam',
        displayName: 'Sam Lee',
      );
    db = testDatabase();
    pancakes = await addRecipe(db, 'Pancakes');
    if (signedIn) await AccountRepository(db, account).signIn();
    await pumpApp(
      tester,
      db: db,
      overrides: [
        accountBackendProvider.overrideWithValue(account),
        syncBackendProvider.overrideWithValue(server.as('user-sam')),
        clockProvider.overrideWithValue(() => DateTime.now().add(later)),
        postPhotoPickerProvider.overrideWithValue((_, {required max}) async {
          limits.add(max);
          return [
            for (var i = 0; i < picked; i++)
              (bytes: Uint8List.fromList(_dot), extension: '.png'),
          ];
        }),
      ],
    );
    await settle(tester);
    await tester.tap(navTab('Boards'));
    await settle(tester);
  }

  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);
  Finder postButton() => find.widgetWithText(FilledButton, 'Post');

  /// The votes, as a screen reader says them.
  Finder score(int n) => find.byWidgetPredicate(
    (w) => w is Text && w.semanticsLabel == 'Score $n',
  );

  bool enabled(WidgetTester tester, Finder button) =>
      tester.widget<FilledButton>(button).onPressed != null;

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> openRice(WidgetTester tester) =>
      tapAndSettle(tester, find.text('Why is my rice always mushy?'));

  /// The order [texts] are in on the screen, top first.
  List<String> inOrder(WidgetTester tester, List<String> texts) =>
      [...texts]..sort(
        (a, b) => tester
            .getTopLeft(richText(a))
            .dy
            .compareTo(tester.getTopLeft(richText(b)).dy),
      );

  testWidgets('signed out it says what boards are, without "+ Post"; signing '
      'in shows the posts', (tester) async {
    await pumpSam(tester, signedIn: false);
    expect(find.text('Talk about cooking'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tapAndSettle(tester, find.text('Continue with Google'));
    expect(find.text('Why is my rice always mushy?'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('it opens on every board, with who wrote it and where; a chip '
      'shows one board, with its line', (tester) async {
    await pumpSam(tester);
    await jos.addPost('soup', boardId: FakeBoards.general, title: 'Soup day');
    await tester.drag(
      find.text('Why is my rice always mushy?'),
      const Offset(0, 400),
    );
    await settle(tester);
    expect(find.text('Soup day'), findsOneWidget);
    expect(find.textContaining('Questions · @benito'), findsOneWidget);

    await tapAndSettle(tester, chip('Questions'));
    expect(find.text('Soup day'), findsNothing);
    expect(find.text('Ask anything about cooking'), findsOneWidget);
    // Its name is on the chip; the tiles don't say it again.
    expect(find.textContaining('Questions · @benito'), findsNothing);
    // Again: back to All.
    await tapAndSettle(tester, chip('Questions'));
    expect(find.text('Soup day'), findsOneWidget);
  });

  testWidgets('a vote shows at once, on the post too, and is put back when '
      'the server can\'t be reached', (tester) async {
    await pumpSam(tester);
    await tester.tap(find.byTooltip('Vote up'));
    await tester.pumpAndSettle();
    expect(server.boards.votes, {('rice', 'p-sam'): 1});
    expect(find.byTooltip('Take back your vote'), findsOneWidget);
    await openRice(tester);
    expect(find.byTooltip('Take back your vote'), findsOneWidget);
    expect(score(1), findsOneWidget);

    server.offline = true;
    await tester.tap(find.byTooltip('Vote down'));
    await tester.pumpAndSettle();
    expect(find.text("You're offline."), findsOneWidget);
    expect(score(1), findsOneWidget);
    expect(server.boards.votes, {('rice', 'p-sam'): 1});
  });

  testWidgets('your own post has a score and no buttons', (tester) async {
    await pumpSam(tester, post: false);
    await BoardRepository(
      server.as('user-sam'),
    ).addPost('mine', boardId: FakeBoards.general, title: 'Hello');
    await tapAndSettle(tester, chip('General'));
    expect(find.text('Hello'), findsOneWidget);
    expect(find.byTooltip('Vote up'), findsNothing);
    expect(score(0), findsOneWidget);
  });

  testWidgets('writing a post: said once who reads it, needs a title, a '
      'recipe goes along, and it opens', (tester) async {
    await pumpSam(tester);
    await tapAndSettle(tester, chip('General'));
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    expect(find.textContaining('even if your account is private'), findsOne);
    expect(enabled(tester, postButton()), isFalse);
    // The board that was open.
    expect(find.text('General'), findsOneWidget);

    await tester.enterText(fieldLabelled('Title'), 'Best pan?');
    await tester.pumpAndSettle();
    expect(enabled(tester, postButton()), isTrue);
    await tapAndSettle(tester, find.text('Add a recipe'));
    await tapAndSettle(tester, find.text('Pancakes').last);
    expect(find.textContaining('Only you can open'), findsNothing);
    await tapAndSettle(tester, postButton());

    final post = server.boards.posts.values.last;
    expect(post['title'], 'Best pan?');
    expect(post['board'], FakeBoards.general);
    expect(post['recipe'], pancakes);
    expect(find.text('Your post is kept'), findsNothing);
    // On its page; back goes to the list, not to the empty form.
    expect(find.text('Write a reply'), findsOneWidget);
    expect(find.text('Your recipe', findRichText: true), findsWidgets);
    await pressBack(tester);
    await settle(tester);
    expect(find.text('Best pan?'), findsOneWidget);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    expect(find.text('Best pan?'), findsNothing);
    expect(
      find.textContaining('even if your account is private'),
      findsNothing,
    );
  });

  testWidgets('a recipe only you can see: it says so, and one tap shows it '
      'to everyone', (tester) async {
    await pumpSam(tester);
    await RecipeRepository(
      db,
    ).setVisibility([pancakes], RecipeVisibility.private);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    await tapAndSettle(tester, find.text('Add a recipe'));
    await tapAndSettle(tester, find.text('Pancakes').last);
    expect(find.textContaining('Only you can open'), findsOneWidget);
    await tapAndSettle(tester, find.text('Let everyone see it'));
    expect(find.textContaining('Only you can open'), findsNothing);
    expect(
      await tester.runAsync(
        () => RecipeRepository(db).visibilityOf([pancakes]),
      ),
      RecipeVisibility.public,
    );
  });

  testWidgets('offline, what you typed stays: on the page, and after going '
      'back; Throw away drops it', (tester) async {
    await pumpSam(tester);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    await tester.enterText(fieldLabelled('Title'), 'Best pan?');
    await tester.pumpAndSettle();
    server.offline = true;
    await tapAndSettle(tester, postButton());
    expect(find.textContaining('What you typed is still here'), findsOne);
    expect(find.text('Best pan?'), findsOneWidget);
    await pressBack(tester);
    expect(find.text('Your post is kept'), findsOneWidget);

    server.offline = false;
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    expect(find.text('Best pan?'), findsOneWidget);
    await pressBack(tester);
    await tapAndSettle(tester, find.text('Throw away'));
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    expect(find.text('Best pan?'), findsNothing);
    expect(server.boards.posts, hasLength(1));
  });

  Future<void> addPhotos(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tapAndSettle(tester, button);
    await tapAndSettle(tester, find.text('Choose from gallery'));
  }

  Finder pickedPhotos() => find.byType(PickedPhoto);

  testWidgets('photos: up to four, one taken out again; on the post you '
      'swipe through them and a tap shows one whole', (tester) async {
    await pumpSam(tester);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    await tester.enterText(fieldLabelled('Title'), 'Is this done?');
    picked = 3;
    await addPhotos(tester, find.text('Add photos'));
    await tapAndSettle(tester, find.byTooltip('Remove photo 1'));
    await tester.drag(pickedPhotos().last, const Offset(-300, 0));
    await tester.pumpAndSettle();
    // A gallery that gives more than was asked for.
    await addPhotos(tester, find.bySemanticsLabel('Add more photos'));
    expect(limits, [4, 2]);
    expect(find.textContaining('the rest were left out'), findsOneWidget);
    expect(find.bySemanticsLabel('Add more photos'), findsNothing);
    expect(server.photoUploads, isEmpty);
    await tapAndSettle(tester, postButton());

    final post = server.boards.posts.values.last;
    expect(post['photos'], hasLength(4));
    expect(server.photos.keys, unorderedEquals(post['photos']! as List));
    expect(find.text('1/4'), findsOneWidget);
    await tester.drag(find.byType(PostPhotos), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/4'), findsOneWidget);
    await tester.tap(find.byType(PostPhotos));
    // Its wheel turns while the photo comes: nothing settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 of 4'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2/4'), findsOneWidget);
    await pressBack(tester);
    await settle(tester);
    // In the list: the first one, and how many.
    expect(find.bySemanticsLabel(RegExp('4 photos')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline, the photos stay with the post; thrown away, those '
      'that went up are deleted', (tester) async {
    await pumpSam(tester);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    await addPhotos(tester, find.text('Add photos'));
    // A photo alone is worth keeping.
    await pressBack(tester);
    expect(find.text('Your post is kept'), findsOneWidget);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    expect(pickedPhotos(), findsOneWidget);

    await tester.enterText(fieldLabelled('Title'), 'Is this done?');
    await tester.pumpAndSettle();
    server.offline = true;
    await tapAndSettle(tester, postButton());
    expect(find.textContaining("You're offline."), findsOneWidget);
    expect(pickedPhotos(), findsOneWidget);
    server.offline = false;
    // The board went meanwhile: the photo is up, the post isn't.
    server.boards.boards[FakeBoards.questions]!['deleted_by'] = 'p-ben';
    await tapAndSettle(tester, postButton());
    expect(find.textContaining('This board is gone.'), findsOneWidget);
    expect(server.photos, hasLength(1));
    await pressBack(tester);
    await tapAndSettle(tester, find.text('Throw away'));
    expect(server.photos, isEmpty);
    expect(server.boards.posts, hasLength(1));
  });

  testWidgets('editing: the photos are there, one goes, and nothing is asked '
      'when nothing changed', (tester) async {
    await pumpSam(tester, post: false);
    final mine =
        await BoardRepository(
          server.as('user-sam'),
          userId: () async => 'user-sam',
        ).addPost(
          'mine',
          boardId: FakeBoards.general,
          title: 'Bread',
          photos: [
            for (var i = 0; i < 2; i++)
              BoardPhoto.picked((
                bytes: Uint8List.fromList(_dot),
                extension: '.png',
              )),
          ],
        );
    await tapAndSettle(tester, chip('General'));
    await tapAndSettle(tester, find.text('Bread'));
    Future<void> edit() async {
      await tapAndSettle(tester, find.byType(PopupMenuButton<VoidCallback>));
      await tapAndSettle(tester, find.text('Edit'));
    }

    await edit();
    expect(find.byTooltip('Remove photo 2'), findsOneWidget);
    await pressBack(tester);
    expect(find.text('Your changes are kept'), findsNothing);
    await edit();
    await tapAndSettle(tester, find.byTooltip('Remove photo 1'));
    await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(server.boards.posts['mine']!['photos'], [mine.photos.last]);
    expect(server.photos.keys, [mine.photos.last]);
    // One left: no number on it.
    expect(find.byType(PostPhotos), findsOneWidget);
    expect(find.text('1/2'), findsNothing);
  });

  testWidgets('replies: best first, one under the other; yours goes under '
      'what it answers, and the list counts it', (tester) async {
    await pumpSam(tester);
    await jos.addReply('r1', postId: 'rice', text: 'Less water');
    await jos.addReply('r2', postId: 'rice', text: 'Rinse it');
    await bens.voteReply('r2', 1);
    await openRice(tester);
    expect(inOrder(tester, ['Less water', 'Rinse it']), [
      'Rinse it',
      'Less water',
    ]);

    await tapAndSettle(tester, find.widgetWithText(TextButton, 'Reply').first);
    expect(find.text('Reply to @jopark'), findsOneWidget);
    expect(enabled(tester, postButton()), isFalse);
    await tester.enterText(fieldWithHint('Your reply'), 'How long?');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, postButton());
    expect(find.text('Reply posted'), findsOneWidget);
    expect(inOrder(tester, ['Less water', 'Rinse it', 'How long?']), [
      'Rinse it',
      'How long?',
      'Less water',
    ]);
    expect(
      tester.getTopLeft(richText('How long?')).dx,
      greaterThan(tester.getTopLeft(richText('Rinse it')).dx),
    );
    await pressBack(tester);
    await settle(tester);
    expect(find.text('3 replies'), findsOneWidget);
  });

  testWidgets('a reply that can\'t be sent stays in its sheet, and is there '
      'again after closing it', (tester) async {
    await pumpSam(tester);
    await openRice(tester);
    await tapAndSettle(tester, find.text('Write a reply'));
    await tester.enterText(fieldWithHint('Your reply'), 'Less water');
    await tester.pumpAndSettle();
    server.offline = true;
    await tapAndSettle(tester, postButton());
    expect(find.text("You're offline."), findsOneWidget);
    await pressBack(tester);
    server.offline = false;
    await tapAndSettle(tester, find.text('Write a reply'));
    expect(find.text('Less water'), findsOneWidget);
    await tapAndSettle(tester, postButton());
    expect(server.boards.replies.values.single['body'], 'Less water');
  });

  testWidgets('the side line folds a reply with all under it; one voted far '
      'down starts folded', (tester) async {
    await pumpSam(tester);
    await jos.addReply('r1', postId: 'rice', text: 'Rinse it');
    await bens.addReply('r2', postId: 'rice', parentId: 'r1', text: 'Thanks');
    await jos.addReply('bad', postId: 'rice', text: 'Buy my book');
    for (var i = 0; i < 4; i++) {
      server.boards.votes[('bad', 'p-$i')] = -1;
    }
    await openRice(tester);
    expect(richText('Buy my book'), findsNothing);
    expect(find.textContaining('voted down'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Fold this reply').first);
    await tester.pumpAndSettle();
    expect(richText('Rinse it'), findsNothing);
    expect(richText('Thanks'), findsNothing);
    expect(find.text('@jopark · 1 reply · tap to open'), findsOneWidget);
    await tester.tap(find.text('@jopark · 1 reply · tap to open'));
    await tester.pumpAndSettle();
    expect(richText('Thanks'), findsOneWidget);

    await tester.tap(find.textContaining('voted down'));
    await tester.pumpAndSettle();
    expect(richText('Buy my book'), findsOneWidget);
  });

  testWidgets('editing and deleting your own post, with Undo from the list', (
    tester,
  ) async {
    await pumpSam(tester, post: false);
    await BoardRepository(
      server.as('user-sam'),
    ).addPost('mine', boardId: FakeBoards.general, title: 'Hello');
    await tapAndSettle(tester, chip('General'));
    await tapAndSettle(tester, find.text('Hello'));
    await tapAndSettle(tester, find.byTooltip('Show menu'));
    await tapAndSettle(tester, find.text('Edit'));
    await tester.enterText(fieldLabelled('Title'), 'Hello all');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Hello all'), findsOneWidget);
    expect(find.textContaining('edited'), findsOneWidget);
    expect(find.text('Your changes are kept'), findsNothing);

    await tapAndSettle(tester, find.byTooltip('Show menu'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Post deleted'), findsOneWidget);
    expect(find.text('No posts here yet'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect(find.text('Hello all'), findsOneWidget);
  });

  testWidgets('someone else\'s post has no menu; whoever looks after the '
      'boards can take it down', (tester) async {
    await pumpSam(tester);
    await jos.addReply('r1', postId: 'rice', text: 'Rude words');
    await openRice(tester);
    expect(find.byTooltip('Show menu'), findsNothing);
    await pressBack(tester);

    server.boards.admins.add('p-sam');
    await openRice(tester);
    expect(find.byTooltip('Show menu'), findsNWidgets(2));
    await tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byTooltip('Show menu'),
      ),
    );
    expect(find.text('Edit'), findsNothing);
    await tester.tap(find.text('Take down'));
    await tester.pumpAndSettle();
    expect(find.text('Reply taken down'), findsOneWidget);
    expect(richText('Rude words'), findsNothing);
    await tapAndSettle(tester, find.text('Undo'));
    expect(richText('Rude words'), findsOneWidget);
  });

  testWidgets('making a board opens it; a taken name says so in the sheet; '
      'deleting it asks, and has Undo', (tester) async {
    await pumpSam(tester);
    // The test font is wide: the chips run off the screen.
    await tester.drag(chip('Questions'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byTooltip('Make a board'));
    await tester.enterText(fieldLabelled('Name'), 'questions');
    await tapAndSettle(tester, find.text('Make it'));
    expect(find.text("There's already a board with that name."), findsOne);
    await tester.enterText(fieldLabelled('Name'), 'Air fryer');
    await tapAndSettle(tester, find.text('Make it'));
    expect(tester.widget<ChoiceChip>(chip('Air fryer')).selected, isTrue);
    expect(find.text('No posts here yet'), findsOneWidget);

    await tapAndSettle(tester, find.byTooltip('About this board'));
    await tapAndSettle(tester, find.text('Delete board'));
    expect(find.text('Delete Air fryer?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(chip('Air fryer'), findsNothing);
    expect(find.text('Why is my rice always mushy?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    expect(chip('Air fryer'), findsOneWidget);
  });

  testWidgets('press and hold hides a board from All; "All boards" brings it '
      'back; someone else\'s can\'t be changed', (tester) async {
    await pumpSam(tester);
    await tester.longPress(chip('Questions'));
    await tester.pumpAndSettle();
    expect(find.text('Delete board'), findsNothing);
    await tester.tap(find.text('Hide from All'));
    await tester.pumpAndSettle();
    expect(chip('Questions'), findsNothing);
    expect(find.text('Why is my rice always mushy?'), findsNothing);

    await tapAndSettle(tester, find.byTooltip('All boards'));
    expect(find.textContaining('hidden'), findsWidgets);
    await tapAndSettle(tester, find.byTooltip('Show in All'));
    await pressBack(tester);
    await settle(tester);
    expect(find.text('Why is my rice always mushy?'), findsOneWidget);
  });

  testWidgets('search finds words in replies; back closes the search, then '
      'goes to Plan', (tester) async {
    await pumpSam(tester);
    await jos.addReply('r1', postId: 'rice', text: 'Try basmati');
    await jos.addPost('soup', boardId: FakeBoards.general, title: 'Soup day');
    await tapAndSettle(tester, find.text('Search posts and boards'));
    await tester.enterText(fieldWithHint('Search posts'), 'basmati');
    await settle(tester);
    expect(find.text('Why is my rice always mushy?'), findsOneWidget);
    expect(find.text('Soup day'), findsNothing);
    await tester.enterText(fieldWithHint('Search posts'), 'zebra');
    await settle(tester);
    expect(find.text('Nothing found'), findsOneWidget);

    await pressBack(tester);
    await settle(tester);
    expect(fieldWithHint('Search posts'), findsNothing);
    expect(find.text('Soup day'), findsOneWidget);
    await pressBack(tester);
    expect(find.text('Soup day'), findsNothing);
  });

  /// Ben's boards: Board 1 to Board 9, Air fryer and Air plants.
  Future<void> manyBoards() async {
    for (var i = 1; i <= 9; i++) {
      await bens.createBoard('b$i', name: 'Board $i', about: '');
    }
    await bens.createBoard('air', name: 'Air fryer', about: 'Crispy things');
    await bens.createBoard('plants', name: 'Air plants', about: '');
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester.drag(
      find.text('Why is my rice always mushy?'),
      const Offset(0, 400),
    );
    await settle(tester);
  }

  testWidgets('many boards: six chips and how many more; one found in the '
      'list opens and keeps a chip', (tester) async {
    await pumpSam(tester);
    await manyBoards();
    await pullDown(tester);
    expect(find.byType(ChoiceChip), findsNWidgets(1 + boardChips));
    expect(chip('Air plants'), findsNothing);
    await tester.ensureVisible(find.text('7 more'));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('7 more'));
    await tester.enterText(fieldWithHint('Find a board'), 'plan');
    await tester.pumpAndSettle();
    expect(find.text('Air fryer'), findsNothing);
    await tapAndSettle(tester, find.text('Air plants'));
    expect(tester.widget<ChoiceChip>(chip('Air plants')).selected, isTrue);
    // In sight, though the chips run off the screen.
    expect(chip('Air plants').hitTestable(), findsOneWidget);
    // Back on All it still has its chip.
    await tapAndSettle(tester, chip('Air plants'));
    expect(chip('Air plants'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(1 + boardChips));
  });

  testWidgets('search finds boards too, above the posts; a tap opens one and '
      'ends the search', (tester) async {
    await pumpSam(tester);
    await manyBoards();
    await jos.addPost('crisp', boardId: 'air', title: 'Fryer chips');
    await pullDown(tester);
    await tapAndSettle(tester, find.text('Search posts and boards'));
    await tester.enterText(fieldWithHint('Search posts'), 'fryer');
    await settle(tester);
    expect(find.text('Crispy things · 1 post'), findsOneWidget);
    expect(find.text('Fryer chips'), findsOneWidget);

    await tester.enterText(fieldWithHint('Search posts'), 'board');
    await settle(tester);
    expect(find.text('No posts found'), findsOneWidget);
    await tapAndSettle(tester, find.text('All 9 boards'));
    // The list has the same words in its box.
    expect(
      tester.widget<TextField>(fieldWithHint('Find a board')).controller?.text,
      'board',
    );
    await pressBack(tester);

    await tester.enterText(fieldWithHint('Search posts'), 'fryer');
    await settle(tester);
    await tapAndSettle(tester, find.text('Crispy things · 1 post'));
    expect(fieldWithHint('Search posts'), findsNothing);
    expect(tester.widget<ChoiceChip>(chip('Air fryer')).selected, isTrue);
    expect(find.text('Why is my rice always mushy?'), findsNothing);
    expect(find.text('Fryer chips'), findsOneWidget);
  });

  testWidgets('a board that isn\'t there can be made with the name you '
      'searched for', (tester) async {
    await pumpSam(tester);
    await tapAndSettle(tester, find.byTooltip('All boards'));
    await tester.enterText(fieldWithHint('Find a board'), 'Woks');
    await tester.pumpAndSettle();
    expect(find.text('No board found'), findsOneWidget);
    await tapAndSettle(tester, find.text('Make “Woks”'));
    await tapAndSettle(tester, find.text('Make it'));
    expect(tester.widget<ChoiceChip>(chip('Woks')).selected, isTrue);
  });

  testWidgets('a new post\'s board is picked from the same list', (
    tester,
  ) async {
    await pumpSam(tester);
    await manyBoards();
    await pullDown(tester);
    await tapAndSettle(tester, find.byType(FloatingActionButton));
    await tester.enterText(fieldLabelled('Title'), 'Best chips?');
    await tapAndSettle(tester, find.text('Questions'));
    expect(find.text('Make a board'), findsNothing);
    expect(find.byTooltip('Hide from All'), findsNothing);
    await tester.enterText(fieldWithHint('Find a board'), 'crispy');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Air fryer'));
    expect(find.text('Air fryer'), findsOneWidget);
    await tapAndSettle(tester, postButton());
    expect(server.boards.posts.values.last['board'], 'air');
  });

  testWidgets('offline from the start says so, and Try again gets them', (
    tester,
  ) async {
    await pumpSam(tester);
    server.offline = true;
    await tapAndSettle(tester, chip('General'));
    expect(find.text("You're offline"), findsOneWidget);
    expect(find.text('Boards need the internet.'), findsOneWidget);
    server.offline = false;
    await tapAndSettle(tester, find.text('Try again'));
    expect(find.text('No posts here yet'), findsOneWidget);
  });

  testWidgets('more than a page: the rest comes while scrolling, and stays '
      'after a refresh', (tester) async {
    await pumpSam(tester, post: false);
    for (var i = 1; i <= 35; i++) {
      await jos.addPost('n$i', boardId: FakeBoards.general, title: 'Post $i.');
    }
    await tapAndSettle(tester, chip('General'));
    await tester.scrollUntilVisible(
      find.text('Post 1.'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(find.text('Post 1.'), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Post 1.'));
    await tapAndSettle(tester, find.text('Write a reply'));
    await tester.enterText(fieldWithHint('Your reply'), 'Last one');
    await tester.pumpAndSettle();
    await tapAndSettle(tester, postButton());
    await pressBack(tester);
    await settle(tester);
    // It's first now that it was answered; the oldest is Post 2, still
    // where the list was.
    expect(find.text('Post 2.'), findsOneWidget);
  });

  testWidgets('pulling down shows the votes others gave since yours', (
    tester,
  ) async {
    await pumpSam(tester);
    await tester.tap(find.byTooltip('Vote up'));
    await tester.pumpAndSettle();
    await jos.votePost('rice', 1);
    expect(score(1), findsOneWidget);
    await tester.drag(
      find.text('Why is my rice always mushy?'),
      const Offset(0, 400),
    );
    await settle(tester);
    expect(score(2), findsOneWidget);
  });

  testWidgets('after five minutes, opening the tab or coming back to the '
      'app asks again by itself', (tester) async {
    await pumpSam(tester);
    await tester.tap(navTab('Plan'));
    await settle(tester);
    await jos.addPost('soup', boardId: FakeBoards.general, title: 'Soup day');
    later = const Duration(minutes: 6);
    await tester.tap(navTab('Boards'));
    await settle(tester);
    expect(find.text('Soup day'), findsOneWidget);

    await jos.addPost('eggs', boardId: FakeBoards.general, title: 'Egg day');
    Future<void> awayAndBack() async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    }

    await awayAndBack();
    expect(find.text('Egg day'), findsNothing);
    later = const Duration(minutes: 12);
    await awayAndBack();
    expect(find.text('Egg day'), findsOneWidget);
  });

  testWidgets('new posts are there on coming back to the tab and pulling '
      'down (L-305)', (tester) async {
    await pumpSam(tester);
    await tester.tap(navTab('Plan'));
    await settle(tester);
    await jos.addPost('soup', boardId: FakeBoards.general, title: 'Soup day');
    server.boards.boards[FakeBoards.general]!['about'] = 'New line';
    await tester.tap(navTab('Boards'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Why is my rice always mushy?'), findsOneWidget);
    await tester.drag(
      find.text('Why is my rice always mushy?'),
      const Offset(0, 400),
    );
    await settle(tester);
    expect(find.text('Soup day'), findsOneWidget);
  });

  testWidgets('"Ask about this recipe" starts a post with it', (tester) async {
    await pumpSam(tester);
    await openLibrary(tester);
    await settle(tester);
    await tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(TabBar),
        matching: find.text('My recipes'),
      ),
    );
    await tapAndSettle(tester, find.text('Pancakes'));
    await tapAndSettle(tester, find.byTooltip('Show menu'));
    await tapAndSettle(tester, find.text('Ask about this recipe'));
    expect(find.text('New post'), findsOneWidget);
    expect(find.byTooltip('Take the recipe off'), findsOneWidget);
    expect(find.text('Pancakes'), findsOneWidget);
  });

  testWidgets('the bookmark on a post\'s recipe saves it, and a second tap '
      'takes it back (D-400)', (tester) async {
    await pumpSam(tester);
    final ben = Phone(server, profileId: 'p-ben', userId: 'user-ben');
    addTearDown(() => ben.close());
    await tester.runAsync(() async {
      await ben.signIn('Ben Ito');
      await ben.recipe('Chili', lines: ['1 lb beef']);
      await ben.sync.syncNow();
    });
    server.boards.posts['rice']!['recipe'] = server
        .rows('recipes')
        .firstWhere((r) => r['title'] == 'Chili')['id'];
    await openRice(tester);
    await tapAndSettle(tester, find.byTooltip('Save to my recipes'));
    expect(find.text('Saved to your recipes'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Remove from my recipes'));
    expect(find.text('Removed from your recipes'), findsOneWidget);
    expect(find.byTooltip('Save to my recipes'), findsOneWidget);
  });

  testWidgets('a recipe you can\'t open says only that; a @name and an '
      'author open their page', (tester) async {
    await pumpSam(tester);
    server.boards.posts['rice']!['recipe'] = 'nobody-knows';
    await jos.addReply('r1', postId: 'rice', text: 'Ask @benito');
    await openRice(tester);
    expect(find.text("A recipe you can't open"), findsOneWidget);
    await tester.tapOnText(find.textRange.ofSubstring('@benito').last);
    await settle(tester);
    expect(find.text('Ben Ito'), findsWidgets);
  });

  testWidgets('a link opens in the browser', (tester) async {
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        opened.add((call.arguments as Map)['url']);
        return true;
      },
    );
    await pumpSam(tester);
    await openRice(tester);
    await tester.tapOnText(find.textRange.ofSubstring('https://rice.org/how'));
    await tester.pumpAndSettle();
    expect(opened, ['https://rice.org/how']);
  });

  testWidgets('large text and deep replies fit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSam(tester);
    String? parent;
    for (var i = 0; i < 8; i++) {
      await (i.isEven ? jos : bens).addReply(
        'd$i',
        postId: 'rice',
        parentId: parent,
        text: 'Level $i of a long talk about rice and water',
      );
      parent = 'd$i';
    }
    server.boards.admins.add('p-sam');
    expect(tester.takeException(), isNull);
    await openRice(tester);
    await tester.scrollUntilVisible(
      richText('Level 7 of a long talk about rice and water'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.takeException(), isNull);
    // Too deep to show by its place: it says who it answers.
    expect(find.textContaining('answers @'), findsWidgets);
    expect(find.byType(VoteButtons), findsWidgets);
  });
}

/// A 1×1 picture.
final _dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);
