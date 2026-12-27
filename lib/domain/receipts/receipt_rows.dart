/// Rebuilding a receipt's printed rows from what text recognition read
/// (2b, D-066). The recogniser groups text by how it looks, not by rows:
/// on a receipt the names and the prices usually come back as two columns
/// of separate lines, so a row is put back together from the lines' places
/// on the page.
library;

import 'dart:math' as math;

import 'receipt_ocr.dart';

/// One piece of a row, left to right.
class RowPart {
  const RowPart(this.text, this.left, this.right);

  final String text;
  final double left, right;
}

/// One printed row of a receipt.
class ReceiptRow {
  const ReceiptRow(this.parts);

  /// A row typed out in a test: its pieces, far apart.
  factory ReceiptRow.of(List<String> texts) => ReceiptRow([
    for (final (i, t) in texts.indexed) RowPart(t, i * 1000.0, i * 1000 + 500),
  ]);

  final List<RowPart> parts;

  /// The row's pieces in order, two spaces apart.
  String get text => parts.map((p) => p.text.trim()).join('  ');

  @override
  String toString() => 'ReceiptRow($text)';
}

/// The rows of one page, top to bottom.
List<ReceiptRow> rowsOf(OcrPage page) {
  final lines = [
    for (final l in page.lines)
      if (l.text.trim().isNotEmpty && l.height > 0) l,
  ];
  if (lines.isEmpty) return const [];

  // A crooked photo: rows go down (or up) to the right. Straighten by the
  // usual slope of the lines, so a row's pieces line up again.
  final slope = _median([for (final l in lines) l.slope]).clamp(-0.3, 0.3);
  double level(OcrLine l) => l.centerY - l.centerX * slope;

  final height = _median([for (final l in lines) l.height]);
  final sorted = [...lines]..sort((a, b) => level(a).compareTo(level(b)));

  final rows = <_Row>[];
  for (final l in sorted) {
    final y = level(l);
    // The row this line belongs to: one whose middle is within half a
    // line's height, with nothing already where this line is across the
    // page (two pieces in the same place are two rows).
    _Row? row;
    for (final r in rows.reversed) {
      if (y - r.y > height) break;
      if ((y - r.y).abs() <= height * 0.5 && !r.overlaps(l)) {
        row = r;
        break;
      }
    }
    if (row == null) {
      rows.add(_Row(l, y));
    } else {
      row.add(l, y);
    }
  }
  rows.sort((a, b) => a.y.compareTo(b.y));
  return [for (final r in rows) r.toRow()];
}

/// The rows of several photos of one receipt, in order. Where a photo
/// starts with rows the one before ended with (the photos overlap), those
/// rows are kept once.
List<ReceiptRow> rowsOfPages(List<OcrPage> pages) {
  final out = <ReceiptRow>[];
  for (final page in pages) {
    final rows = rowsOf(page);
    out.addAll(rows.skip(_overlap(out, rows)));
  }
  return out;
}

/// How many rows at the start of [next] repeat the end of [before]: the
/// longest run of at least two (one alike could be two of the same item).
int _overlap(List<ReceiptRow> before, List<ReceiptRow> next) {
  final most = math.min(math.min(before.length, next.length), 12);
  for (var n = most; n >= 2; n--) {
    var same = true;
    for (var i = 0; i < n && same; i++) {
      same = _alike(before[before.length - n + i], next[i]);
    }
    if (same) return n;
  }
  return 0;
}

bool _alike(ReceiptRow a, ReceiptRow b) {
  String plain(ReceiptRow r) =>
      r.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final (x, y) = (plain(a), plain(b));
  return x.isNotEmpty && x == y;
}

double _median(List<double> values) {
  if (values.isEmpty) return 0;
  final s = [...values]..sort();
  return s[s.length ~/ 2];
}

class _Row {
  _Row(OcrLine first, this.y) : lines = [first];

  final List<OcrLine> lines;

  /// The middle of the row, straightened: the average of its lines'.
  double y;

  void add(OcrLine l, double level) {
    y = (y * lines.length + level) / (lines.length + 1);
    lines.add(l);
  }

  bool overlaps(OcrLine l) => lines.any((o) {
    final shared = math.min(o.right, l.right) - math.max(o.left, l.left);
    return shared > math.min(o.right - o.left, l.right - l.left) * 0.3;
  });

  ReceiptRow toRow() {
    final parts = [...lines]..sort((a, b) => a.left.compareTo(b.left));
    return ReceiptRow([
      for (final l in parts) RowPart(l.text.trim(), l.left, l.right),
    ]);
  }
}
