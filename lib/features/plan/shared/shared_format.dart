import 'package:flutter/material.dart';

import '../../../data/providers.dart';

/// Words and colours for shared plans (5c-1, D-280, D-281).

/// The first word of a person's name ("Sam Lee" → "Sam"); "Someone" while
/// the server hasn't shown their profile yet.
String firstName(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  return words.first.isEmpty ? 'Someone' : words.first;
}

/// The letter in a person's avatar.
String initialOf(String name) {
  final first = name.trim();
  return first.isEmpty ? '?' : first.characters.first.toUpperCase();
}

/// A person's avatar colour: the same on every phone, from their profile
/// id (a hash that doesn't change between runs, unlike `hashCode`).
Color avatarColor(String profileId, Brightness brightness) {
  var h = 0x811c9dc5;
  for (final c in profileId.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  final hue = (h % 360).toDouble();
  return brightness == Brightness.dark
      ? HSLColor.fromAHSL(1, hue, 0.45, 0.42).toColor()
      : HSLColor.fromAHSL(1, hue, 0.55, 0.52).toColor();
}

/// "K7QM-4X2P": an invite code as people read and type it.
String codeText(String code) {
  final c = code.toUpperCase();
  return c.length == 8 ? '${c.substring(0, 4)}-${c.substring(4)}' : c;
}

/// What the code box shows for what was typed or pasted: capitals, only
/// the letters and digits codes use, the dash after the fourth. At most 8.
String typedCode(String text) {
  final chars = text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  final code = chars.length > 8 ? chars.substring(0, 8) : chars;
  return code.length > 4
      ? '${code.substring(0, 4)}-${code.substring(4)}'
      : code;
}

/// "Sat 9 Jan" or "Sat 9 – Sun 10 Jan": a shared plan's days.
String planDates(SharedPlanRow p) =>
    SharedPlanRepository.datesName(p.startDay, p.endDay);

/// "Game night · Sat 9 Jan" for the plan bar; the dates alone when the
/// name is the dates.
String planTitle(SharedPlanRow p) {
  final dates = planDates(p);
  return p.name == dates ? dates : '${p.name} · $dates';
}

/// What Invite sends (PLAN_5c1: a code, not a link, D-281).
String inviteText(SharedPlanRow p) {
  final dates = planDates(p);
  final what = p.name == dates ? '"$dates"' : '"${p.name}" ($dates)';
  return 'Join my meal plan $what in Meal Planner: Plan → Shared → Join '
      'with a code: ${codeText(p.inviteCode)}';
}

/// "You, Sam and Alex", or "Just you so far". [people] has you first.
String peopleText(List<PlanPerson> people) {
  if (people.length <= 1) return 'Just you so far';
  final names = [for (final p in people) p.isMe ? 'You' : firstName(p.name)];
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// "Sam's plan" or "Your plan".
String ownerText(String ownerId, String? meId, Map<String, String> names) =>
    ownerId == meId ? 'Your plan' : "${firstName(names[ownerId] ?? '')}'s plan";

/// The people strip's word on syncing; null when there's nothing to say.
String? syncText(SyncStatus s) => switch (s) {
  SyncStatus.idle => null,
  SyncStatus.sending => 'Syncing…',
  SyncStatus.upToDate => 'Up to date',
  SyncStatus.offline => 'Offline: changes wait',
  SyncStatus.failed => "Couldn't sync",
};

/// A shared dish nobody has said they'll make (D-280, named in D-405).
const needsCook = 'Needs a cook';

/// Who's making a dish: "Needs a cook", "You're making it", "Sam's making
/// it".
String claimText(String? claimedBy, String? meId, Map<String, String> names) =>
    switch (claimedBy) {
      null => needsCook,
      final id when id == meId => "You're making it",
      final id => "${firstName(names[id] ?? '')}'s making it",
    };

/// The line about a shared dish on its row: "Game night · for 5 · 2 days
/// · Needs a cook" (on My plan, with its plan) or "For 3 · Needs a cook" (on
/// Shared). [days] counts its leftovers' days too.
({String text, bool unclaimed}) sharedLine({
  String? planName,
  required int people,
  required int days,
  required String? claimedBy,
  required String? meId,
  required Map<String, String> names,
}) {
  final forPeople = 'for $people';
  final parts = [
    ?planName,
    planName == null ? 'For $people' : forPeople,
    if (days > 1) '$days days',
    claimText(claimedBy, meId, names),
  ];
  return (text: parts.join(' · '), unclaimed: claimedBy == null);
}
