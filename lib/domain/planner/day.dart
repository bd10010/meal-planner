/// A calendar day without a time or time zone: what meals are planned on.
/// Stored as `YYYY-MM-DD` text (D-020).
class Day implements Comparable<Day> {
  Day(int year, int month, int day) : _utc = DateTime.utc(year, month, day);

  Day._(this._utc);

  /// The day [time] falls on, in its own time zone.
  factory Day.of(DateTime time) => Day(time.year, time.month, time.day);

  /// Parses `YYYY-MM-DD`.
  factory Day.parse(String iso) {
    final p = iso.split('-').map(int.parse).toList();
    return Day(p[0], p[1], p[2]);
  }

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// [DateTime.monday] (1) to [DateTime.sunday] (7).
  int get weekday => _utc.weekday;

  /// Midnight of this day in local time, e.g. for notifications.
  DateTime get localMidnight => DateTime(year, month, day);

  Day add(int days) => Day._(DateTime.utc(year, month, day + days));

  /// Whole days from [other] to this day (negative if this is earlier).
  int difference(Day other) => _utc.difference(other._utc).inDays;

  bool isBefore(Day other) => _utc.isBefore(other._utc);
  bool isAfter(Day other) => _utc.isAfter(other._utc);

  String get iso =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(Day other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is Day && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() => iso;
}

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "Monday" for [DateTime.monday].
String weekdayName(int weekday) => weekdayNames[weekday - 1];

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Mon 21 Dec": a day in the planner's messages, which can't use the
/// app's date formats (pure Dart). The same text as the screens' own.
String shortDate(Day d) =>
    '${weekdayName(d.weekday).substring(0, 3)} ${d.day} '
    '${_monthNames[d.month - 1]}';

/// The days a plan covers, [start] to [end] inclusive.
class PlanPeriod {
  PlanPeriod(this.start, this.end) : assert(!end.isBefore(start));

  final Day start;
  final Day end;

  int get length => end.difference(start) + 1;

  List<Day> get days => [for (var i = 0; i < length; i++) start.add(i)];

  bool contains(Day d) => !d.isBefore(start) && !d.isAfter(end);

  @override
  bool operator ==(Object other) =>
      other is PlanPeriod && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '$start..$end';
}

/// The first day on or after [today] that is a [shoppingDay] (a weekday).
Day nextShoppingDay(Day today, int shoppingDay) =>
    today.add((shoppingDay - today.weekday) % 7);

/// The rest of the current shopping week: from [today] to the next shopping
/// day. Shopping on Sunday covers Monday to Sunday (D-030), so on a
/// Tuesday this is Tuesday to Sunday, and on a Sunday just that Sunday.
PlanPeriod currentPeriod(Day today, int shoppingDay) =>
    PlanPeriod(today, nextShoppingDay(today, shoppingDay));

/// The week the next shopping trip covers: the day after the next shopping
/// day, for seven days.
PlanPeriod nextPeriod(Day today, int shoppingDay) {
  final start = nextShoppingDay(today, shoppingDay).add(1);
  return PlanPeriod(start, start.add(6));
}
