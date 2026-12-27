import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/timers/cook_timer.dart';
import 'package:meal_planner/domain/timers/step_times.dart';

void main() {
  final t0 = DateTime(2026, 12, 16, 18, 0, 0);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));
  CookTimer start(int seconds, {int id = timerIdBase + 1}) =>
      CookTimer.start(id: id, label: 'Chili', seconds: seconds, now: t0);

  group('CookTimer', () {
    test('a running timer counts from its end time, and is done at it', () {
      final t = start(540);
      expect(t.isRunning, isTrue);
      expect(t.endsAt, at(540));
      expect(t.leftAt(at(0)), const Duration(seconds: 540));
      expect(t.leftAt(at(100)), const Duration(seconds: 440));
      expect(t.isDone(at(539)), isFalse);
      expect(t.isDone(at(540)), isTrue);
      expect(t.leftAt(at(600)), Duration.zero);
      expect(t.progressAt(at(270)), closeTo(0.5, 1e-9));
      expect(t.progressAt(at(900)), 1);
    });

    test('pause keeps the time left; resume runs it from then', () {
      final paused = start(540).pause(at(100));
      expect(paused.isPaused, isTrue);
      expect(paused.endsAt, isNull);
      // Time passing changes nothing while paused.
      expect(paused.leftAt(at(5000)), const Duration(seconds: 440));
      expect(paused.isDone(at(5000)), isFalse);
      final resumed = paused.resume(at(1000));
      expect(resumed.endsAt, at(1440));
      // Pausing twice, or resuming a running one, changes nothing.
      expect(paused.pause(at(2000)), paused);
      expect(resumed.resume(at(2000)), resumed);
      // A done timer can't be paused (it's ringing: Stop or +1 min).
      final done = start(60);
      expect(done.pause(at(70)), done);
    });

    test('+1 min: later end while running, more left while paused, a fresh '
        'minute once done', () {
      final t = start(540);
      final more = t.plus(at(100));
      expect(more.endsAt, at(600));
      expect(more.addedMs, 60000);
      expect(more.progressAt(at(300)), closeTo(0.5, 1e-9));

      final paused = t.pause(at(100)).plus(at(200));
      expect(paused.leftMs, 500000);
      expect(paused.isPaused, isTrue);

      final again = t.plus(at(700)); // rang at 540, +1 min at 700
      expect(again.endsAt, at(760));
      expect(again.isDone(at(700)), isFalse);
      expect(again.progressAt(at(730)), closeTo(0.5, 1e-9));
    });

    test('reset goes back to the length it was set to, paused', () {
      final t = start(540).plus(at(10)).plus(at(20));
      final r = t.reset();
      expect(r.isPaused, isTrue);
      expect(r.leftMs, 540000);
      expect(r.addedMs, 0);
      expect(r.resume(at(1000)).endsAt, at(1540));
    });

    test('JSON round trip; a broken entry reads as null', () {
      final running = CookTimer.start(
        id: timerIdBase + 7,
        label: 'Chili · step 3',
        detail: 'Simmer, covered.',
        recipeId: 'r1',
        stepId: 's3',
        seconds: 1800,
        now: t0,
      ).plus(at(5));
      final paused = start(60).pause(at(10));
      for (final t in [running, paused]) {
        expect(CookTimer.fromJson(t.toJson()), t);
      }
      expect(CookTimer.fromJson(null), isNull);
      expect(CookTimer.fromJson({'id': 1, 'label': 'x'}), isNull);
      // Both an end and time left, or neither: not a timer.
      expect(
        CookTimer.fromJson({
          'id': 1,
          'label': 'x',
          'seconds': 60,
          'endsAt': 5,
          'leftMs': 5,
        }),
        isNull,
      );
      expect(
        CookTimer.fromJson({'id': 1, 'label': 'x', 'seconds': 60}),
        isNull,
      );
    });

    test('soonest first: done, then running by end, then paused by time '
        'left', () {
      final a = start(600, id: 1); // ends at 600
      final b = start(300, id: 2); // ends at 300
      final c = start(60, id: 3); // done at 100
      final d = start(900, id: 4).pause(at(100)); // 800 s left
      final e = start(900, id: 5).pause(at(800)); // 100 s left
      final f = start(30, id: 6); // done first
      final order = soonestFirst([a, b, c, d, e, f], at(100));
      expect(order.map((t) => t.id), [6, 3, 2, 1, 5, 4]);
    });

    test('ids stay in their range, wrapping round', () {
      expect(timerIdFor(1), timerIdBase + 1);
      expect(timerIdFor(timerIdSpan), timerIdBase + timerIdSpan);
      expect(timerIdFor(timerIdSpan + 1), timerIdBase + 1);
      // The notification plugin's request codes (id * 16 + 15) fit an int.
      expect((timerIdBase + timerIdSpan) * 16 + 15, lessThan(1 << 31));
    });

    test('countdown text rounds up to the second', () {
      expect(formatCountdown(const Duration(seconds: 272)), '4:32');
      expect(formatCountdown(const Duration(milliseconds: 271001)), '4:32');
      expect(formatCountdown(const Duration(milliseconds: 1)), '0:01');
      expect(formatCountdown(Duration.zero), '0:00');
      expect(formatCountdown(const Duration(seconds: 3725)), '1:02:05');
    });
  });

  group('stepTimes', () {
    List<int> secs(String text) => [for (final t in stepTimes(text)) t.seconds];

    test('plain times, in reading order', () {
      expect(secs('Bake for 25 minutes.'), [1500]);
      expect(secs('Simmer 1 hour, stirring now and then.'), [3600]);
      expect(secs('Boil the pasta 9 mins, then drain.'), [540]);
      expect(secs('Microwave 30 seconds.'), [30]);
      expect(secs('Rest 10 min, then slice and grill 4 min per side.'), [
        600,
        240,
      ]);
      expect(secs('Cook 2 hrs.'), [7200]);
      expect(secs('Slow cook 8h.'), [28800]);
      expect(secs('Let it rest for a minute.'), [60]);
      expect(secs('Leave for an hour.'), [3600]);
      expect(secs('Simmer for twenty minutes.'), [1200]);
      expect(secs('Chill 30-minute dough.'), [1800]);
    });

    test('a range gives its lower end', () {
      expect(secs('Simmer for 20 to 25 minutes.'), [1200]);
      expect(secs('Sear 3-4 minutes per side.'), [180]);
      expect(secs('Sear 3–4 min per side.'), [180]);
      expect(secs('Roast 1 to 1 1/2 hours.'), [3600]);
      expect(secs('Bake 10 or 12 minutes.'), [600]);
    });

    test('fractions and halves', () {
      expect(secs('Bake 1 1/2 hours.'), [5400]);
      expect(secs('Bake 1½ hours.'), [5400]);
      expect(secs('Bake 1 ½ hours.'), [5400]);
      expect(secs('Rest ½ hour.'), [1800]);
      expect(secs('Bake 2.5 hours.'), [9000]);
      expect(secs('Bake an hour and a half.'), [5400]);
      expect(secs('Bake 1 and a half hours.'), [5400]);
      expect(secs('Rest half an hour.'), [1800]);
      expect(secs('Rest a half-hour.'), [1800]);
    });

    test('hours and minutes together are one time', () {
      expect(secs('Bake 1 hour 15 minutes.'), [4500]);
      expect(secs('Bake 1 hr and 15 mins.'), [4500]);
      expect(secs('Cook 2 minutes 30 seconds.'), [150]);
      // Not joined when the first isn't the bigger unit's worth.
      expect(secs('Bake 25 minutes, then 10 minutes more.'), [1500, 600]);
    });

    test('near misses: not timers', () {
      expect(secs('Preheat the oven to 400°F (200°C).'), isEmpty);
      expect(secs('Keeps 3 days in the fridge.'), isEmpty);
      expect(secs('Marinate overnight.'), isEmpty);
      expect(secs('Stir a second time.'), isEmpty);
      expect(secs('Add 2 handfuls of spinach.'), isEmpty);
      expect(secs('Add 2 mince pies.'), isEmpty);
      expect(secs('Cut into 1/2 inch pieces.'), isEmpty);
      expect(secs('Cook a few minutes.'), isEmpty);
      expect(secs('Freeze up to 3 months.'), isEmpty);
      // Too short to need a timer (Minimalist Baker, Pinch of Yum).
      expect(
        secs(
          'Boil for 30 minutes, then strain for 10 seconds and steam for '
          '10 minutes.',
        ),
        [1800, 600],
      );
      expect(secs('Beat until just mixed, 10-15 seconds or so.'), isEmpty);
      expect(secs('Whisk for 15 seconds.'), [15]);
    });

    test('each time once, at most three, the words kept', () {
      expect(secs('Stir every 5 minutes; 5 minutes more at the end.'), [300]);
      expect(secs('1 min, 2 min, 3 min, 4 min.'), [60, 120, 180]);
      expect(stepTimes('Simmer for 20 to 25 minutes, covered.'), [
        const StepTime(1200, '20 to 25 minutes'),
      ]);
    });
  });
}
