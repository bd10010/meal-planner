import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/domain/sharing/social.dart';

import '../fake_sync_server.dart';
import '../sync_phone.dart';

/// Inviting friends to a shared plan without a code (5h, D-345).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeSyncServer server;
  late Phone ben, sam, jo;
  late String plan;

  setUp(() async {
    server = FakeSyncServer();
    ben = Phone(server, profileId: 'p-ben', userId: 'u-ben');
    sam = Phone(server, profileId: 'p-sam', userId: 'u-sam');
    jo = Phone(server, profileId: 'p-jo', userId: 'u-jo');
    await ben.signIn('Ben Ito');
    await sam.signIn('Sam Lee');
    await jo.signIn('Jo Park');
    await ben.social.request('p-sam');
    await sam.social.accept('p-ben');
    plan = await ben.shared.create(name: 'Game night', start: sat9, end: sat9);
  });
  tearDown(() async {
    for (final p in [ben, sam, jo]) {
      await p.close();
    }
  });

  Matcher refused(String words) => throwsA(
    isA<SharedPlanException>().having((e) => e.message, 'message', words),
  );

  test(
    'a friend is asked, says yes, and has the plan with its dishes',
    () async {
      await ben.sharedDish(plan, sat9, await ben.recipe('Chili'));
      await ben.sync.syncNow();
      await ben.shared.invite(plan, 'p-sam');
      expect(await ben.shared.invited(plan), {'p-sam'});

      final invite = (await sam.shared.invites()).single;
      expect(invite.fromName, 'Ben Ito');
      expect(invite.fromId, 'p-ben');
      expect(invite.planName, 'Game night');
      expect((invite.start, invite.end), (sat9, sat9));
      expect(await sam.plan(plan), isNull, reason: 'only asked so far');

      expect(await sam.shared.acceptInvite(invite.id), plan);
      await sam.sync.syncNow();
      expect((await sam.shared.plan(plan))!.name, 'Game night');
      expect(await sam.liveMeals(), hasLength(1));
      expect(await sam.shared.invites(), isEmpty);
      expect(await ben.shared.invited(plan), isEmpty);
    },
  );

  test('No, and taking it back, end the invite; asking again works', () async {
    await ben.shared.invite(plan, 'p-sam');
    await sam.shared.declineInvite((await sam.shared.invites()).single.id);
    expect(await sam.shared.invites(), isEmpty);
    expect(await sam.plan(plan), isNull);

    await ben.shared.invite(plan, 'p-sam');
    final old = (await sam.shared.invites()).single.id;
    await ben.shared.uninvite(plan, 'p-sam');
    expect(await sam.shared.invites(), isEmpty);
    await expectLater(
      sam.shared.acceptInvite(old),
      refused("This invite doesn't count any more."),
    );
    expect(await sam.plan(plan), isNull);
  });

  test('only friends can be asked, and only by someone on the plan', () async {
    await expectLater(
      ben.shared.invite(plan, 'p-jo'),
      refused("You aren't friends any more. Send a code instead."),
    );
    await expectLater(
      sam.shared.invite(plan, 'p-ben'),
      refused("You're not in that plan any more."),
    );
    server.offline = true;
    await expectLater(
      ben.shared.invite(plan, 'p-sam'),
      refused(offlineMessage),
    );
  });

  test('joining with the code answers the invite: it is not back after '
      'leaving', () async {
    await ben.shared.invite(plan, 'p-sam');
    await sam.shared.join(
      server.row('shared_plans', plan)!['invite_code']! as String,
    );
    expect(await sam.shared.invites(), isEmpty);
    await sam.shared.leave(plan);
    expect(await sam.shared.invites(), isEmpty);
  });

  test('the bell has the invite until it is answered', () async {
    await ben.shared.invite(plan, 'p-sam');
    final line = (await sam.social.activity()).lines.firstWhere(
      (a) => a.kind == ActivityKind.invite,
    );
    expect((line.personName, line.planName), ('Ben Ito', 'Game night'));
    expect(line.isNew, isTrue);
    await sam.shared.declineInvite((await sam.shared.invites()).single.id);
    expect([
      for (final a in (await sam.social.activity()).lines) a.kind,
    ], isNot(contains(ActivityKind.invite)));
  });

  test('a plan that is over, or deleted, asks nobody', () async {
    final old = await ben.shared.create(
      name: 'Long over',
      start: Day(2026, 12, 1),
      end: Day(2026, 12, 2),
    );
    await ben.shared.invite(old, 'p-sam');
    expect(await sam.shared.invites(), isEmpty);
    await ben.shared.invite(plan, 'p-sam');
    await ben.shared.delete(plan);
    expect(await sam.shared.invites(), isEmpty);
    await expectLater(
      ben.shared.invite(plan, 'p-sam'),
      refused('This plan was deleted.'),
    );
  });
}
