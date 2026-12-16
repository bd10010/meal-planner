/// Cooking timers (1f, D-010, D-070): what a timer is and the arithmetic of
/// pausing, resuming and adding time. Pure Dart, no Flutter.
///
/// A running timer stores the moment it **ends**, never a counter, so it is
/// right whenever it's read: after the screen was off, or the app was
/// closed and opened again. A paused one stores the time it had left.
library;

/// One timer. Immutable: every change makes a new one.
class CookTimer {
  const CookTimer({
    required this.id,
    required this.label,
    required this.seconds,
    this.detail,
    this.recipeId,
    this.stepId,
    this.addedMs = 0,
    this.endsAt,
    this.leftMs,
  }) : assert((endsAt == null) != (leftMs == null));

  /// A running timer of [seconds], started at [now].
  factory CookTimer.start({
    required int id,
    required String label,
    required int seconds,
    required DateTime now,
    String? detail,
    String? recipeId,
    String? stepId,
  }) => CookTimer(
    id: id,
    label: label,
    seconds: seconds,
    detail: detail,
    recipeId: recipeId,
    stepId: stepId,
    endsAt: now.add(Duration(seconds: seconds)),
  );

  /// Also its notification's id (D-070: inside [timerIdBase]'s range).
  final int id;

  /// What it's for: "Chili · step 3", "Rice", "5 min timer".
  final String label;

  /// A second line: the step's text, for a step's timer.
  final String? detail;

  /// The recipe and step it was started from, if any: the step's time chip
  /// shows this timer instead of starting another.
  final String? recipeId;
  final String? stepId;

  /// The length it was set to. Reset goes back to it.
  final int seconds;

  /// Time added with "+1 min" since it was set or reset (for the progress
  /// bar: it measures against the length plus what was added).
  final int addedMs;

  /// When it ends (or ended), while running. Null while paused.
  final DateTime? endsAt;

  /// The time it had left when paused. Null while running.
  final int? leftMs;

  bool get isPaused => endsAt == null;
  bool get isRunning => endsAt != null;

  /// Running, and its time is up: it rings until stopped.
  bool isDone(DateTime now) => endsAt != null && !now.isBefore(endsAt!);

  /// Time left at [now]; zero once done.
  Duration leftAt(DateTime now) {
    if (endsAt case final end?) {
      final left = end.difference(now);
      return left.isNegative ? Duration.zero : left;
    }
    return Duration(milliseconds: leftMs!);
  }

  /// How much of it has gone, from 0 to 1, for a progress bar.
  double progressAt(DateTime now) {
    final total = seconds * 1000 + addedMs;
    if (total <= 0) return 1;
    final left = leftAt(now).inMilliseconds;
    return (1 - left / total).clamp(0.0, 1.0);
  }

  /// Stops the clock, keeping the time left. A paused or done timer is
  /// returned as it is.
  CookTimer pause(DateTime now) => isPaused || isDone(now)
      ? this
      : _copy(endsAt: null, leftMs: leftAt(now).inMilliseconds);

  /// Starts the clock again from the time it had left.
  CookTimer resume(DateTime now) => isRunning
      ? this
      : _copy(endsAt: now.add(Duration(milliseconds: leftMs!)), leftMs: null);

  /// One more minute (or [extra]). A done timer starts again with just
  /// that minute; a paused one stays paused, with the minute added.
  CookTimer plus(DateTime now, [Duration extra = const Duration(minutes: 1)]) {
    if (isDone(now)) {
      // Starts over with just that minute, and the progress bar measures
      // the minute alone.
      return _copy(
        endsAt: now.add(extra),
        leftMs: null,
        addedMs: extra.inMilliseconds - seconds * 1000,
      );
    }
    final added = addedMs + extra.inMilliseconds;
    if (endsAt case final end?) {
      return _copy(endsAt: end.add(extra), leftMs: null, addedMs: added);
    }
    return _copy(
      endsAt: null,
      leftMs: leftMs! + extra.inMilliseconds,
      addedMs: added,
    );
  }

  /// Back to the length it was set to, paused (press play to run it).
  CookTimer reset() => _copy(endsAt: null, leftMs: seconds * 1000, addedMs: 0);

  CookTimer _copy({
    required DateTime? endsAt,
    required int? leftMs,
    int? addedMs,
  }) => CookTimer(
    id: id,
    label: label,
    seconds: seconds,
    detail: detail,
    recipeId: recipeId,
    stepId: stepId,
    addedMs: addedMs ?? this.addedMs,
    endsAt: endsAt,
    leftMs: leftMs,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'seconds': seconds,
    if (detail != null) 'detail': detail,
    if (recipeId != null) 'recipeId': recipeId,
    if (stepId != null) 'stepId': stepId,
    if (addedMs != 0) 'addedMs': addedMs,
    if (endsAt != null) 'endsAt': endsAt!.millisecondsSinceEpoch,
    if (leftMs != null) 'leftMs': leftMs,
  };

  /// Null for anything that isn't a whole timer, so one bad entry can't
  /// lose the others.
  static CookTimer? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], label = json['label'], seconds = json['seconds'];
    final endsAt = json['endsAt'], leftMs = json['leftMs'];
    if (id is! int || label is! String || seconds is! int) return null;
    if ((endsAt is int) == (leftMs is int)) return null;
    return CookTimer(
      id: id,
      label: label,
      seconds: seconds,
      detail: json['detail'] is String ? json['detail'] as String : null,
      recipeId: json['recipeId'] is String ? json['recipeId'] as String : null,
      stepId: json['stepId'] is String ? json['stepId'] as String : null,
      addedMs: json['addedMs'] is int ? json['addedMs'] as int : 0,
      endsAt: endsAt is int
          ? DateTime.fromMillisecondsSinceEpoch(endsAt)
          : null,
      leftMs: leftMs is int ? leftMs : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CookTimer &&
      other.id == id &&
      other.label == label &&
      other.detail == detail &&
      other.recipeId == recipeId &&
      other.stepId == stepId &&
      other.seconds == seconds &&
      other.addedMs == addedMs &&
      other.endsAt == endsAt &&
      other.leftMs == leftMs;

  @override
  int get hashCode => Object.hash(
    id,
    label,
    detail,
    recipeId,
    stepId,
    seconds,
    addedMs,
    endsAt,
    leftMs,
  );

  @override
  String toString() =>
      'CookTimer($id, $label, ${endsAt != null ? 'ends $endsAt' : 'paused ${leftMs}ms'})';
}

/// Timer ids double as notification ids (D-070). They sit in
/// [timerIdBase, timerIdBase + timerIdSpan): clear of the ids other
/// notifications (1e's prep reminders) will take, and small enough that the
/// notification plugin's `id * 16 + button` request codes still fit in a
/// Java int (the Reminders app's L-032).
const timerIdBase = 0x01000000;
const timerIdSpan = 0x00ffffff;

/// The id after [counter] (1-based), wrapping round within the range.
int timerIdFor(int counter) => timerIdBase + (counter - 1) % timerIdSpan + 1;

/// Soonest to finish first: done ones (they're ringing; the one that ended
/// first on top), then running ones by when they end, then paused ones by
/// the time they have left. Ties keep their order.
List<CookTimer> soonestFirst(Iterable<CookTimer> timers, DateTime now) {
  int rank(CookTimer t) => t.isDone(now) ? 0 : (t.isRunning ? 1 : 2);
  final list = [...timers];
  final index = {for (final (i, t) in list.indexed) t.id: i};
  list.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    final byTime = rank(a) == 2
        ? a.leftMs!.compareTo(b.leftMs!)
        : a.endsAt!.compareTo(b.endsAt!);
    return byTime != 0 ? byTime : index[a.id]!.compareTo(index[b.id]!);
  });
  return list;
}

/// "4:32", "0:05", "1:02:05": time left on a timer, rounded **up** to the
/// second, so it reads 0:00 only when the time is up.
String formatCountdown(Duration left) {
  final total = (left.inMilliseconds + 999) ~/ 1000;
  final h = total ~/ 3600, m = (total % 3600) ~/ 60, s = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}
