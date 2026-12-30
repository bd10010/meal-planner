import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/receipts/receipt_ocr.dart';

/// What text recognition read on each receipt, kept as a file on the phone
/// (2b, D-068): every scan, saved or not, so the rules can be calibrated on
/// the owner's real receipts. Only the text: the photos aren't kept.
abstract interface class ReceiptTextLog {
  Future<void> keep(List<OcrPage> pages, DateTime at);
}

/// Writes `receipts/<yyyyMMdd-HHmmss>.json` (or [folder]'s: `labels` for
/// nutrition labels, D-200; `recipes` for recipe photos, D-355) in the app's own folder on the phone's storage
/// (`/sdcard/Android/data/com.personal.meal_planner/files/`), which
/// `adb pull` can read over USB.
class FileReceiptTextLog implements ReceiptTextLog {
  const FileReceiptTextLog({this.folder = 'receipts'});

  final String folder;

  @override
  Future<void> keep(List<OcrPage> pages, DateTime at) async {
    try {
      final root = await getExternalStorageDirectory();
      if (root == null) return;
      final dir = Directory('${root.path}/$folder');
      await dir.create(recursive: true);
      final name = DateFormat('yyyyMMdd-HHmmss').format(at);
      await File(
        '${dir.path}/$name.json',
      ).writeAsString(jsonEncode([for (final p in pages) p.toJson()]));
    } on Object catch (e) {
      // Only for calibrating: the review never waits on it.
      debugPrint("The scan's text wasn't kept: $e");
    }
  }
}
