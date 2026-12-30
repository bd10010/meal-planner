import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/providers.dart';
import 'package:meal_planner/domain/planner/day.dart';
import 'package:meal_planner/features/plan/shared/shared_format.dart';

/// The words of shared plans (5c-1).
void main() {
  SharedPlanRow plan(String name, Day start, Day end) => SharedPlanRow(
    id: 'plan',
    name: name,
    startDay: start,
    endDay: end,
    ownerId: 'p-ben',
    inviteCode: 'K7QM4X2P',
    createdAt: DateTime(2027),
    updatedAt: DateTime(2027),
  );

  test('codes: shown with a dash; typed or pasted, cleaned up', () {
    expect(codeText('k7qm4x2p'), 'K7QM-4X2P');
    expect(typedCode('k7q'), 'K7Q');
    expect(typedCode('k7qm4'), 'K7QM-4');
    expect(typedCode(' k7-qm 4x2p99'), 'K7QM-4X2P');
  });

  test('plan names, dates and the invite', () {
    final sat = Day(2027, 1, 9), sun = Day(2027, 1, 10);
    final game = plan('Game night', sat, sat);
    expect(planDates(game), 'Sat 9 Jan');
    expect(planTitle(game), 'Game night · Sat 9 Jan');
    expect(
      inviteText(game),
      'Join my meal plan "Game night" (Sat 9 Jan) in Meal Planner: Plan → '
      'Shared → Join with a code: K7QM-4X2P',
    );
    final dates = plan('Sat 9 – Sun 10 Jan', sat, sun);
    expect(planTitle(dates), 'Sat 9 – Sun 10 Jan');
    expect(inviteText(dates), contains('plan "Sat 9 – Sun 10 Jan" in'));
  });

  test('people, owner and who\'s making it', () {
    const me = PlanPerson(profileId: 'p-sam', name: 'Sam Lee', isMe: true);
    const ben = PlanPerson(profileId: 'p-ben', name: 'Ben Ito', isMe: false);
    const alex = PlanPerson(profileId: 'p-alex', name: '', isMe: false);
    expect(peopleText([me]), 'Just you so far');
    expect(peopleText([me, ben]), 'You and Ben');
    expect(peopleText([me, ben, alex]), 'You, Ben and Someone');
    final names = {'p-ben': 'Ben Ito', 'p-sam': 'Sam Lee'};
    expect(ownerText('p-ben', 'p-sam', names), "Ben's plan");
    expect(ownerText('p-sam', 'p-sam', names), 'Your plan');
    expect(claimText(null, 'p-sam', names), 'Needs a cook');
    expect(claimText('p-sam', 'p-sam', names), "You're making it");
    expect(claimText('p-ben', 'p-sam', names), "Ben's making it");
    expect(
      sharedLine(
        planName: 'Game night',
        people: 5,
        days: 2,
        claimedBy: null,
        meId: 'p-sam',
        names: names,
      ),
      (text: 'Game night · for 5 · 2 days · Needs a cook', unclaimed: true),
    );
    expect(
      sharedLine(
        people: 3,
        days: 1,
        claimedBy: 'p-ben',
        meId: 'p-sam',
        names: names,
      ).text,
      "For 3 · Ben's making it",
    );
  });

  test('avatars: an initial, and the same colour for the same person', () {
    expect(initialOf('sam'), 'S');
    expect(initialOf(' '), '?');
    expect(
      avatarColor('p-ben', Brightness.light),
      avatarColor('p-ben', Brightness.light),
    );
    expect(
      avatarColor('p-ben', Brightness.light),
      isNot(avatarColor('p-sam', Brightness.light)),
    );
  });
}
