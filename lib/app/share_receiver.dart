import 'package:flutter/services.dart';

import '../importers/links.dart';

/// Links shared to the app from another app (Chrome: Share → Meal Planner).
///
/// The Android side (`MainActivity.kt`) keeps the shared text until Dart
/// asks for it (`takeSharedText`), so a share that starts the app isn't
/// lost while Flutter starts. A share while the app is running makes it
/// call `shareWaiting`, and the text is fetched the same way.
class ShareReceiver {
  ShareReceiver({required this.onLink, required this.onNotALink});

  static const channel = MethodChannel('meal_planner/share');

  final void Function(Uri link) onLink;

  /// Something was shared, but it held no link.
  final void Function() onNotALink;

  void start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'shareWaiting') await _take();
    });
    _take();
  }

  void stop() => channel.setMethodCallHandler(null);

  Future<void> _take() async {
    final String? text;
    try {
      text = await channel.invokeMethod<String>('takeSharedText');
    } on MissingPluginException {
      return; // Widget tests, which have no Android side.
    } on PlatformException {
      return;
    }
    if (text == null || text.trim().isEmpty) return;
    final link = firstWebLink(text);
    link == null ? onNotALink() : onLink(link);
  }
}
