import 'package:flutter/services.dart';

/// What's shared to the app from another app: a link (Chrome: Share →
/// Meal Planner), a recipe's text (selected text → Share, or "Add recipe"
/// in the text selection menu), or a recipe file another phone sent
/// (`.mealplan`, opened from Messages, WhatsApp or Files, 5a, D-275).
/// What text holds is decided by `readShared`.
///
/// The Android side (`MainActivity.kt`) keeps the share until Dart asks
/// for it (`takeShared`), so a share that starts the app isn't lost while
/// Flutter starts. A share while the app is running makes it call
/// `shareWaiting`, and it's fetched the same way.
class ShareReceiver {
  ShareReceiver({required this.onShared, required this.onFile});

  static const channel = MethodChannel('meal_planner/share');

  /// [subject] is usually the shared page's title, when the app sent one.
  final void Function(String text, String? subject) onShared;

  /// A file's bytes, or null with [error] when it couldn't be read (too
  /// big, or the other app took it back).
  final void Function(Uint8List? bytes, String? error) onFile;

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

  /// Opens Android's share sheet with a file named [name] (a recipe,
  /// D-275), leaving Meal Planner off the list. False when there's no
  /// Android side, or it couldn't write the file.
  static Future<bool> shareFile(
    Uint8List bytes, {
    required String name,
    String? subject,
  }) async {
    try {
      return await channel.invokeMethod<bool>('shareFile', {
            'bytes': bytes,
            'name': name,
            'subject': subject,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> _take() async {
    final Map<String, Object?>? shared;
    try {
      shared = await channel.invokeMapMethod<String, Object?>('takeShared');
    } on MissingPluginException {
      return; // Widget tests, which have no Android side.
    } on PlatformException {
      return;
    }
    if (shared == null) return;
    if (shared['file'] case final Uint8List bytes) {
      onFile(bytes, null);
      return;
    }
    if (shared['fileError'] case final String error) {
      onFile(null, error);
      return;
    }
    final text = shared['text'];
    if (text is! String || text.trim().isEmpty) return;
    final subject = shared['subject'];
    onShared(text, subject is String ? subject : null);
  }
}
