/// Times written in a step's text ("Simmer for 20 to 25 minutes"), so a
/// step without a timer of its own (most imported recipes) still offers
/// one (1f, D-070). Pure Dart.
library;

/// One time found in a step: what to set the timer to, and the words it
/// came from.
class StepTime {
  const StepTime(this.seconds, this.text);

  final int seconds;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is StepTime && other.seconds == seconds && other.text == text;

  @override
  int get hashCode => Object.hash(seconds, text);

  @override
  String toString() => 'StepTime($seconds, "$text")';
}

/// At most this many times per step: more would crowd the step.
const maxStepTimes = 3;

/// Shorter times aren't offered: nobody sets a timer to "strain for 10
/// seconds", and such a chip would take one of a step's [maxStepTimes]
/// (found on real recipe pages, D-071).
const minStepSeconds = 15;

/// The times in [text], in reading order, each once, at most
/// [maxStepTimes]. A range ("20 to 25 minutes", "3-4 min") gives its
/// **lower** end: check early, then add a minute. "1 hour 15 minutes" is
/// one time. Days and "overnight" aren't timers, so they're skipped, as is
/// anything under [minStepSeconds] or over a day.
List<StepTime> stepTimes(String text) {
  final found = <({int start, int end, double seconds, _Unit unit})>[];
  final halves = _halfHour.allMatches(text).toList();
  for (final m in _time.allMatches(text)) {
    // "half an hour" holds "an hour": the half wins.
    if (halves.any((h) => m.start < h.end && h.start < m.end)) continue;
    final n1 = m.namedGroup('n1')!;
    final unit = _unitOf(m.namedGroup('unit')!);
    // "Stir a second time" isn't a one-second timer.
    if (unit == _Unit.second &&
        RegExp(r'^an?$', caseSensitive: false).hasMatch(n1)) {
      continue;
    }
    final low = _number(n1, half: m.namedGroup('h1'));
    if (low == null) continue;
    final half = m.namedGroup('h3') != null ? 0.5 : 0.0;
    found.add((
      start: m.start,
      end: m.end,
      seconds: (low + half) * unit.seconds,
      unit: unit,
    ));
  }
  for (final h in halves) {
    found.add((start: h.start, end: h.end, seconds: 1800, unit: _Unit.minute));
  }
  found.sort((a, b) => a.start.compareTo(b.start));

  // "1 hour 15 minutes", "2 hrs and 30 mins": one time.
  final joined = <({int start, int end, double seconds})>[];
  for (final f in found) {
    final last = joined.lastOrNull;
    if (last != null &&
        last.seconds >= f.unit.seconds * 60 &&
        _joiner.hasMatch(text.substring(last.end, f.start))) {
      joined[joined.length - 1] = (
        start: last.start,
        end: f.end,
        seconds: last.seconds + f.seconds,
      );
    } else {
      joined.add((start: f.start, end: f.end, seconds: f.seconds));
    }
  }

  final out = <StepTime>[];
  for (final j in joined) {
    final secs = j.seconds.round();
    if (secs < minStepSeconds || secs > 24 * 3600) continue;
    if (out.any((t) => t.seconds == secs)) continue;
    out.add(StepTime(secs, text.substring(j.start, j.end).trim()));
    if (out.length == maxStepTimes) break;
  }
  return out;
}

enum _Unit {
  second(1),
  minute(60),
  hour(3600);

  const _Unit(this.seconds);
  final int seconds;
}

_Unit _unitOf(String word) => switch (word.toLowerCase()[0]) {
  'h' => _Unit.hour,
  'm' => _Unit.minute,
  _ => _Unit.second,
};

const _fractions = {'½': 0.5, '¼': 0.25, '¾': 0.75, '⅓': 1 / 3, '⅔': 2 / 3};

const _words = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'fifteen': 15,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'forty-five': 45,
  'fifty': 50,
  'sixty': 60,
  'ninety': 90,
};

/// "20", "1.5", "1 1/2", "1½", "½", "3/4", "twenty", "an"; null if not a
/// number. [half] is the "and a half" after it.
double? _number(String s, {String? half}) {
  final extra = half != null ? 0.5 : 0.0;
  s = s.trim().toLowerCase();
  if (_words[s] case final n?) return n + extra;
  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)$').firstMatch(s);
  if (mixed != null) {
    final d = int.parse(mixed[3]!);
    if (d == 0) return null;
    return int.parse(mixed[1]!) + int.parse(mixed[2]!) / d + extra;
  }
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(s);
  if (frac != null) {
    final d = int.parse(frac[2]!);
    if (d == 0) return null;
    return int.parse(frac[1]!) / d + extra;
  }
  final m = RegExp(r'^(\d+(?:\.\d+)?)?\s*([½¼¾⅓⅔])?$').firstMatch(s);
  if (m == null || (m[1] == null && m[2] == null)) return null;
  return (m[1] == null ? 0 : double.parse(m[1]!)) +
      (m[2] == null ? 0 : _fractions[m[2]]!) +
      extra;
}

const _num =
    r'\d+\s+\d+/\d+|\d+/\d+|\d+(?:\.\d+)?\s*[½¼¾⅓⅔]?|[½¼¾⅓⅔]|'
    r'forty-five|an?|one|two|three|four|five|six|seven|eight|nine|ten|'
    r'eleven|twelve|fifteen|twenty|thirty|forty|fifty|sixty|ninety';

/// A number (or a range: its first number), "and a half", a unit, and an
/// "and a half" after the unit ("an hour and a half"). Days, weeks and
/// "overnight" aren't units here. A bare "m" or "s" isn't either (too easy
/// to misread); "h" is ("1h", "2 h").
final _time = RegExp(
  r'(?<![\w/.½¼¾⅓⅔])'
  '(?<n1>$_num)'
  r'(?<h1>\s+and\s+a\s+half)?'
  r'(?:\s*(?:-|–|—|to|or)\s*'
  '(?:$_num)'
  r'(?:\s+and\s+a\s+half)?)?'
  r'[\s-]*'
  r'(?<unit>hours?|hrs?|h|minutes?|mins?|seconds?|secs?)\b'
  r'(?<h3>\s+and\s+a\s+half)?',
  caseSensitive: false,
);

/// "half an hour", "a half hour", "half-hour".
final _halfHour = RegExp(
  r'\b(?:half\s+an\s+hour|a\s+half[\s-]hour|half-hour)\b',
  caseSensitive: false,
);

/// What may sit between "1 hour" and "15 minutes" for them to be one time.
final _joiner = RegExp(
  r'^\s*(?:,|and|,\s*and|plus)?\s*$',
  caseSensitive: false,
);
