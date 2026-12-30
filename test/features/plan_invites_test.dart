import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/app/share_receiver.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/features/plan/shared/shared_format.dart';

import '../helpers.dart';
import '../social_app.dart';
import '../sync_phone.dart';

/// Picking friends for a shared plan, and answering their invites (5h,
/// D-345), through the real app: the phone is Sam's.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final clock = clockProvider.overrideWithValue(() => DateTime(2027, 1, 7, 12));

  Future<SocialApp> pump(
    WidgetTester tester, {
    bool friends = true,
    Future<void> Function(Phone ben, Phone jo)? before,
  }) => SocialApp.pump(
    tester,
    friends: friends,
    before: before,
    overrides: [clock],
  );

  Future<void> benAsks(Phone ben, String name, Day day) async {
    final plan = await ben.shared.create(name: name, start: day, end: day);
    await ben.shared.invite(plan, 'p-sam');
  }

  Finder sharedTab() =>
      find.ancestor(of: find.text('Shared'), matching: find.byType(Tab));
  Finder onSharedTab(String n) =>
      find.descendant(of: sharedTab(), matching: find.text(n));

  Future<void> openShared(WidgetTester tester) async {
    await tester.tap(navTab('Plan'));
    await settle(tester);
    await tester.tap(sharedTab());
    await settle(tester);
  }

  Future<void> newPlan(WidgetTester tester) async {
    await openShared(tester);
    await tester.tap(find.text('New shared plan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      'Game night',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await settle(tester);
  }

  Future<void> openInvite(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Invite'));
    await settle(tester);
    expect(find.text('Invite to Game night'), findsOneWidget);
  }

  testWidgets('Invite lists your friends: a tap asks Ben, another takes it '
      'back; once on the plan it says so', (tester) async {
    final app = await pump(tester);
    await newPlan(tester);
    await openInvite(tester);
    expect(find.text('Ben Ito'), findsOneWidget);
    expect(find.text('@benito'), findsOneWidget);
    expect(find.text('Jo Park'), findsNothing); // Not a friend.

    final invite = find.descendant(
      of: find.widgetWithText(ListTile, 'Ben Ito'),
      matching: find.text('Invite'),
    );
    await tester.tap(invite);
    await settle(tester);
    expect(find.text('Invited'), findsOneWidget);
    expect(app.server.planInvites.values.single.to, 'p-ben');
    await tester.tap(find.text('Invited'));
    await settle(tester);
    expect(app.server.planInvites, isEmpty);
    await tester.tap(invite);
    await settle(tester);

    // Closed and opened again: still Invited, as the server says.
    await pressBack(tester);
    await openInvite(tester);
    expect(find.text('Invited'), findsOneWidget);
    await pressBack(tester);

    await tester.runAsync(() async {
      final asked = (await app.ben.shared.invites()).single;
      expect(asked.fromName, 'Sam Lee');
      await app.ben.shared.acceptInvite(asked.id);
    });
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Invite'));
    await settle(tester);
    expect(find.text('On the plan'), findsOneWidget);
  });

  testWidgets('with no friends the sheet says where to add them, and a code '
      'can still be sent', (tester) async {
    final sent = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      ShareReceiver.channel,
      (call) async {
        if (call.method != 'shareText') return null;
        sent.add((call.arguments as Map)['text']);
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        ShareReceiver.channel,
        null,
      ),
    );
    final app = await pump(tester, friends: false);
    await newPlan(tester);
    await openInvite(tester);
    expect(find.textContaining('Recipes → Friends'), findsOneWidget);
    await tester.tap(find.text('Send a code'));
    await tester.pumpAndSettle();
    final code = app.server.rows('shared_plans').single['invite_code'];
    expect(sent, [endsWith('Join with a code: ${codeText('$code')}')]);
  });

  testWidgets('offline, a tap on Invite says why and nothing is asked', (
    tester,
  ) async {
    final app = await pump(tester);
    await newPlan(tester);
    await openInvite(tester);
    app.server.offline = true;
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Ben Ito'),
        matching: find.text('Invite'),
      ),
    );
    await settle(tester);
    expect(find.text(offlineMessage), findsOneWidget);
    expect(find.text('Invited'), findsNothing);

    // Opened offline: says so, and the code is still there.
    await pressBack(tester);
    await openInvite(tester);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Send a code'), findsOneWidget);
    app.server.offline = false;
    await tester.tap(find.text('Try again'));
    await settle(tester);
    expect(find.text('Ben Ito'), findsOneWidget);
  });

  testWidgets('invites: a number on Shared, one at a time; No, then Join '
      'shows the plan', (tester) async {
    final app = await pump(
      tester,
      before: (ben, _) async {
        await benAsks(ben, 'Game night', sat9);
        await benAsks(ben, 'Brunch', sat9.add(1));
      },
    );
    await tester.tap(navTab('Plan'));
    await settle(tester);
    expect(onSharedTab('2'), findsOneWidget);
    expect(find.textContaining('invited you to'), findsNothing); // On Mine.

    await openShared(tester);
    expect(find.text('Ben invited you to Brunch'), findsOneWidget);
    expect(find.text('Sun 10 Jan · 1 more after this'), findsOneWidget);
    expect(find.text('Plan together'), findsOneWidget);
    await openMonth(tester);
    expect(find.text('Ben invited you to Brunch'), findsOneWidget);
    await tester.tap(find.text('No'));
    await settle(tester);
    expect(find.text('Said no to Brunch'), findsOneWidget);
    expect(find.text('Ben invited you to Game night'), findsOneWidget);
    expect(onSharedTab('1'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await settle(tester);
    expect(find.textContaining('invited you to'), findsNothing);
    expect(onSharedTab('1'), findsNothing);
    expect(app.server.planInvites, isEmpty);
    await tester.tap(find.text('List'));
    await settle(tester);
    expect(find.text('Game night'), findsOneWidget);
    expect(find.text('You and Ben'), findsOneWidget);
  });

  testWidgets('an invite taken back meanwhile: Join says so and it goes', (
    tester,
  ) async {
    final app = await pump(
      tester,
      before: (ben, _) => benAsks(ben, 'Game night', sat9),
    );
    await openShared(tester);
    app.server.planInvites.clear();
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await settle(tester);
    expect(find.text("This invite doesn't count any more."), findsOneWidget);
    expect(find.textContaining('invited you to'), findsNothing);
  });

  testWidgets('asked while the app is open: a tap on Shared finds it', (
    tester,
  ) async {
    final app = await pump(tester);
    await openShared(tester);
    expect(find.textContaining('invited you to'), findsNothing);
    await tester.runAsync(() => benAsks(app.ben, 'Game night', sat9));
    await tester.tap(sharedTab());
    await settle(tester);
    expect(find.text('Ben invited you to Game night'), findsOneWidget);
  });

  testWidgets('the bell: the invite opens Plan → Shared, to be answered', (
    tester,
  ) async {
    await pump(tester, before: (ben, _) => benAsks(ben, 'Game night', sat9));
    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await settle(tester);
    final line = richText('Ben Ito invited you to the plan Game night');
    expect(line, findsOneWidget);
    await tester.tap(line);
    await settle(tester);
    expect(
      find.text('Ben invited you to Game night').hitTestable(),
      findsOneWidget,
    );
    expect(find.text("What's new"), findsNothing);
  });

  testWidgets('signing out and in again with Shared open behind (L-320)', (
    tester,
  ) async {
    await pump(tester, before: (ben, _) => benAsks(ben, 'Game night', sat9));
    await openShared(tester);
    await tester.tap(navTab('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    await tester.tap(find.text('Continue with Google'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await pressBack(tester);
    await tester.tap(navTab('Plan'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Ben invited you to Game night'), findsOneWidget);
  });

  testWidgets('with big text the card and the sheet fit', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(
      tester,
      before: (ben, _) => benAsks(ben, 'Game night at Ben and Jo’s', sat9),
    );
    await openShared(tester);
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(FilledButton, 'Join'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await settle(tester);
    await tester.tap(find.text('Invite'));
    await settle(tester);
    expect(find.text('On the plan').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
