import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/receipts/receipt_ocr.dart';

/// Taking photos of a receipt and reading their text (2b, D-066): the only
/// code that talks to ML Kit, so tests put a fake in its place.
abstract interface class ReceiptScanner {
  /// Opens the scanner. The photos taken (or picked from the gallery), or
  /// null when the owner backed out. At most [pages] photos (a nutrition
  /// label is one, D-200); null: as many as a long receipt needs.
  Future<List<String>?> scan({int? pages});

  /// The text on one photo.
  Future<OcrPage> read(String photo);

  /// Deletes the photos once read: only their text is kept.
  Future<void> discard(List<String> photos);
}

/// Google's document scanner (it finds the receipt's edges, crops and
/// straightens it, in Google Play services' own screen, so the app needs
/// no camera permission) and on-device text recognition (Latin script).
class MlKitReceiptScanner implements ReceiptScanner {
  const MlKitReceiptScanner();

  /// A long receipt can take several photos, top to bottom.
  static const maxPhotos = 5;

  @override
  Future<List<String>?> scan({int? pages}) async {
    final scanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormats: const {DocumentFormat.jpeg},
        pageLimit: pages ?? maxPhotos,
        mode: ScannerMode.full,
        isGalleryImport: true,
      ),
    );
    try {
      final images = (await scanner.scanDocument()).images ?? const [];
      return images.isEmpty ? null : images;
    } on PlatformException catch (e) {
      // The plugin's word for the owner backing out.
      if (e.message == 'Operation cancelled') return null;
      rethrow;
    } finally {
      await scanner.close();
    }
  }

  @override
  Future<OcrPage> read(String photo) async {
    final recognizer = TextRecognizer();
    try {
      final text = await recognizer.processImage(
        InputImage.fromFilePath(photo),
      );
      return OcrPage([
        for (final block in text.blocks)
          for (final l in block.lines)
            OcrLine(
              l.text,
              left: l.boundingBox.left,
              top: l.boundingBox.top,
              right: l.boundingBox.right,
              bottom: l.boundingBox.bottom,
              slope: slopeOf(l.cornerPoints),
            ),
      ]);
    } finally {
      await recognizer.close();
    }
  }

  @override
  Future<void> discard(List<String> photos) async {
    for (final p in photos) {
      try {
        await File(p).delete();
      } on FileSystemException {
        // Already gone: the scanner's cache is the system's to clear.
      }
    }
  }
}

/// How much a line's top edge goes down per pixel to the right, from its
/// corner points (clockwise from the top left); 0 when it can't be told.
double slopeOf(List<Point<int>> corners) {
  if (corners.length < 2) return 0;
  final (a, b) = (corners[0], corners[1]);
  final dx = b.x - a.x;
  return dx <= 0 ? 0 : (b.y - a.y) / dx;
}
