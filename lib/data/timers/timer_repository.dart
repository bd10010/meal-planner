// Cooking timers (1f, D-070): where they're kept, and every change to them.
//
// Timers live in a small JSON file in the app's documents folder, not in the
// database: they last minutes, belong to this phone only (nothing to share
// or sync, D-005), and a notification's button changes them from a separate
// Flutter engine (`lib/services/timer_buttons.dart`), which can't reach the
// app's database connection (the Reminders app's L-031). Every change reads
// the file first and writes it straight back, with nothing in between, so
// the app and a button only save over each other's change if both land in
// the same instant.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../domain/timers/cook_timer.dart';
import '../../services/timer_alerts.dart';

/// What the file holds: the timers, and the counter their ids come from.
class TimerFile {
  const TimerFile({this.counter = 0, this.timers = const []});

  final int counter;
  final List<CookTimer> timers;

  TimerFile copyWith({int? counter, List<CookTimer>? timers}) => TimerFile(
    counter: counter ?? this.counter,
    timers: timers ?? this.timers,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'counter': counter,
    'timers': [for (final t in timers) t.toJson()],
  };

  static TimerFile fromJson(Object? json) {
    if (json is! Map) return const TimerFile();
    final list = json['timers'];
    return TimerFile(
      counter: json['counter'] is int ? json['counter'] as int : 0,
      timers: [
        if (list is List)
          for (final t in list) ?CookTimer.fromJson(t),
      ],
    );
  }
}

/// Reads and writes the timers. Synchronous: the file is tiny, and a change
/// must be read and written with nothing in between.
abstract interface class TimerStore {
  TimerFile read();
  void write(TimerFile file);
}

/// `timers.json` in the app's documents folder.
class FileTimerStore implements TimerStore {
  FileTimerStore(Directory documents)
    : _file = File('${documents.path}${Platform.pathSeparator}timers.json');

  final File _file;

  @override
  TimerFile read() {
    try {
      if (!_file.existsSync()) return const TimerFile();
      return TimerFile.fromJson(jsonDecode(_file.readAsStringSync()));
    } catch (e) {
      // A broken file mustn't stop the app opening; its timers are lost.
      debugPrint('Timers: unreadable file ($e)');
      return const TimerFile();
    }
  }

  /// Written to a copy first, then renamed over the file, so a crash
  /// half-way leaves the old file whole.
  @override
  void write(TimerFile file) {
    final tmp = File('${_file.path}.tmp');
    tmp.writeAsStringSync(jsonEncode(file.toJson()), flush: true);
    tmp.renameSync(_file.path);
  }
}

/// For tests.
class MemoryTimerStore implements TimerStore {
  MemoryTimerStore([this.file = const TimerFile()]);

  TimerFile file;

  @override
  TimerFile read() => file;

  @override
  void write(TimerFile file) => this.file = file;
}

/// Every change to the timers. After each one, the notifications are made
/// to match ([TimerAlerts.sync]), one sync at a time, in order.
class TimerRepository {
  TimerRepository(this._store, this._alerts, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final TimerStore _store;
  final TimerAlerts _alerts;
  final DateTime Function() _now;

  Future<void> _syncing = Future.value();

  /// The timers as stored, in the order they were started.
  List<CookTimer> load() => _store.read().timers;

  /// Finished when the notifications match the last change.
  Future<void> get settled => _syncing;

  /// Starts a timer and returns it.
  CookTimer start({
    required String label,
    required int seconds,
    String? detail,
    String? recipeId,
    String? stepId,
  }) {
    late CookTimer started;
    _edit((f) {
      final counter = f.counter + 1;
      started = CookTimer.start(
        id: timerIdFor(counter),
        label: label,
        seconds: seconds,
        detail: detail,
        recipeId: recipeId,
        stepId: stepId,
        now: _now(),
      );
      return f.copyWith(counter: counter, timers: [...f.timers, started]);
    });
    return started;
  }

  List<CookTimer> pause(int id) => _change(id, (t, now) => t.pause(now));
  List<CookTimer> resume(int id) => _change(id, (t, now) => t.resume(now));
  List<CookTimer> plusMinute(int id) => _change(id, (t, now) => t.plus(now));
  List<CookTimer> reset(int id) => _change(id, (t, now) => t.reset());

  /// Stops a ringing timer, or cancels one: either way it's gone. Returns
  /// it, for Undo, or null if it was already gone.
  CookTimer? remove(int id) {
    CookTimer? removed;
    _edit((f) {
      removed = f.timers.where((t) => t.id == id).firstOrNull;
      return f.copyWith(timers: [...f.timers.where((t) => t.id != id)]);
    });
    return removed;
  }

  /// Undo for [remove]: puts it back as it was (a running one still ends
  /// when it would have).
  List<CookTimer> restore(CookTimer timer) => _edit(
    (f) => f.timers.any((t) => t.id == timer.id)
        ? f
        : f.copyWith(timers: [...f.timers, timer]),
  );

  /// A notification's button, from wherever it was tapped.
  void press(TimerButton button, int id) {
    switch (button) {
      case TimerButton.stop:
        remove(id);
      case TimerButton.plusMinute:
        plusMinute(id);
    }
  }

  /// When the app starts or comes back to the front: a timer that rang and whose
  /// notification is gone (swiped away, or stopped from the lock screen)
  /// was dealt with, so it goes too. [showing] is the ids of the timer
  /// notifications on screen, or null if that can't be known (notifications
  /// off): then nothing goes. A timer that ended in the last [grace] stays,
  /// since its alarm may still be on its way.
  List<CookTimer> tidy(
    Set<int>? showing, {
    Duration grace = const Duration(seconds: 10),
  }) {
    if (showing == null) {
      _queueSync();
      return load();
    }
    final now = _now();
    return _edit(
      (f) => f.copyWith(
        timers: [
          for (final t in f.timers)
            if (!(t.isDone(now.subtract(grace)) && !showing.contains(t.id))) t,
        ],
      ),
    );
  }

  /// Makes the notifications match the timers now (when the app starts).
  Future<void> syncAlerts() {
    _queueSync();
    return _syncing;
  }

  List<CookTimer> _change(
    int id,
    CookTimer Function(CookTimer t, DateTime now) change,
  ) {
    final now = _now();
    return _edit(
      (f) => f.copyWith(
        timers: [for (final t in f.timers) t.id == id ? change(t, now) : t],
      ),
    );
  }

  /// Reads the file, changes it, writes it back, then syncs.
  List<CookTimer> _edit(TimerFile Function(TimerFile f) change) {
    final before = _store.read();
    final after = change(before);
    if (!identical(after, before)) _store.write(after);
    _queueSync();
    return after.timers;
  }

  void _queueSync() {
    _syncing = _syncing.then((_) async {
      try {
        // What's stored when the sync runs: a later change is included.
        await _alerts.sync(load(), _now());
      } catch (e, st) {
        // The timers still work in the app; only the notifications failed.
        debugPrint('Timer notifications failed: $e\n$st');
      }
    });
  }
}
