/// A receipt as the owner leaves it on the review screen (2b, D-067):
/// each line with what it is. Saving it adds the food to the pantry.
library;

import '../planner/day.dart';
import 'receipt_match.dart';
import 'receipt_ocr.dart';
import 'receipt_parser.dart';

/// One line and what it is.
class ReviewedLine {
  const ReviewedLine(
    this.item, {
    required this.kind,
    this.name = '',
    this.quantity,
    this.unit,
    this.remembered = false,
  });

  /// The app's guess, as the review starts.
  factory ReviewedLine.guessed(ReceiptItem item, ReceiptGuess g) =>
      ReviewedLine(
        item,
        kind: g.kind,
        name: g.name,
        quantity: g.quantity,
        unit: g.unit,
        remembered: g.remembered,
      );

  final ReceiptItem item;

  /// Food goes into the pantry; not food is left out; unknown is skipped
  /// (not remembered either).
  final ReceiptKind kind;

  /// What the pantry calls it (lower case), and how much was bought.
  final String name;
  final double? quantity;
  final String? unit;

  /// The guess came from the owner's answer on an earlier receipt.
  final bool remembered;

  /// The owner's answer: [kind] with this name and amount.
  ReviewedLine answered(
    ReceiptKind kind, {
    String? name,
    double? quantity,
    String? unit,
  }) => ReviewedLine(
    item,
    kind: kind,
    name: name ?? this.name,
    quantity: name != null ? quantity : this.quantity,
    unit: name != null ? unit : this.unit,
  );

  /// The text answers are remembered by.
  String get printedKey => receiptTextKey(item.text);
}

/// The whole receipt on the review screen.
class ReviewedReceipt {
  const ReviewedReceipt({
    this.store,
    required this.day,
    this.totalCents,
    this.subtotalCents,
    required this.lines,
    this.pages = const [],
  });

  final String? store;
  final Day day;

  /// The total printed (tax included), and the subtotal before tax.
  final int? totalCents, subtotalCents;
  final List<ReviewedLine> lines;

  /// What text recognition read, kept with the receipt.
  final List<OcrPage> pages;

  ReviewedReceipt copyWith({
    String? store,
    Day? day,
    List<ReviewedLine>? lines,
  }) => ReviewedReceipt(
    store: store ?? this.store,
    day: day ?? this.day,
    totalCents: totalCents,
    subtotalCents: subtotalCents,
    lines: lines ?? this.lines,
    pages: pages,
  );

  Iterable<ReviewedLine> of(ReceiptKind kind) =>
      lines.where((l) => l.kind == kind);

  /// What the lines add up to.
  int get linesCents => lines.fold(0, (sum, l) => sum + l.item.cents);

  /// How much of the subtotal no line accounts for, when it's enough to
  /// mean some rows weren't read: over \$1 and 5% of it. Bag fees and
  /// deposits are left out on purpose, so a little is always missing.
  /// Null without a subtotal.
  int? get unreadCents {
    final sub = subtotalCents;
    if (sub == null) return null;
    final gap = sub - linesCents;
    return gap.abs() <= 100 || gap.abs() <= sub * 0.05 ? null : gap;
  }
}
