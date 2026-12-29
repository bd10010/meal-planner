import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/data/sync/live_updates.dart';

/// One opened connection, to break or to speak through.
class Conn {
  Conn(this.change, this.up, this.down);
  final void Function() change, up, down;
  bool closed = false;
}

/// Keeping the live connection alive (L-298). `testWidgets` for its fake clock,
/// where awaiting a `cancel()` never ends.
void main() {
  late List<Conn> opened;
  late LiveUpdates live;
  late int nudges;
  late StreamSubscription<void> sub;

  setUp(() {
    opened = [];
    nudges = 0;
    live = LiveUpdates(({required onChange, required onUp, required onDown}) {
      final c = Conn(onChange, onUp, onDown);
      opened.add(c);
      return () async => c.closed = true;
    });
  });

  void listen() => sub = live.nudges.listen((_) => nudges++);

  testWidgets('opens for the first listener, passes changes on, closes after '
      'the last', (tester) async {
    expect(opened, isEmpty);
    listen();
    opened.single.up();
    await tester.pump();
    expect(nudges, 0);
    opened.single.change();
    await tester.pump();
    expect(nudges, 1);
    unawaited(sub.cancel());
    expect(opened.single.closed, isTrue);
    await tester.pump(const Duration(minutes: 5));
    expect(opened, hasLength(1));
  });

  testWidgets('up, then an error (an expired sign-in): a new one, and a '
      'nudge for what was missed', (tester) async {
    listen();
    opened[0].up();
    opened[0].down();
    expect(opened[0].closed, isTrue);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(opened, hasLength(1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(opened, hasLength(2));
    expect(nudges, 0);
    opened[1].up();
    await tester.pump();
    expect(nudges, 1);
    // The old one has nothing to say any more.
    opened[0].change();
    opened[0].down();
    await tester.pump(const Duration(seconds: 20));
    expect(nudges, 1);
    expect(opened, hasLength(2));
    unawaited(sub.cancel());
  });

  testWidgets('breaking again and again waits longer each time; once it was '
      'steady, the short wait is back', (tester) async {
    listen();
    for (final seconds in [2, 5, 15, 60, 60]) {
      final n = opened.length;
      // It says it's up first: that alone doesn't bring back the short wait.
      opened.last.up();
      opened.last.down();
      await tester.pump(Duration(seconds: seconds - 1));
      expect(opened, hasLength(n), reason: '$seconds s');
      await tester.pump(const Duration(seconds: 1));
      expect(opened, hasLength(n + 1), reason: '$seconds s');
    }
    opened.last.up();
    await tester.pump(LiveUpdates.steady);
    final n = opened.length;
    opened.last.down();
    await tester.pump(const Duration(seconds: 2));
    expect(opened, hasLength(n + 1));
    unawaited(sub.cancel());
  });

  testWidgets('wake tries at once while it waits, and leaves a good one '
      'alone', (tester) async {
    listen();
    opened[0].up();
    live.wake();
    expect(opened, hasLength(1));
    opened[0].down();
    live.wake();
    expect(opened, hasLength(2));
    await tester.pump(const Duration(minutes: 2));
    expect(opened, hasLength(2));
    unawaited(sub.cancel());
    live.wake();
    expect(opened, hasLength(2));
  });

  testWidgets('resting (the app is away): no tries until wake', (tester) async {
    listen();
    // Broke, and waiting to try again when the app goes away.
    opened[0].down();
    live.rest();
    await tester.pump(const Duration(minutes: 5));
    expect(opened, hasLength(1));
    live.wake();
    expect(opened, hasLength(2));
    // Closed because the app went away.
    opened[1].up();
    live.rest();
    opened[1].down();
    await tester.pump(const Duration(minutes: 5));
    expect(opened, hasLength(2));
    live.wake();
    expect(opened, hasLength(3));
    opened[2].up();
    // And after it, breaks are repaired as before.
    opened[2].down();
    await tester.pump(LiveUpdates.waits.last);
    expect(opened, hasLength(4));
    unawaited(sub.cancel());
  });

  testWidgets('a new listener before the old one goes keeps it open: the '
      'sync service was made again', (tester) async {
    listen();
    opened.single.up();
    var other = 0;
    final second = live.nudges.listen((_) => other++);
    unawaited(sub.cancel());
    expect(opened.single.closed, isFalse);
    opened.single.change();
    await tester.pump();
    expect((nudges, other), (0, 1));
    unawaited(second.cancel());
    expect(opened.single.closed, isTrue);
  });

  testWidgets('stopping while it waits: no new one', (tester) async {
    listen();
    opened.single.down();
    unawaited(sub.cancel());
    await tester.pump(const Duration(minutes: 5));
    expect(opened, hasLength(1));
  });
}
