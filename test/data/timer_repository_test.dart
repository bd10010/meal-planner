// TimerRepository: every change saved, then the notifications told, in
// order (1f, D-070). Also the timers file itself.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/timers/timer_repository.dart';
import 'package:meal_planner/domain/timers/cook_timer.dart';
import 'package:meal_planner/services/timer_alerts.dart';

/// Remembers what each sync was told.
class RecordingAlerts extends NoTimerAlerts {
  final synced = <List<CookTimer>>[];

  @override
  Future<void> sync(List<CookTimer> timers, DateTime now) async =>
      synced.add(timers);
}

void main() {
  final t0 = DateTime(2026, 12, 16, 18);
  late DateTime now;
  late MemoryTimerStore store;
  late RecordingAlerts alerts;
  late TimerRepository repo;

  setUp(() {
    now = t0;
    store = MemoryTimerStore();
    alerts = RecordingAlerts();
    repo = TimerRepository(store, alerts, now: () => now);
  });

  CookTimer only() => repo.load().single;

  test('start saves a timer with a new id each time, and the notifications '
      'hear of it', () async {
    final a = repo.start(label: 'Rice', seconds: 600);
    final b = repo.start(
      label: 'Chili · step 3',
      seconds: 1200,
      detail: 'Simmer 20 minutes',
      recipeId: 'r1',
      stepId: 's3',
    );
    expect(a.id, timerIdFor(1));
    expect(b.id, timerIdFor(2));
    expect(repo.load(), [a, b]);
    expect(b.endsAt, t0.add(const Duration(minutes: 20)));
    await repo.settled;
    expect(alerts.synced.last, [a, b]);

    // A removed timer's id isn't given out again.
    repo.remove(b.id);
    expect(repo.start(label: 'Tea', seconds: 180).id, timerIdFor(3));
  });

  test('pause, resume, +1 min and reset change the saved timer', () async {
    final t = repo.start(label: 'Rice', seconds: 600);
    now = t0.add(const Duration(minutes: 4));
    repo.pause(t.id);
    expect(only().isPaused, isTrue);
    expect(only().leftAt(now), const Duration(minutes: 6));

    now = t0.add(const Duration(minutes: 30));
    repo.resume(t.id);
    expect(only().endsAt, now.add(const Duration(minutes: 6)));

    repo.plusMinute(t.id);
    expect(only().endsAt, now.add(const Duration(minutes: 7)));

    repo.reset(t.id);
    expect(only().isPaused, isTrue);
    expect(only().leftAt(now), const Duration(minutes: 10));
    await repo.settled;
    expect(alerts.synced.last, [only()]);
  });

  test('remove returns the timer for Undo; restore puts it back as it '
      'was, once', () async {
    final t = repo.start(label: 'Rice', seconds: 600);
    final removed = repo.remove(t.id);
    expect(removed, t);
    expect(repo.load(), isEmpty);
    expect(repo.remove(t.id), isNull);

    repo.restore(removed!);
    repo.restore(removed);
    expect(repo.load(), [t]);
    await repo.settled;
    expect(alerts.synced.last, [t]);
  });

  test("a notification's buttons: Stop takes the timer away, +1 min gives "
      'a ringing one another minute from now', () {
    final t = repo.start(label: 'Rice', seconds: 60);
    now = t0.add(const Duration(minutes: 5)); // ringing for 4 minutes
    repo.press(TimerButton.plusMinute, t.id);
    expect(only().endsAt, now.add(const Duration(minutes: 1)));
    expect(only().isDone(now), isFalse);

    repo.press(TimerButton.stop, t.id);
    expect(repo.load(), isEmpty);
    // A second tap (the notification hadn't gone yet) does nothing.
    repo.press(TimerButton.stop, t.id);
    expect(repo.load(), isEmpty);
  });

  test('tidy: a timer that rang and whose notification is gone goes; one '
      'still ringing, one just ended, and running ones stay', () async {
    final rang = repo.start(label: 'Rice', seconds: 60);
    final ringing = repo.start(label: 'Eggs', seconds: 60);
    final justEnded = repo.start(label: 'Tea', seconds: 115);
    final running = repo.start(label: 'Chili', seconds: 600);
    final paused = repo.start(label: 'Bread', seconds: 60);
    repo.pause(paused.id);
    now = t0.add(const Duration(minutes: 2));

    expect(repo.tidy({ringing.id}).map((t) => t.label), [
      ringing.label,
      justEnded.label,
      running.label,
      paused.label,
    ]);
    expect(repo.load().map((t) => t.id), isNot(contains(rang.id)));

    // Notifications off: nothing can be known, so nothing goes.
    now = t0.add(const Duration(hours: 1));
    expect(repo.tidy(null), hasLength(4));
    await repo.settled;
    expect(alerts.synced.last, hasLength(4));
  });

  group('FileTimerStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('timers_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps the timers and the id counter in timers.json', () {
      final file = FileTimerStore(dir);
      expect(file.read().timers, isEmpty);
      final r = TimerRepository(file, const NoTimerAlerts(), now: () => t0);
      final a = r.start(label: 'Rice', seconds: 600, detail: 'Lid on');
      r.start(label: 'Tea', seconds: 180);
      r.pause(a.id);

      final again = FileTimerStore(dir).read();
      expect(again.counter, 2);
      expect(again.timers, r.load());
      expect(again.timers.first.detail, 'Lid on');
      expect(File('${dir.path}/timers.json').existsSync(), isTrue);
    });

    test('a broken file reads as no timers rather than failing', () {
      File('${dir.path}/timers.json').writeAsStringSync('{"version": 1, "ti');
      expect(FileTimerStore(dir).read().timers, isEmpty);
      File('${dir.path}/timers.json').writeAsStringSync(
        '{"version": 1, "counter": 4, "timers": [{"id": "x"}, 7]}',
      );
      final f = FileTimerStore(dir).read();
      expect(f.timers, isEmpty);
      expect(f.counter, 4);
    });
  });
}
