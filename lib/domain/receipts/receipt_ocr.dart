/// What text recognition read on a receipt, as plain data (2b, D-066): no
/// Flutter or ML Kit types, so the rules that read it can be unit-tested,
/// and the text can be kept with the receipt (to read again when the rules
/// get better, and to calibrate them on real receipts).
library;

/// One line of text as the recogniser grouped it, with where it is on the
/// page in pixels. On a receipt a "line" is often only part of a row: the
/// name and the price usually come as separate lines.
class OcrLine {
  const OcrLine(
    this.text, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.slope = 0,
  });

  final String text;
  final double left, top, right, bottom;

  /// How much the line's top edge goes down per pixel to the right (0 for
  /// a level line): from its corner points, so a page photographed a
  /// little crooked can be put straight.
  final double slope;

  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;

  Map<String, Object?> toJson() => {
    't': text,
    'b': [left, top, right, bottom].map(_round).toList(),
    if (slope != 0) 's': double.parse(slope.toStringAsFixed(4)),
  };

  factory OcrLine.fromJson(Map<String, Object?> json) {
    final b = [for (final v in json['b']! as List) (v as num).toDouble()];
    return OcrLine(
      json['t']! as String,
      left: b[0],
      top: b[1],
      right: b[2],
      bottom: b[3],
      slope: (json['s'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  String toString() => 'OcrLine($text @ $left,$top–$right,$bottom)';
}

/// One photo of a receipt (a long receipt may take several).
class OcrPage {
  const OcrPage(this.lines);

  final List<OcrLine> lines;

  Map<String, Object?> toJson() => {
    'lines': [for (final l in lines) l.toJson()],
  };

  factory OcrPage.fromJson(Map<String, Object?> json) => OcrPage([
    for (final l in json['lines']! as List)
      OcrLine.fromJson((l as Map).cast<String, Object?>()),
  ]);
}

num _round(double v) => v == v.roundToDouble() ? v.round() : v;
