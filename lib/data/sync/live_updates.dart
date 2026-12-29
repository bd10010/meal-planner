import 'dart:async';

/// Closes a live connection.
typedef CloseLive = Future<void> Function();

/// Opens one. It calls [onChange] for each change it hears about,
/// [onUp] when it's listening, and [onDown] when it stopped or never
/// started, which may come after [onUp].
typedef OpenLive =
    CloseLive Function({
      required void Function() onChange,
      required void Function() onUp,
      required void Function() onDown,
    });

/// Keeps a live connection open while someone listens to [nudges], and
/// opens a new one when it breaks (L-298). Supabase's own channel doesn't
/// always: one joined with an expired sign-in stays "joined" and silent.
class LiveUpdates {
  LiveUpdates(this._open);

  final OpenLive _open;

  /// How long to wait before each new try; the last one repeats.
  static const waits = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 60),
  ];

  /// Up this long, the next break starts at the first wait again. Not at
  /// once: a refused connection first says it's up.
  static const steady = Duration(seconds: 30);

  /// Something changed on the server, or changes may have been missed.
  Stream<void> get nudges => _nudges.stream;
  late final _nudges = StreamController<void>.broadcast(
    onListen: _connect,
    onCancel: _disconnect,
  );

  CloseLive? _close;
  Timer? _retry;
  Timer? _steady;
  int _breaks = 0;
  bool _resting = false;

  /// Which connection counts: one closed already has nothing to say.
  int _current = 0;

  void _connect() {
    final id = ++_current;
    bool now() => id == _current;
    final close = _open(
      onChange: () {
        if (now()) _nudges.add(null);
      },
      onUp: () {
        if (!now()) return;
        _steady?.cancel();
        _steady = Timer(steady, () => _breaks = 0);
        // What changed while it was down.
        if (_breaks > 0) _nudges.add(null);
      },
      onDown: () {
        if (!now()) return;
        _drop();
        if (_resting) return;
        final wait = waits[_breaks.clamp(0, waits.length - 1)];
        _breaks++;
        _retry = Timer(wait, _connect);
      },
    );
    // It may have broken while opening.
    if (now()) {
      _close = close;
    } else {
      unawaited(close());
    }
  }

  /// The app isn't in front: no new tries, which would only use the
  /// battery (Android cuts its network anyway). Supabase closes the
  /// connection itself.
  void rest() {
    _resting = true;
    _retry?.cancel();
  }

  /// The app is in front again: opens a new one now if it's down.
  void wake() {
    _resting = false;
    if (_nudges.hasListener && _close == null) {
      _retry?.cancel();
      _connect();
    }
  }

  void _drop() {
    _current++;
    _steady?.cancel();
    final close = _close;
    _close = null;
    if (close != null) unawaited(close());
  }

  void _disconnect() {
    _retry?.cancel();
    _drop();
    _breaks = 0;
  }
}
