/// Reading a receipt's rows (2b, D-066, D-004): which rows are things
/// bought, at what price, with which weight or count, and the store, the
/// day and the total. Nothing here says what an item is (receipt_match.dart
/// does), and nothing is saved: the owner reviews it first (D-004).
///
/// The rules are written from what receipts usually print, not yet from
/// the owner's own (they're collecting some, D-064): expect them to change
/// once real Kroger and Publix receipts have been read (L-040, L-042).
library;

import 'dart:math' as math;

import '../planner/day.dart';
import 'receipt_rows.dart';

/// One thing bought.
class ReceiptItem {
  const ReceiptItem(
    this.text,
    this.cents, {
    this.saved = 0,
    this.count,
    this.weight,
    this.weightUnit,
    this.row = 0,
  });

  /// As printed, without its price, item code or tax letter ("KRO WHOLE
  /// MILK GAL"). Empty when nothing readable was printed before the price.
  final String text;

  /// What was paid, with the savings printed under it taken off.
  final int cents;

  /// Savings printed under it (coupons, card prices), already taken off.
  final int saved;

  /// "2 @ 1.99": how many were bought.
  final double? count;

  /// "2.31 lb @ 0.59 /lb": the weight bought, in [weightUnit] (a units.dart
  /// key: lb, oz, kg).
  final double? weight;
  final String? weightUnit;

  /// Where it was on the receipt (the row's index).
  final int row;

  ReceiptItem copyWith({
    String? text,
    int? cents,
    int? saved,
    double? count,
    double? weight,
    String? weightUnit,
  }) => ReceiptItem(
    text ?? this.text,
    cents ?? this.cents,
    saved: saved ?? this.saved,
    count: count ?? this.count,
    weight: weight ?? this.weight,
    weightUnit: weightUnit ?? this.weightUnit,
    row: row,
  );

  @override
  String toString() =>
      'ReceiptItem($text, $cents${saved > 0 ? ' -$saved' : ''}'
      '${count != null ? ' ×$count' : ''}'
      '${weight != null ? ' $weight $weightUnit' : ''})';
}

/// What a receipt says.
class ReceiptDraft {
  const ReceiptDraft({
    this.store,
    this.date,
    this.totalCents,
    this.subtotalCents,
    required this.items,
  });

  /// One of [receiptStores]' names, when the receipt names one.
  final String? store;

  /// The day printed on it, if one could be read.
  final Day? date;

  /// The total paid (tax included), and the total before tax.
  final int? totalCents, subtotalCents;

  final List<ReceiptItem> items;

  /// What the items add up to.
  int get itemsCents => items.fold(0, (sum, i) => sum + i.cents);
}

/// Reads a receipt (D-004: rules now, a model or an AI later, behind this).
abstract interface class ReceiptParser {
  /// [today] keeps a misread date from landing in the future.
  ReceiptDraft parse(List<ReceiptRow> rows, {required Day today});
}

/// The rules (D-066).
class RuleReceiptParser implements ReceiptParser {
  const RuleReceiptParser();

  @override
  ReceiptDraft parse(List<ReceiptRow> rows, {required Day today}) {
    final texts = [for (final r in rows) _tidy(r.text)];

    // Where the items end: the first subtotal, total or payment row.
    var end = texts.indexWhere(_endsItems);
    if (end < 0) end = texts.length;

    final tokens = <_Token>[
      for (var i = 0; i < end; i++) ?_tokenOf(texts[i], i),
    ];
    final items = _items(tokens);

    // The amounts on the rows after the items whose words are [words]
    // alone: the largest (a "Grand Total" is more than an "Order Total").
    int? find(RegExp words) {
      int? most;
      for (var i = end; i < texts.length; i++) {
        final p = _price(texts[i]);
        if (p == null || p.cents <= 0 || !words.hasMatch(_bare(p.before))) {
          continue;
        }
        if (most == null || p.cents > most) most = p.cents;
      }
      return most;
    }

    final itemRows = {for (final i in items) i.row};
    return ReceiptDraft(
      store: storeIn([
        for (var i = 0; i < texts.length; i++)
          if (!itemRows.contains(i)) texts[i],
      ]),
      date: dateIn(texts, today: today),
      subtotalCents: find(_subtotal),
      totalCents: find(_total),
      items: items,
    );
  }
}

// ---------------------------------------------------------------------------
// Rows, one at a time.

/// A price at the end of a row: "3.49", "3.49 B", "$3.49", "1.00-", "-1.00",
/// "3,49" (a misread point), "3.29 8" (the tax letter B read as 8, as on
/// the owner's Kroger receipt). Not "2.31 lb" (a weight).
final _priceAtEnd = RegExp(
  r'(?:^|\s)(-\s?)?\$?\s?(\d{1,4})\s?[.,]\s?(\d{2})\s?(-)?'
  r'(?:\s?(?!(?:lb|lbs|kg|oz|ea|ct|pk|qt|gal)\b)[a-z*]{1,2}|\s8)?\s*$',
  caseSensitive: false,
);

/// A weight row: "2.31 lb @ 0.59 /lb", "1.5 LB @ $3.99/LB", "0.84 kg @ 2.18/kg",
/// and Kroger's "0.56 (0.57) lb @ 0.99 /lb" (the weight, then the gross),
/// whose last "lb" text recognition reads as "1b" or "Tb".
final _weightRow = RegExp(
  r'(\d+(?:[.,]\d+)?)\s?(?:\(\s?\d+(?:[.,]\d+)?\s?\)\s?)?(lb|lbs|kg|oz)\.?\s*'
  r'(?:@|at)\s*\$?\s?(\d*[.,]\d{2})\s*/\s*(lb|kg|oz|1b|ib|tb)',
  caseSensitive: false,
);

/// A count row: "2 @ 1.99", "3 @ 2/5.00", "2 @ $1.25 ea".
final _countRow = RegExp(
  r'^(\d{1,3})\s*(?:@|at)\s*(?:(\d{1,2})\s?/\s?)?\$?\s?(\d*[.,]\d{2})',
  caseSensitive: false,
);

/// Rows that end the items: the subtotal, the total, a payment. Matched
/// on the whole description, so "TOTAL CEREAL" is an item (L-029).
final _subtotal = RegExp(r'^sub\s?-?\s?total$', caseSensitive: false);
final _total = RegExp(
  r'^(?:(?:grand|order|sale|sales|net|purchase|your)\s)?'
  r'(?:total|balance|balance due|amount due|total due)$',
  caseSensitive: false,
);

/// A payment row: every word of its description is one of these, and
/// one of [_payingWords] is there ("VISA", "CASH TEND", "Credit Payment",
/// "CHANGE DUE"); not "CHANGE MAKER CANDY" (L-029).
const _paymentWords = {
  ..._payingWords,
  'due',
  'paid',
  'purchase',
  'sale',
  'back',
  'us',
  'chip',
  'contactless',
  'approved',
  'auth',
  'acct',
  'account',
  'ref',
  'card',
  'master',
  'american',
  'express',
  'food',
  'cashback',
  'amount',
  'your',
};
const _payingWords = {
  'cash',
  'change',
  'visa',
  'mastercard',
  'amex',
  'discover',
  'debit',
  'credit',
  'ebt',
  'snap',
  'tend',
  'tender',
  'tendered',
  'payment',
};

bool _isPayment(String description) {
  final words = [
    for (final w in description.toLowerCase().split(RegExp('[^a-z]+')))
      if (w.length >= 2) w,
  ];
  return words.isNotEmpty &&
      words.every(_paymentWords.contains) &&
      words.any(_payingWords.contains);
}

/// Savings lines: under an item, a discount on it; after the total, a
/// summary (ignored).
final _savingsWords = RegExp(
  r'\b(savings?|saved|save|sc|mc|coupon|cpn|discount|disc|promo|promotion|'
  r'markdown|bogo|loyalty|card price|reward)\b',
  caseSensitive: false,
);

/// Rows with a price that aren't things bought (D-064 layer 1).
final _notBought = RegExp(
  r'\b(tax|taxes|sales tax|bottle deposit|btl dep|deposit|crv|'
  r'fuel points?|points|round\s?up|donation|cash back|cashback)\b',
  caseSensitive: false,
);

/// A bag fee, as the whole description ("BAG FEE", "2 PAPER BAGS"); not
/// "BAGELS" or "BAG SALAD" (L-029).
final _bagFee = RegExp(
  r'^(\d+\s?)?(paper |plastic |reusable |carryout |checkout )?bags?'
  r'( fee| charge| tax)?$',
  caseSensitive: false,
);

bool _endsItems(String t) {
  final words = _bare(_price(t)?.before ?? t);
  return _subtotal.hasMatch(words) ||
      _total.hasMatch(words) ||
      _isPayment(words);
}

/// A description without the stars and colons around totals ("****
/// BALANCE", "TOTAL:").
String _bare(String t) => t
    .replaceAll(RegExp(r'[*:#=.\-]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _tidy(String t) => t.replaceAll(RegExp(r'\s+'), ' ').trim();

({int cents, String before})? _price(String t) {
  final m = _priceAtEnd.firstMatch(t);
  if (m == null) return null;
  final cents = int.parse(m[2]!) * 100 + int.parse(m[3]!);
  final negative = m[1] != null || m[4] != null;
  return (
    cents: negative ? -cents : cents,
    before: t.substring(0, m.start).trim(),
  );
}

double _number(String s) => double.parse(s.replaceAll(',', '.'));

int _centsOf(String s) =>
    (_number(s.startsWith('.') ? '0$s' : s) * 100).round();

/// What one row is.
sealed class _Token {
  const _Token(this.row);
  final int row;
}

/// A description and its price.
class _Item extends _Token {
  const _Item(this.text, this.cents, super.row);
  final String text;
  final int cents;
}

/// Only a description: its price may come on the next row (a weight).
class _Name extends _Token {
  const _Name(this.text, super.row);
  final String text;
}

/// A weight or a count, perhaps with the price.
class _Measure extends _Token {
  const _Measure(
    super.row, {
    this.cents,
    this.count,
    this.weight,
    this.unit,
    required this.expect,
  });
  final int? cents;
  final double? count;
  final double? weight;
  final String? unit;

  /// What it should cost by its own arithmetic (weight × price a pound).
  final int expect;
}

/// Money off the item above.
class _Saving extends _Token {
  const _Saving(this.cents, super.row);
  final int cents;
}

_Token? _tokenOf(String t, int row) {
  if (t.isEmpty) return null;
  final price = _price(t);

  final w = _weightRow.firstMatch(t);
  if (w != null) {
    final weight = _number(w[1]!);
    final unit = switch (w[2]!.toLowerCase()) {
      'lbs' => 'lb',
      final u => u,
    };
    final each = _centsOf(w[3]!);
    final after = t.substring(w.end);
    return _Measure(
      row,
      weight: weight,
      unit: unit,
      cents: _price(after)?.cents,
      expect: (weight * each).round(),
    );
  }
  final c = _countRow.firstMatch(t);
  if (c != null) {
    final count = double.parse(c[1]!);
    final forN = c[2] != null ? int.parse(c[2]!) : 1;
    final each = _centsOf(c[3]!);
    final after = t.substring(c.end);
    return _Measure(
      row,
      count: count,
      cents: _price(after)?.cents,
      expect: (count * each / forN).round(),
    );
  }

  if (price == null) {
    final name = _description(t);
    return _letters(name) >= 3 ? _Name(name, row) : null;
  }
  if (price.cents == 0) return null;
  final text = _description(price.before);
  if (_notBought.hasMatch(text) || _bagFee.hasMatch(text)) return null;
  if (price.cents < 0 || _savingsWords.hasMatch(text)) {
    // Only money taken off counts; "YOU SAVED 1.00" under a price already
    // paid says so for information.
    return price.cents < 0 ? _Saving(-price.cents, row) : null;
  }
  return _Item(text, price.cents, row);
}

/// A description without item codes (UPC, PLU), stray symbols or a
/// leading quantity marker.
String _description(String t) => t
    .replaceAll(RegExp(r'^\d{4,}\s+'), '') // a code before the name
    .replaceAll(RegExp(r'\s+\d{5,}$'), '') // or after it
    .replaceAll(RegExp(r'[*#$|_]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

int _letters(String t) => RegExp('[a-zA-Z]').allMatches(t).length;

// ---------------------------------------------------------------------------
// Rows together.

List<ReceiptItem> _items(List<_Token> tokens) {
  final items = <ReceiptItem>[];
  // The token index each item came from, to find its neighbours.
  final at = <int, int>{};

  ReceiptItem withMeasure(ReceiptItem i, _Measure m) =>
      i.copyWith(count: m.count, weight: m.weight, weightUnit: m.unit);

  bool fits(ReceiptItem i, _Measure m) =>
      (i.cents + i.saved - m.expect).abs() <= 2;

  for (var k = 0; k < tokens.length; k++) {
    final t = tokens[k];
    switch (t) {
      case _Item():
        at[k] = items.length;
        items.add(ReceiptItem(t.text, t.cents, row: t.row));
      case _Name():
        break; // Used by a weight row after it, else left out.
      case _Saving():
        if (items.isEmpty) break;
        final last = items.last;
        items[items.length - 1] = last.copyWith(
          cents: math.max(0, last.cents - t.cents),
          saved: last.saved + t.cents,
        );
      case _Measure():
        final before = k > 0 ? tokens[k - 1] : null;
        final after = k + 1 < tokens.length ? tokens[k + 1] : null;
        if (t.cents case final cents?) {
          // "BANANAS" / "2.31 lb @ 0.59 /lb  1.36": the price is here.
          final name = before is _Name && before.row == t.row - 1
              ? before.text
              : '';
          at[k] = items.length;
          items.add(withMeasure(ReceiptItem(name, cents, row: t.row), t));
          break;
        }
        // No price: it belongs to the item above or below. The one its
        // arithmetic gives; else the one above.
        final above = before is _Item && before.row == t.row - 1
            ? at[k - 1]
            : null;
        final below = after is _Item && after.row == t.row + 1 ? k + 1 : null;
        if (above != null &&
            items[above].weight == null &&
            items[above].count == null &&
            fits(items[above], t)) {
          items[above] = withMeasure(items[above], t);
        } else if (below != null &&
            (fits(ReceiptItem('', (after as _Item).cents), t) ||
                above == null)) {
          // Applied when that item is read: rewrite its token.
          tokens[below] = _MeasuredItem(after, t);
        } else if (above != null && items[above].weight == null) {
          items[above] = withMeasure(items[above], t);
        }
    }
    // An item whose weight or count was printed above it.
    if (t is _MeasuredItem) {
      final i = at[k]!;
      items[i] = withMeasure(items[i], t.measure);
    }
  }
  return items;
}

/// An item whose weight or count row came just above it.
class _MeasuredItem extends _Item {
  _MeasuredItem(_Item item, this.measure)
    : super(item.text, item.cents, item.row);
  final _Measure measure;
}

// ---------------------------------------------------------------------------
// The store and the day.

/// Stores the app knows by name (D-066), each with how receipts write it
/// (lower case, as whole words). The owner can type any other.
const receiptStores = <String, List<String>>{
  'Kroger': ['kroger'],
  'Publix': ['publix'],
  'Walmart': ['walmart', 'wal mart'],
  'Target': ['target'],
  'Aldi': ['aldi'],
  "Trader Joe's": ['trader joe', 'trader joes'],
  'Whole Foods': ['whole foods'],
  'Costco': ['costco'],
  "Sam's Club": ['sams club', 'sam s club'],
  'Food Lion': ['food lion'],
  'Harris Teeter': ['harris teeter'],
  'Winn-Dixie': ['winn dixie'],
  'Safeway': ['safeway'],
  'Wegmans': ['wegmans'],
  'H-E-B': ['h e b', 'heb'],
  'Meijer': ['meijer'],
  'Lidl': ['lidl'],
  'Sprouts': ['sprouts farmers'],
  'Ingles': ['ingles'],
  'Piggly Wiggly': ['piggly wiggly'],
  'Hy-Vee': ['hy vee', 'hyvee'],
  'Ralphs': ['ralphs'],
  'Fred Meyer': ['fred meyer'],
  'King Soopers': ['king soopers'],
  'CVS': ['cvs'],
  'Walgreens': ['walgreens'],
  'Dollar General': ['dollar general'],
  'Dollar Tree': ['dollar tree'],
  'Family Dollar': ['family dollar'],
  // Not food stores (D-088): their lines start as Not food.
  "Lowe's": ['lowes', 'lowe s'],
  'Home Depot': ['home depot'],
};

/// The first known store named in [rows] (not items: "TARGET" could be a
/// product's name).
String? storeIn(List<String> rows) {
  for (final row in rows) {
    final plain =
        ' ${row.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]+"), ' ')} ';
    for (final MapEntry(key: store, value: names) in receiptStores.entries) {
      if (names.any((n) => plain.contains(' $n '))) return store;
    }
  }
  return null;
}

/// The first date printed (US order: month, day, year) that's a real day,
/// not after [today] and not more than a year before it.
Day? dateIn(List<String> rows, {required Day today}) {
  final date = RegExp(
    r'(?<!\d)(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})(?!\d)',
  );
  for (final row in rows) {
    for (final m in date.allMatches(row)) {
      final (month, day) = (int.parse(m[1]!), int.parse(m[2]!));
      var year = int.parse(m[3]!);
      if (year < 100) year += 2000;
      if (month < 1 || month > 12 || day < 1 || day > 31) continue;
      final d = DateTime(year, month, day);
      if (d.month != month) continue; // 31 Feb
      final found = Day.of(d);
      if (found.isAfter(today) || found.isBefore(today.add(-366))) continue;
      return found;
    }
  }
  return null;
}
