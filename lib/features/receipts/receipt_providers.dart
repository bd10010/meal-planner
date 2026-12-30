import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../services/receipt_scanner.dart';
import '../../services/receipt_text_log.dart';
import '../common/snack.dart';

/// The scanner and text recognition (2b, D-066). Tests put a fake here.
final receiptScannerProvider = Provider<ReceiptScanner>(
  (ref) => const MlKitReceiptScanner(),
);

/// Where each scan's text is kept for calibrating (D-068). Tests record.
final receiptTextLogProvider = Provider<ReceiptTextLog>(
  (ref) => const FileReceiptTextLog(),
);

/// Where each nutrition label's text is kept, the same way (D-200).
final labelTextLogProvider = Provider<ReceiptTextLog>(
  (ref) => const FileReceiptTextLog(folder: 'labels'),
);

/// Where each photographed recipe's text is kept, the same way (D-355).
final recipeTextLogProvider = Provider<ReceiptTextLog>(
  (ref) => const FileReceiptTextLog(folder: 'recipes'),
);

/// Opens the scanner, then the receipt's review with the photos taken.
/// [router] and [messenger] are taken before the sheet that asked closed.
Future<void> scanReceiptInteractive(
  ReceiptScanner scanner,
  GoRouter router,
  ScaffoldMessengerState messenger,
) async {
  final List<String>? photos;
  try {
    photos = await scanner.scan();
  } on Object catch (e) {
    // A message of its own, so a report says which way it failed (L-031).
    showSnackOn(messenger, "The receipt scanner couldn't start ($e)");
    return;
  }
  if (photos == null || photos.isEmpty) return;
  await router.push(Paths.receipt, extra: photos);
}
