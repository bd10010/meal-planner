import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/photos/remote_photos.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/recipes/recipe_draft.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/domain/sharing/social.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Friends and other people's recipes (5d, D-301, D-302), with several
/// phones on the fake server.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late FakeSyncServer server;
  late Phone ben, sam, jo;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    jo = Phone(server, profileId: 'p-jo', userId: 'u-jo');
    await ben.signIn('Ben Ito');
    await sam.signIn('Sam Lee');
    await jo.signIn('Jo Park');
  });
  tearDown(() async {
    for (final p in [ben, sam, jo]) {
      await p.close();
    }
  });

  Future<List<String>> forYou(Phone p) async => [
    for (final r in await p.social.forYou()) r.title,
  ];
  Future<void> befriend(Phone a, Phone b) async =>
      b.social.addByCode((await a.social.myFriends()).code);
  Matcher says(String message) => throwsA(
    isA<SocialException>().having((e) => e.message, 'message', message),
  );

  test("a new recipe is on everyone's Home; Friends is for friends; Only me "
      'is for nobody, and leaves nothing of itself on the server', () async {
    final chili = await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.sync.syncNow();
    expect(await forYou(jo), ['Chili']);

    await befriend(ben, sam);
    await ben.recipes.setVisibility([chili], RecipeVisibility.friends);
    await ben.sync.syncNow();
    expect(await forYou(sam), ['Chili']);
    expect(await forYou(jo), isEmpty);

    await ben.recipes.setVisibility([chili], RecipeVisibility.private);
    await ben.sync.syncNow();
    expect(await forYou(sam), isEmpty);
    final row = server.row('recipes', chili)!;
    expect('$row', isNot(contains('Chili')));
    expect('$row', isNot(contains('beef')));
    // Ben still has it, whole.
    expect((await ben.recipes.loadRecipe(chili))!.ingredients, hasLength(1));

    // Everyone again: it's back.
    await ben.recipes.setVisibility([chili], RecipeVisibility.public);
    await ben.sync.syncNow();
    expect(await forYou(jo), ['Chili']);
  });

  test("a recipe that never was anyone's to see never goes up", () async {
    await ben.recipes.saveRecipe(
      const RecipeDraft(title: 'Secret sauce'),
      visibility: RecipeVisibility.private,
    );
    await ben.sync.syncNow();
    expect(server.rows('recipes'), isEmpty);
  });

  test('a private account shows its recipes to friends alone, Everyone ones '
      'too, but can be found and asked', () async {
    await ben.recipe('Chili');
    await ben.sync.syncNow();
    await ben.social.setPrivate(true);
    await befriend(ben, sam);
    expect(await forYou(sam), ['Chili']);
    expect(await forYou(jo), isEmpty);
    expect(await jo.social.searchRecipes('chili'), isEmpty);

    final found = (await jo.social.searchPeople('ben')).single;
    expect(
      (found.name, found.isPrivate, found.canLook),
      ('Ben Ito', true, false),
    );
    expect((await jo.social.personPage('p-ben')).recipes, isEmpty);
    expect((await ben.social.myFriends()).isPrivate, isTrue);

    await ben.social.setPrivate(false);
    expect(await forYou(jo), ['Chili']);
  });

  test('a code makes you friends at once, also typed with a dash; a new code '
      'stops the old one; wrong ones say why', () async {
    final code = (await ben.social.myFriends()).code;
    final added = await sam.social.addByCode(
      '${code.substring(0, 4)}-${code.substring(4).toLowerCase()}',
    );
    expect((added.name, added.status), ('Ben Ito', FriendStatus.friend));
    expect((await ben.social.myFriends()).friends.single.name, 'Sam Lee');

    await ben.social.newCode();
    await expectLater(
      jo.social.addByCode(code),
      says('Nobody has that friend code.'),
    );
    await expectLater(
      ben.social.addByCode((await ben.social.myFriends()).code),
      says("That's your own code. Send it to a friend."),
    );
    // Sam is still a friend.
    expect((await ben.social.myFriends()).friends, hasLength(1));
  });

  test('people with one name have their own usernames; search finds them by '
      'it, and the exact one comes first (D-305)', () async {
    server
      ..addProfile('p-jo2', 'user-jo2', 'Jo Park')
      ..addProfile('p-ann', 'user-ann', 'Ann Jopark');
    List<String?> names(List<Person> found) => [
      for (final p in found) p.username,
    ];
    expect(names(await sam.social.searchPeople('jo park')), [
      'jopark',
      'jopark2',
    ]);
    expect(names(await sam.social.searchPeople('jopark2')), ['jopark2']);
    expect(names(await sam.social.searchPeople('@JoPark')), [
      'jopark',
      'jopark2',
      'annjopark',
    ]);
    // "@" is for usernames alone.
    expect(await sam.social.searchPeople('@jo park'), isEmpty);
    expect((await sam.social.personPage('p-jo2')).person.username, 'jopark2');
  });

  test('changing your username: a taken or bad one says why and changes '
      'nothing; the old one is free again (D-305)', () async {
    expect((await sam.social.myFriends()).username, 'samlee');
    await expectLater(
      sam.social.setUsername('benito'),
      says('Someone else has that one.'),
    );
    await expectLater(
      sam.social.setUsername('2sam'),
      says('Use 3 to 20 letters and numbers, a letter first.'),
    );
    expect((await sam.social.myFriends()).username, 'samlee');
    expect(await sam.social.setUsername('sammy'), 'sammy');
    expect((await sam.social.myFriends()).username, 'sammy');
    expect((await ben.social.searchPeople('@sammy')).single.name, 'Sam Lee');
    expect(await ben.social.searchPeople('@samlee'), isEmpty);
    expect(await jo.social.setUsername('samlee'), 'samlee');
  });

  test('a request waits for a yes; asking back is a yes; No, taking it back '
      'and unfriending end it for both', () async {
    expect((await jo.social.request('p-ben')).status, FriendStatus.sent);
    // Asking twice is still asking.
    expect((await jo.social.request('p-ben')).status, FriendStatus.sent);
    expect((await ben.social.myFriends()).requests.single.name, 'Jo Park');
    expect((await ben.social.accept('p-jo')).status, FriendStatus.friend);
    expect((await jo.social.myFriends()).friends.single.name, 'Ben Ito');

    expect((await jo.social.remove('p-ben')).status, FriendStatus.none);
    expect((await ben.social.myFriends()).people, isEmpty);

    // Both ask: friends.
    await jo.social.request('p-ben');
    expect((await ben.social.request('p-jo')).status, FriendStatus.friend);
    await ben.social.remove('p-jo');

    // Taken back before the yes: not friends.
    await jo.social.request('p-ben');
    await jo.social.remove('p-ben');
    expect((await ben.social.accept('p-jo')).status, FriendStatus.none);
  });

  test('opening and saving: the copy is yours, Only me, and only your own '
      'Library shows it; opening alone adds nothing there', () async {
    final id = await ben.recipe('Chili', lines: ['1 lb beef']);
    await ben.sync.syncNow();

    await jo.social.open(id);
    final opened = (await jo.recipes.loadRecipe(id))!;
    expect(opened.recipe.ownerId, 'p-ben');
    expect(opened.ingredients.single.name, '1 lb beef');
    expect(
      (await AccountRepository(
        jo.db,
        const NoAccountBackend(),
      ).watchNames().first)['p-ben'],
      'Ben Ito',
    );
    expect(await jo.recipes.watchLibrary(const LibraryFilter()).first, isEmpty);
    expect(await jo.outboxCount(), 0);

    final mine = (await jo.files.saveAsMine(id))!;
    final copy = (await jo.recipes.loadRecipe(mine))!.recipe;
    expect(
      (copy.ownerId, copy.visibility, copy.title),
      ('p-jo', RecipeVisibility.private, 'Chili'),
    );
    // Home doesn't offer it again.
    expect(await forYou(jo), isEmpty);
  });

  test('a recipe hidden meanwhile says so when opened or liked', () async {
    final id = await ben.recipe('Chili');
    await ben.sync.syncNow();
    await ben.recipes.setVisibility([id], RecipeVisibility.private);
    await ben.sync.syncNow();
    final gone = says("You can't see this recipe any more.");
    await expectLater(jo.social.open(id), gone);
    await expectLater(jo.social.like(id, on: true), gone);
  });

  test('likes count people, once each, and move what Home shows', () async {
    final id = await ben.recipe('Chili');
    await ben.recipe('Toast');
    await ben.sync.syncNow();
    await jo.social.like(id, on: true);
    expect(
      await jo.social.like(id, on: true),
      const RecipeLikes(count: 1, mine: true),
    );
    expect((await sam.social.socialOf(id)).likes, const RecipeLikes(count: 1));
    expect((await forYou(sam)).first, 'Chili');
    expect(await jo.social.like(id, on: false), const RecipeLikes());
    // Your own page shows you the likes.
    await jo.social.like(id, on: true);
    final own = await ben.social.personPage('p-ben');
    expect(own.person.status, FriendStatus.me);
    expect(
      own.recipes.singleWhere((r) => r.id == id).likes,
      const RecipeLikes(count: 1),
    );
  });

  test(
    "search finds names and ingredients; a person's page has theirs alone",
    () async {
      await ben.recipe('Chili', lines: ['beef']);
      await sam.recipe('Tofu bowl', lines: ['tofu']);
      await ben.sync.syncNow();
      await sam.sync.syncNow();
      Future<List<String>> find(String q) async => [
        for (final r in await jo.social.searchRecipes(q)) r.title,
      ];
      expect(await find('chil'), ['Chili']);
      expect(await find(' TOFU '), ['Tofu bowl']);
      expect(await find('zzz'), isEmpty);
      await befriend(sam, jo);
      expect(
        [
          for (final r in (await jo.social.personPage(sam.profileId)).recipes)
            r.title,
        ],
        ['Tofu bowl'],
      );
    },
  );

  test("browsing copies nobody's recipes to the phone by itself: a sync "
      'brings down only what shared plans need', () async {
    await ben.recipe('Chili');
    await ben.sync.syncNow();
    await befriend(ben, sam);
    await sam.social.forYou();
    await sam.sync.syncNow();
    expect(await sam.db.select(sam.db.recipes).get(), isEmpty);
  });

  test('photos: seen with the recipe, not by path; hiding the recipe or '
      'changing the photo takes the old one off the server', () async {
    final photo = ben.files.photos.saveBytes([1, 2, 3], '.jpg');
    final step = ben.files.photos.saveBytes([4], '.jpg');
    String remote(String local) => 'u-ben/${local.split('/').last}';
    final id = await ben.recipes.saveRecipe(
      RecipeDraft(
        title: 'Chili',
        coverPhoto: photo,
        steps: [StepDraft(id: 's1', text: 'Stir', photo: step)],
      ),
    );
    await ben.sync.syncNow();
    expect(server.photos.keys, {remote(photo), remote(step)});

    final photos = RemotePhotos(jo.files.photos, jo.backend);
    final local = (await photos.get(remote(photo)))!;
    expect(jo.files.photos.file(local).readAsBytesSync(), [1, 2, 3]);
    expect(await photos.get('u-ben/../../x'), isNull);

    // Naming Ben's photo in a recipe of your own shows you nothing.
    await ben.recipes.setVisibility([id], RecipeVisibility.friends);
    await ben.sync.syncNow();
    await jo.backend.upsert('recipes', [
      {
        'id': 'trick',
        'owner_id': 'p-jo',
        'title': 'x',
        'visibility': 'public',
        'data': {
          'recipe': {'coverPhoto': remote(photo)},
        },
      },
    ]);
    expect(await jo.backend.downloadPhoto(remote(photo)), isNull);

    // A new cover: the old one goes, the step's stays.
    final cover = ben.files.photos.saveBytes([9], '.jpg');
    final draft = (await ben.recipes.loadRecipe(id))!.toDraft();
    await ben.recipes.saveRecipe(
      RecipeDraft(
        id: id,
        title: draft.title,
        coverPhoto: cover,
        steps: draft.steps,
      ),
    );
    await ben.sync.syncNow();
    expect(server.photos.keys, {remote(cover), remote(step)});

    // Only me: they go; shown again: they're back.
    final was = await ben.recipes.setVisibility([id], RecipeVisibility.private);
    await ben.sync.syncNow();
    expect(server.photos, isEmpty);
    await ben.recipes.restoreVisibility(was);
    await ben.sync.syncNow();
    expect(server.photos.keys, {remote(cover), remote(step)});

    await ben.recipes.delete(id);
    await ben.sync.syncNow();
    expect(server.photos, isEmpty);
    // Undo puts them back.
    await ben.recipes.restore(id);
    await ben.sync.syncNow();
    expect(server.photos.keys, {remote(cover), remote(step)});
  });

  test('a recipe on a shared plan stays whole for the others when it becomes '
      'Only me, photo and all, but nobody else sees it', () async {
    final photo = ben.files.photos.saveBytes(Uint8List.fromList([7]), '.jpg');
    final id = await ben.recipes.saveRecipe(
      RecipeDraft(title: 'Tacos', coverPhoto: photo),
    );
    final plan = await gameNight(server, ben, sam);
    await ben.sharedDish(plan, sat9, id);
    await ben.recipes.setVisibility([id], RecipeVisibility.private);
    await ben.sync.syncNow();
    expect(server.photos, hasLength(1));
    await sam.sync.syncNow();
    expect((await sam.recipes.loadRecipe(id))!.recipe.title, 'Tacos');
    expect(await forYou(sam), isEmpty);
    expect(await forYou(jo), isEmpty);
    // Jo can't get at it by putting its id on a plan of Jo's.
    final jos = await jo.shared.create(name: 'x', start: sat9, end: sat9);
    await jo.backend.upsert('planned_meals', [
      {'id': 'm', 'plan_id': jos, 'recipe_id': id},
    ]);
    expect(await jo.backend.select('recipes', 'id', [id]), isEmpty);
  });

  test('Who can see it changes every version of the dish, and Undo puts '
      'each back', () async {
    final a = await ben.recipe('Chili');
    final b = await ben.recipes.saveRecipe(
      const RecipeDraft(title: 'Chili'),
      versionOf: a,
    );
    await (ben.db.update(ben.db.recipes)..where((r) => r.id.equals(b))).write(
      const RecipesCompanion(visibility: Value(RecipeVisibility.friends)),
    );
    Future<List<RecipeVisibility>> both() async => [
      for (final id in [a, b])
        (await ben.recipes.loadRecipe(id))!.recipe.visibility,
    ];
    // The versions don't agree, so there's no one answer.
    expect(await ben.recipes.visibilityOf([a]), isNull);
    final was = await ben.recipes.setVisibility([a], RecipeVisibility.private);
    expect(await ben.recipes.visibilityOf([a]), RecipeVisibility.private);
    expect(await both(), [RecipeVisibility.private, RecipeVisibility.private]);
    await ben.recipes.restoreVisibility(was);
    expect(await both(), [RecipeVisibility.public, RecipeVisibility.friends]);
  });

  test('offline says so', () async {
    server.offline = true;
    await expectLater(
      ben.social.forYou(),
      throwsA(isA<SocialException>().having((e) => e.offline, 'offline', true)),
    );
  });
}
