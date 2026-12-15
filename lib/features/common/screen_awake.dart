import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the phone's screen on while any page that asked for it is open
/// (the recipe page, cook mode). Counted, so closing cook mode doesn't let
/// the screen sleep while the recipe page under it is still open.
///
/// Best effort: if the plugin fails (or in widget tests, which have no
/// plugins), the screen just dims as usual. Android drops the flag by itself
/// when the app goes to the background or the phone is locked.
abstract final class ScreenAwake {
  static int _holders = 0;

  /// How many open pages want the screen on.
  @visibleForTesting
  static int get holders => _holders;

  /// Call from `initState`; pair with [release] in `dispose`.
  static void acquire() {
    if (_holders++ == 0) _set(true);
  }

  static void release() {
    if (_holders == 0) return;
    if (--_holders == 0) _set(false);
  }

  static Future<void> _set(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {}
  }
}
