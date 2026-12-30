import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/planner/plan_enums.dart';
import 'package:meal_planner/domain/recipes/recipe_enums.dart';
import 'package:meal_planner/features/library/post_photos.dart';

import '../helpers.dart';
import '../social_app.dart';

/// Library → Home as a feed, and "I made this" (5e, D-311 to D-313),
/// through the real app.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  /// A 1×1 picture.
  final PostPhoto photo = (
    bytes: base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
      'WjR9awAAAABJRU5ErkJggg==',
    ),
    extension: '.png',
  );

  Future<void> noNote(WidgetTester tester) async {
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets("a friend's post: like it, comment on it, open its recipe", (
    tester,
  ) async {
    final app = await SocialApp.pump(
      tester,
      friends: true,
      before: (ben, jo) async {
        final id = await ben.recipe('Stew');
        await ben.sync.syncNow();
        await ben.social.sendPost(
          PostDraft(),
          recipeId: id,
          text: 'Best one yet',
        );
      },
    );
    await noNote(tester);
    expect(richText('Ben Ito made Stew'), findsOneWidget);
    expect(find.text('Best one yet'), findsOneWidget);
    // His three new recipes of the day are one post.
    await homeDownTo(tester, richText('Ben Ito added 3 recipes'));
    await tester.drag(
      find.byKey(const PageStorageKey('library-home')),
      const Offset(0, 3000),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Like').first);
    await settle(tester);
    expect(app.server.postLikes, hasLength(1));
    expect(find.text('Liked'), findsOneWidget);
    await tester.tap(find.text('Comment').first);
    await settle(tester);
    await tester.enterText(fieldWithHint('Write a comment'), 'Looks great');
    await tester.pump();
    await tester.tap(find.byTooltip('Send comment'));
    await settle(tester);
    expect(app.server.comments.values.single['post_id'], isNotNull);
    await pressBack(tester);
    await settle(tester);
    expect(find.text('You · 1 comment'), findsOneWidget);

    await tester.tap(find.text('Stew').first);
    await settle(tester);
    expect(find.text("Ben's recipe"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('What did you make: pick, photo, a line, Post; it is on Home, '
      'and goes with Undo', (tester) async {
    final app = await SocialApp.pump(
      tester,
      friends: true,
      overrides: [
        postPhotoPickerProvider.overrideWithValue(
          (_, {required max}) async => [photo],
        ),
      ],
    );
    await noNote(tester);
    await tester.tap(find.text('What did you make?'));
    await settle(tester);
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    expect(find.text('Share what you made'), findsOneWidget);
    expect(find.text('Only your friends see this.'), findsOneWidget);
    expect(find.textContaining('Only me'), findsNothing);
    await tester.tap(find.text('Add photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Add photos'), findsNothing);
    await tester.enterText(fieldWithHint('How did it'), 'fluffy');

    // Offline, what was typed stays.
    app.server.offline = true;
    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(find.text("You're offline."), findsOneWidget);
    expect(find.text('fluffy'), findsOneWidget);
    app.server.offline = false;
    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(find.text('Shared with your friends'), findsOneWidget);
    expect(richText('You made Pancakes'), findsOneWidget);
    expect(app.server.photos, hasLength(1));
    expect(app.server.posts.values.single['body'], 'fluffy');

    await tester.tap(find.byTooltip('Post options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete post'));
    await settle(tester);
    expect(richText('You made Pancakes'), findsNothing);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(richText('You made Pancakes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"+" is a new post on Home, also far down the feed, and a new '
      'recipe on My recipes only (D-365)', (tester) async {
    final app = await SocialApp.pump(tester, friends: true);
    await noNote(tester);
    final post = find.byTooltip('New post');
    final recipe = find.byTooltip('Add a recipe');
    expect(recipe, findsNothing);
    await homeDownTo(tester, find.text('Find more in Explore'));
    await tester.tap(post);
    await settle(tester);
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(find.text('Shared with your friends'), findsOneWidget);
    expect(app.server.posts.values.single['recipe_title'], 'Pancakes');

    for (final (name, posts, recipes) in [
      ('My recipes', findsNothing, findsOneWidget),
      ('Explore', findsNothing, findsNothing),
      ('Friends', findsNothing, findsNothing),
      ('Home', findsOneWidget, findsNothing),
    ]) {
      await libraryTab(tester, name);
      expect(post, posts, reason: name);
      expect(recipe, recipes, reason: name);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the four tab names fit, with bigger text too', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await SocialApp.pump(tester);
    final name = find.descendant(
      of: find.byType(TabBar),
      matching: find.text('My recipes'),
    );
    final tab = find.ancestor(of: name, matching: find.byType(Tab));
    expect(tester.getRect(name).width, lessThanOrEqualTo(88));
    expect(tester.getSize(tab).width, lessThanOrEqualTo(88));
    expect(tester.takeException(), isNull);
  });

  testWidgets('several photos: × takes one out, no more than ten, and the '
      'post swipes through them', (tester) async {
    final asked = <int>[];
    var picked = 3;
    PostPhoto one() =>
        (bytes: Uint8List.fromList(photo.bytes), extension: '.png');
    final app = await SocialApp.pump(
      tester,
      friends: true,
      overrides: [
        postPhotoPickerProvider.overrideWithValue((_, {required max}) async {
          asked.add(max);
          return [for (var i = 0; i < picked; i++) one()];
        }),
      ],
    );
    Future<void> add(Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
    }

    final photos = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(ListView),
    );
    final more = find.bySemanticsLabel('Add more photos');
    await noNote(tester);
    await tester.tap(find.text('What did you make?'));
    await settle(tester);
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    await add(find.text('Add photos'));
    await tester.tap(find.byTooltip('Remove photo 1'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove photo 2'), findsOneWidget);
    expect(find.byTooltip('Remove photo 3'), findsNothing);

    // Post stays in reach with the keyboard up (it takes 300 dp).
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.text('Post').hitTestable(), findsOneWidget);
    expect(tester.getRect(find.text('Post')).bottom, lessThan(832 - 300));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    // A gallery that doesn't keep to the limit.
    picked = 12;
    await add(more);
    expect(asked, [10, 8]);
    expect(find.textContaining('up to 10 photos'), findsOneWidget);
    await tester.drag(photos, const Offset(-3000, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove photo 10'), findsOneWidget);
    expect(more, findsNothing);
    for (var i = 10; i > 3; i--) {
      await tester.tap(find.byTooltip('Remove photo $i'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(app.server.photos, hasLength(3));
    expect(app.server.posts.values.single['photos'], hasLength(3));
    expect(find.text('1/3'), findsOneWidget);
    await tester.drag(find.byType(PageView).last, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);
    // Still the way to the recipe.
    await tester.tap(find.byType(PageView).last);
    await settle(tester);
    expect(find.text('2/3'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing the sheet after a failed Post leaves no photo behind', (
    tester,
  ) async {
    final app = await SocialApp.pump(
      tester,
      friends: true,
      overrides: [
        postPhotoPickerProvider.overrideWithValue(
          (_, {required max}) async => [photo],
        ),
      ],
    );
    await noNote(tester);
    await tester.tap(find.text('What did you make?'));
    await settle(tester);
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    await tester.tap(find.text('Add photos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    app.server.refusePosts = true;
    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
    expect(app.server.photos, hasLength(1));
    await pressBack(tester);
    await settle(tester);
    expect(app.server.photos, isEmpty);
    expect(app.server.posts, isEmpty);
  });

  testWidgets('people you may know: Add says Asked, × takes one off with '
      'Undo, See more lists them', (tester) async {
    final app = await SocialApp.pump(tester);
    await noNote(tester);
    await homeDownTo(tester, find.text('People you may know'));
    await homeDownTo(tester, find.text('Jo Park'));
    expect(find.text('2 recipes'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Jo Park'));
    await settle(tester);
    expect(find.text('Jo Park'), findsNothing);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    await homeDownTo(tester, find.text('Jo Park'));

    await tester.tap(find.bySemanticsLabel('See more: People you may know'));
    await settle(tester);
    expect(find.text('Jo Park').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Add').hitTestable().first);
    await settle(tester);
    expect(find.text('Asked').hitTestable(), findsOneWidget);
    expect(app.server.friendLinks, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('For you is a row with a page of its own; Popular leads to '
      'Explore, most liked first', (tester) async {
    await SocialApp.pump(
      tester,
      before: (ben, jo) async {
        for (final t in ['Soup', 'Roast', 'Salad', 'Curry']) {
          await jo.recipe(t);
        }
        await jo.sync.syncNow();
        await ben.social.like(
          jo.server
                  .rows('recipes')
                  .firstWhere((r) => r['title'] == 'Soup')['id']!
              as String,
          on: true,
        );
      },
    );
    await noNote(tester);
    await homeDownTo(tester, find.bySemanticsLabel('See more: For you'));
    await tester.tap(find.bySemanticsLabel('See more: For you'));
    await settle(tester);
    expect(find.widgetWithText(AppBar, 'For you'), findsOneWidget);
    await pressBack(tester);
    await settle(tester);
    final popular = find.bySemanticsLabel('See more: Popular this week');
    await homeDownTo(tester, popular);
    await tester.tap(popular);
    await settle(tester);
    expect(find.text('Most liked').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a meal marked Made offers to share it; planned, or signed '
      'out, it does not', (tester) async {
    final today = Day.of(DateTime.now());
    Future<void> plan(SocialApp app) async {
      final r = await app.db.select(app.db.recipes).get();
      await PeriodRepository(
        app.db,
        PlanRepository(app.db),
      ).addPeriod(today, today.add(6));
      await PlanRepository(app.db).addMeal(
        day: today,
        slot: MealSlot.dinner,
        recipeId: r.firstWhere((r) => r.title == 'Pancakes').id,
        servings: 2,
        people: 2,
      );
    }

    final app = await SocialApp.pump(tester, friends: true);
    await plan(app);
    await tester.tap(navTab('Plan'));
    await settle(tester);
    await tester.tap(find.byTooltip('Meal options').first);
    await settle(tester);
    expect(find.text('Share what you made'), findsNothing);
    await tester.tap(find.text('Made'));
    await settle(tester);
    expect(app.server.posts, isEmpty);
    await tester.tap(find.text('Share what you made'));
    await settle(tester);
    await tester.tap(find.text('Post'));
    await settle(tester);
    expect(app.server.posts.values.single['recipe_title'], 'Pancakes');
  });

  testWidgets('an Only me recipe: the sheet says what friends will see', (
    tester,
  ) async {
    final app = await SocialApp.pump(tester, friends: true);
    await tester.runAsync(() async {
      final repo = RecipeRepository(app.db);
      final id = (await app.db.select(app.db.recipes).get())
          .firstWhere((r) => r.title == 'Pancakes')
          .id;
      await repo.setVisibility([id], RecipeVisibility.private);
    });
    await settle(tester);
    await libraryTab(tester, 'My recipes');
    await tester.tap(find.text('Pancakes'));
    await settle(tester);
    await tester.tap(find.byTooltip('Show menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make a post'));
    await settle(tester);
    expect(find.textContaining('This recipe is Only me'), findsOneWidget);
    // Nothing left waiting when it's closed unsent.
    await pressBack(tester);
    await settle(tester);
    expect(app.server.posts, isEmpty);
  });

  testWidgets('the bell opens a post with its comments; big text fits', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    late final String stew;
    final app = await SocialApp.pump(
      tester,
      friends: true,
      before: (ben, jo) async {
        await jo.social.addByCode((await ben.social.myFriends()).code);
        final id = await ben.recipe('Stew');
        await ben.sync.syncNow();
        stew = (await ben.social.sendPost(PostDraft(), recipeId: id)).id;
        await jo.server.as('user-sam').rpc('add_comment', {
          'p_id': 'c-sam',
          'p_post': stew,
          'p_body': 'yum',
        });
        await jo.social.addComment(
          (id: stew, isPost: true),
          'more please',
          id: 'c-jo',
        );
      },
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip(RegExp("^What's new")));
    await settle(tester);
    await tester.tap(richText('Jo Park commented on a post about Stew'));
    await settle(tester);
    expect(find.widgetWithText(AppBar, 'Post'), findsOneWidget);
    expect(richText('Ben Ito made Stew'), findsOneWidget);
    expect(find.text('more please', skipOffstage: false), findsOneWidget);
    expect(app.server.activitySeen, isNotEmpty);
    expect(tester.takeException(), isNull);
  });
}
