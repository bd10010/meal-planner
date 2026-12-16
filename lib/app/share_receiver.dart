import 'package:flutter/services.dart';

/// Text shared to the app from another app: a link (Chrome: Share → Meal
/// Planner), or a recipe's text (selected text → Share, or "Add recipe" in
/// the text selection menu). What it holds is decided by `readShared`.
///
/// The Android side (`MainActivity.kt`) keeps the text and the share's
/// subject until Dart asks for them (`takeShared`), so a share that starts
/// the app isn't lost while Flutter starts. A share while the app is
/// running makes it call `shareWaiting`, and it's fetched the same way.
class ShareReceiver {
  ShareReceiver({required this.onShared});

  static const channel = MethodChannel('meal_planner/share');

  /// [subject] is usually the shared page's title, when the app sent one.
  final void Function(String text, String? subject) onShared;

  void start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'shareWaiting') await _take();
    });
    _take();
  }

  void stop() => channel.setMethodCallHandler(null);

  /// Opens Android's share sheet with [text] (the shopping list, D-036).
  /// False when there's no Android side to do it (widget tests).
  static Future<bool> shareText(String text, {String? subject}) async {
    try {
      await channel.invokeMethod<bool>('shareText', {
        'text': text,
        'subject': subject,
      });
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> _take() async {
    final Map<String, String?>? shared;
    try {
      shared = await channel.invokeMapMethod<String, String?>('takeShared');
    } on MissingPluginException {
      return; // Widget tests, which have no Android side.
    } on PlatformException {
      return;
    }
    final text = shared?['text'];
    if (text == null || text.trim().isEmpty) return;
    onShared(text, shared?['subject']);
  }
}
