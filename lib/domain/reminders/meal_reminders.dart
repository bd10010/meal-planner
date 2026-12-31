/// Meal times and the reminders they make (D-091): start cooking, preheat,
/// prep ahead and thaw.
library;

import 'dart:math';

import '../planner/day.dart';
import '../planner/plan_enums.dart';

/// Whether a meal's time is when it's eaten, or when cooking starts.
/// Stored by name (D-020).
enum MealTimeKind { eatAt, startAt }

/// The owner's usual meal times, in minutes from midnight (D-091):
/// breakfast 8:00, lunch 12:30, snack 15:00, dinner 18:30; brunch 11:00
/// (D-110).
const defaultMealMinutes = {
  MealSlot.breakfast: 8 * 60,
  MealSlot.brunch: 11 * 60,
  MealSlot.lunch: 12 * 60 + 30,
  MealSlot.snack: 15 * 60,
  MealSlot.dinner: 18 * 60 + 30,
};

/// A meal's time on one day.
class MealTime {
  const MealTime({
    this.kind = MealTimeKind.eatAt,
    required this.minutes,
    this.remind = true,
    this.usual = true,
  });

  final MealTimeKind kind;

  /// From midnight.
  final int minutes;

  /// Reminders on for this meal.
  final bool remind;

  /// The usual time, not one set for this day.
  final bool usual;
}

/// How long after its time a meal still counts as to come: dinner at 6:30
/// can still be on the stove at 7 (D-455).
const mealOverAfter = Duration(hours: 1);

/// Whether the meal on [day] at [time] is over by [now], so a dish added to
/// it is one already eaten (D-455).
bool mealIsOver(DateTime now, Day day, MealTime time) {
  final cooking = time.kind == MealTimeKind.startAt ? usualCookMinutes : 0;
  return !now.isBefore(_at(day, time.minutes + cooking).add(mealOverAfter));
}

/// "6:30 pm", "8:00 am", "12:30 pm".
String clockText(int minutes) {
  final h = minutes ~/ 60 % 24, m = minutes % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'am' : 'pm'}';
}

/// How long before the time to start the start reminder comes (the
/// owner's choice, D-091).
const headsUp = Duration(minutes: 10);

/// What a recipe takes when it doesn't say.
const usualCookMinutes = 30;

/// An oven's time to heat up: the preheat reminder comes this long before
/// cooking reaches the oven.
const preheatMinutes = 15;

/// Prep ahead never reminds at night: a time from 22:00 to 7:00 moves to
/// 21:00 the evening before, which only gives the prep more time.
const eveningHour = 21;

/// The evening before a meal, when the thaw reminder comes.
const thawHour = 20;

/// A cooked meal still to come, with what its reminders need.
class ReminderDish {
  const ReminderDish({
    required this.mealId,
    required this.day,
    required this.slot,
    required this.title,
    this.recipeId,
    this.totalMinutes,
    this.prepMinutes,
    this.leadMinutes,
    this.prepNotes,
    this.preheat,
    this.thaw = const [],
  });

  final String mealId;
  final Day day;
  final MealSlot slot;
  final String title;
  final String? recipeId;

  /// The recipe's whole time, and the part before cooking.
  final int? totalMinutes;
  final int? prepMinutes;

  /// Prep ahead (marinate, soak): how long before cooking starts.
  final int? leadMinutes;
  final String? prepNotes;

  /// The recipe's preheat sentence ("Preheat the oven to 425°F"), if any.
  final String? preheat;

  /// Fresh food kept frozen for this meal, to thaw the day before ("the
  /// chicken thighs").
  final List<String> thaw;
}

enum ReminderKind { start, preheat, prepAhead, thaw }

class MealReminder {
  const MealReminder({
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
    required this.mealId,
    this.recipeId,
  });

  final ReminderKind kind;
  final DateTime at;
  final String title;
  final String body;
  final String mealId;
  final String? recipeId;

  /// The same reminder keeps its id when the plan changes around it.
  String get key => '$mealId:${kind.name}';

  /// A notification id: positive, and far above the timers' small ids.
  int get notificationId => 0x40000000 | (_hash(key) & 0x3FFFFFFF);

  @override
  String toString() => '${kind.name} $at "$title" / "$body"';
}

/// A stable hash (FNV-1a): Dart's own string hash may change between runs.
int _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// The recipe's preheat sentence from its [steps]: "Preheat the oven to
/// 425°F" (up to the first full stop, comma or semicolon). Null without one.
String? preheatIn(Iterable<String> steps) {
  for (final s in steps) {
    final m = RegExp(
      r'pre-?heat[^.;!,\n]*',
      caseSensitive: false,
    ).firstMatch(s);
    if (m != null) {
      final text = m[0]!.trim().replaceAll(RegExp(r'[\s,]+$'), '');
      return text[0].toUpperCase() + text.substring(1);
    }
  }
  return null;
}

/// "today's dinner", "tomorrow's lunch", "dinner on Thu 24 Dec".
String _mealIn(Day day, MealSlot slot, Day today) {
  final meal = slot.label.toLowerCase();
  return switch (day.difference(today)) {
    0 => "today's $meal",
    1 => "tomorrow's $meal",
    _ => '$meal on ${shortDate(day)}',
  };
}

/// "45 min", "1 h", "1 h 30 min".
String _duration(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return [if (h > 0) '$h h', if (m > 0 || h == 0) '$m min'].join(' ');
}

DateTime _at(Day day, int minutes) =>
    DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

/// How long [dishes] (one meal's) take to cook, for when to start: the
/// longest, [usualCookMinutes] for one whose recipe doesn't say, or when
/// there are none.
int cookMinutesOf(Iterable<ReminderDish> dishes) => dishes.fold(
  dishes.isEmpty ? usualCookMinutes : 0,
  (most, d) => max(most, d.totalMinutes ?? usualCookMinutes),
);

/// The reminders of [dishes] (cooked meals still planned) after [now], with
/// each meal's time from [timeOf] (D-091):
/// - **start**, [headsUp] before the time to start: the meal's "start at"
///   time, or its "eat at" time less the recipe's whole time
///   ([usualCookMinutes] when it doesn't say);
/// - **preheat**, [preheatMinutes] before the prep is done, when the recipe
///   says to preheat and its prep takes long enough for that to be later
///   than the start; otherwise the start reminder says to preheat first;
/// - **prep ahead**, the recipe's lead time before the start (at night,
///   moved to [eveningHour] the evening before);
/// - **thaw**, at [thawHour] the evening before, for food kept frozen.
/// A meal whose reminders are off has none.
List<MealReminder> mealReminders({
  required List<ReminderDish> dishes,
  required MealTime Function(Day day, MealSlot slot) timeOf,
  required DateTime now,
}) {
  final today = Day.of(now);
  final out = <MealReminder>[];
  for (final d in dishes) {
    final time = timeOf(d.day, d.slot);
    if (!time.remind) continue;
    final cook = d.totalMinutes ?? usualCookMinutes;
    final startAt = time.kind == MealTimeKind.startAt;
    final start = _at(d.day, startAt ? time.minutes : time.minutes - cook);
    final eat = start.add(Duration(minutes: cook));
    final meal = _mealIn(d.day, d.slot, today);
    MealReminder reminder(ReminderKind kind, DateTime at, String t, String b) =>
        MealReminder(
          kind: kind,
          at: at,
          title: t,
          body: b,
          mealId: d.mealId,
          recipeId: d.recipeId,
        );

    // Preheat: its own reminder when cooking reaches the oven later.
    final prep = d.prepMinutes ?? 0;
    final preheatAt = start.add(Duration(minutes: prep - preheatMinutes));
    final ownPreheat =
        d.preheat != null && preheatAt.isAfter(start.add(headsUp));

    final eatText = clockText(eat.hour * 60 + eat.minute);
    out.add(
      reminder(
        ReminderKind.start,
        start.subtract(headsUp),
        'Start ${d.title} in ${headsUp.inMinutes} min',
        [
          startAt
              ? "You planned to start $meal at "
                    '${clockText(time.minutes)}.'
              : '${_duration(cook)}, to eat at $eatText.',
          if (d.preheat != null && !ownPreheat) 'First: ${_lower(d.preheat!)}.',
        ].join(' '),
      ),
    );
    if (ownPreheat) {
      out.add(
        reminder(
          ReminderKind.preheat,
          preheatAt,
          'Preheat for ${d.title}',
          '${d.preheat}.',
        ),
      );
    }

    final lead = d.leadMinutes ?? 0;
    if (lead > 0) {
      var at = start.subtract(Duration(minutes: lead));
      if (at.hour >= 22 || at.hour < 7) {
        final evening = at.hour < 7 ? at.subtract(const Duration(days: 1)) : at;
        at = DateTime(evening.year, evening.month, evening.day, eveningHour);
      }
      out.add(
        reminder(
          ReminderKind.prepAhead,
          at,
          'Prep ahead for ${d.title}',
          [
            if (d.prepNotes case final n? when n.trim().isNotEmpty)
              n.trim()
            else
              'It needs ${_duration(lead)} ahead.',
            'For $meal.',
          ].join(' '),
        ),
      );
    }

    if (d.thaw.isNotEmpty) {
      final before = d.day.add(-1);
      out.add(
        reminder(
          ReminderKind.thaw,
          DateTime(before.year, before.month, before.day, thawHour),
          'Thaw for ${_mealIn(d.day, d.slot, before)}',
          'Move ${_names(d.thaw)} from the freezer to the fridge for '
              '${d.title}.',
        ),
      );
    }
  }
  return [
    for (final r in out)
      if (r.at.isAfter(now)) r,
  ]..sort((a, b) => a.at.compareTo(b.at));
}

String _lower(String s) => s[0].toLowerCase() + s.substring(1);

String _names(List<String> names) => names.length <= 1
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
