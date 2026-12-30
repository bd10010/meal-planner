import 'dart:math' as math;

import '../domain/receipts/receipt_ocr.dart';
import 'text_recipe_parser.dart' show RecipeSection, recipeSectionOf;

/// The text of photographed recipe pages, in reading order, one ingredient,
/// step or paragraph per line (2c, D-355), for the text reader (D-026).
///
/// Text recognition gives the printed lines and where they are. A cookbook
/// page often has the ingredients beside the steps, and wraps both, so the
/// columns are taken apart and the wrapped lines put back together here.
/// Where the lines are says most of it; what they say settles the rest.
String recipeTextOfPages(List<OcrPage> pages) {
  final out = <String>[];
  String? title;
  var at = const _Place();
  for (final page in pages) {
    final read = _readPage(page, at, wantTitle: title == null);
    at = read.at;
    title ??= read.title;
    final lines = read.lines;
    if (lines.isEmpty) continue;
    if (out.isEmpty) {
      out.addAll(lines);
      continue;
    }
    final rest = lines.skip(_repeated(out, lines)).toList();
    // A step that goes on over the page.
    if (rest.isNotEmpty &&
        _startsLower(rest.first) &&
        !_ended(out.last) &&
        recipeSectionOf(out.last) == null) {
      out.last = _join(out.last, rest.removeAt(0));
    }
    out.addAll(rest);
  }
  return [?title, ..._introductionFirst(out)].join('\n');
}

/// Where the reading got to, for the next column or page: the section, and
/// the number of the last step.
class _Place {
  const _Place([this.section, this.step = 0]);

  final RecipeSection? section;
  final int step;
}

/// Without a heading over the steps, "1. Heat the oil" is where they start.
/// Sentences right above it introduce the recipe (its name and introduction
/// are often over the steps, with the ingredients beside them), so they go
/// first, where the text reader takes them as the description.
List<String> _introductionFirst(List<String> lines) {
  final one = lines.indexWhere((l) => l.startsWith('1. '));
  if (one < 0 || lines.any((l) => recipeSectionOf(l) == RecipeSection.steps)) {
    return lines;
  }
  var from = one;
  while (from > 0 && _words(lines[from - 1]) >= 8 && _ended(lines[from - 1])) {
    from--;
  }
  return [
    ...lines.sublist(from, one),
    ...lines.sublist(0, from),
    'Instructions',
    ...lines.sublist(one),
  ];
}

typedef _PageText = ({String? title, List<String> lines, _Place at});

_PageText _readPage(OcrPage page, _Place at, {required bool wantTitle}) {
  var pieces = _pieces(page);
  if (pieces.isEmpty) return (title: null, lines: const [], at: at);
  final height = _median([for (final p in pieces) p.height]);
  pieces = _withoutPageFurniture(pieces, height);
  String? title;
  if (wantTitle) {
    final big = _titleOf(pieces, height);
    if (big.isNotEmpty) {
      title = _calm(big.map((p) => p.text).join(' '));
      pieces = [
        for (final p in pieces)
          if (!big.contains(p)) p,
      ];
    }
  }
  pieces = _joinLabels(pieces, height);
  // Times and servings can be anywhere, side by side or in a corner.
  final facts = [
    for (final p in pieces)
      if (_fact.hasMatch(p.text) && p.text.length <= 60) p,
  ];
  final lines = [for (final f in facts) f.text];
  pieces = _joinRows([
    for (final p in pieces)
      if (!facts.contains(p)) p,
  ], height);
  for (final column in _columns(pieces, height)) {
    final reader = _Unwrapper(column, height, at)..run();
    at = reader.at;
    lines.addAll(reader.out);
  }
  return (
    title: title,
    lines: [for (final l in lines) ..._splitFacts(l)],
    at: at,
  );
}

/// A piece of printed text and where it is, with the page put straight.
class _Piece {
  _Piece(this.text, this.left, this.top, this.right, this.bottom);

  final String text;
  final double left, top, right, bottom;

  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;

  /// The usual width of one letter.
  double get letter => (right - left) / math.max(1, text.length);

  _Piece withText(String t) => _Piece(t, left, top, right, bottom);

  /// This piece with [o] after it on the same row.
  _Piece and(_Piece o, [String between = ' ']) => _Piece(
    '$text$between${o.text}',
    math.min(left, o.left),
    math.min(top, o.top),
    math.max(right, o.right),
    math.max(bottom, o.bottom),
  );
}

/// The page's pieces, top to bottom, straightened by the lines' usual slope.
List<_Piece> _pieces(OcrPage page) {
  final lines = [
    for (final l in page.lines)
      if (l.text.trim().isNotEmpty && l.height > 0 && l.right > l.left) l,
  ];
  if (lines.isEmpty) return const [];
  final slope = _median([for (final l in lines) l.slope]).clamp(-0.3, 0.3);
  final out = [
    for (final l in lines)
      () {
        // A crooked line's box is taller than its letters.
        final lean = (l.right - l.left) * slope.abs();
        final h = math.max(l.height - lean, l.height * 0.3);
        final y = l.centerY - l.centerX * slope;
        final x = l.centerY * slope;
        return _Piece(
          _withoutSlips(l.text.trim().replaceAll(RegExp(r'\s+'), ' ')),
          l.left + x,
          y - h / 2,
          l.right + x,
          y + h / 2,
        );
      }(),
  ];
  return out..sort((a, b) => a.centerY.compareTo(b.centerY));
}

/// Text recognition's usual slips put right, where only one reading makes
/// sense: "l cup", "11b beef" (1 lb), "11/2 cups" (1½), "V2 tsp" (½) and
/// "4250F". Amounts that can't be known are for [doubtfulAmounts].
String _withoutSlips(String s) => s
    // The rest of a step number or bullet that wasn't read.
    .replaceFirst(RegExp(r'^[)\].,:;]\s+'), '')
    .replaceAll(RegExp(r'(?<![\d.])0(?=unces?\b)'), 'o')
    .replaceFirstMapped(
      RegExp(r'^(\d{1,2})(?=\(|(?:extra-?|large|medium|small|whole)\b)'),
      (m) => '${m[1]} ',
    )
    // A small printed "1/2" or "1/4", its 1 and stroke read as a V.
    .replaceFirstMapped(
      RegExp('^(?:(\\d)\\s?)?V([2348A])(?=\\s(?:$_measures)\\b)'),
      (m) => '${m[1] == null ? '' : '${m[1]} '}1/${m[2] == 'A' ? 4 : m[2]}',
    )
    // No cook writes twelve teaspoons: 1½, its stroke lost.
    .replaceFirstMapped(
      RegExp(r'^([1-9])2(?=\s(?:tsps?|teaspoons?)\b)'),
      (m) => '${m[1]} 1/2',
    )
    // "l egg": no English word is a lone small l.
    .replaceFirst(RegExp(r'^l(?=\s\p{Ll})', unicode: true), '1')
    .replaceFirstMapped(
      RegExp(r'^(\d{1,2}|[lI|])\s?(?:1b|lb|Ib)(s?)\b'),
      (m) => '${_one(m[1]!)} lb${m[2]}',
    )
    .replaceFirstMapped(
      RegExp(
        r'^[lI|](?=\s(?:c|cups?|tbsps?|tablespoons?|tsps?|teaspoons?|oz'
        r'|ounces?|pounds?|cans?|cloves?|sticks?|pinch|large|medium|small)\b)',
      ),
      (_) => '1',
    )
    .replaceFirstMapped(RegExp(r'^[lI|]/(?=[2348]\b)'), (_) => '1/')
    // No cook writes eleven halves.
    .replaceFirstMapped(
      RegExp(r'^(\d)(1/[2348]|[23]/[34]|[357]/8)(?=\s)'),
      (m) => '${m[1]} ${m[2]}',
    )
    .replaceAllMapped(
      RegExp(r'\b([1-5]\d[05])[0oO]\s?([FC])\b'),
      (m) => '${m[1]}°${m[2]}',
    );

const _measures =
    'c|C|cups?|tbsps?|tablespoons?|tsps?|teaspoons?|oz|ounces?|lbs?|pounds?';

/// The ingredients of a photographed recipe whose amount is probably not
/// what was printed, but could be more than one thing (D-356): "4 tsp salt"
/// (¼, as three teaspoons are a tablespoon), "A cup milk" (¾), "12 cups"
/// (1½), "teaspoon cumin" (its number is gone).
List<String> doubtfulAmounts(Iterable<String> ingredients) => [
  for (final i in ingredients)
    if (_doubtful.hasMatch(i)) i,
];

final _doubtful = RegExp(
  r'^(?:'
  r'(?:[4-9]|\d{2,})\s(?:tsps?|teaspoons?)'
  r'|\d?[1-9][2348]\s(?:c|C|cups?|tbsps?|tablespoons?)'
  r'|(?:\d\s?)?[A-Z%][A-Z\d%]?\s(?:cups?|tbsps?|tablespoons?|tsps?|teaspoons?)'
  r'|(?:cups?|tbsps?|tablespoons?|tsps?|teaspoons?)'
  r')\s',
);

String _one(String s) => RegExp(r'^\d').hasMatch(s) ? s : '1';

/// Without page numbers, running heads ("142 | Weeknight dinners") and a
/// screenshot's clock and battery, which sit at the very top or bottom.
List<_Piece> _withoutPageFurniture(List<_Piece> pieces, double height) {
  final first = pieces.first.top;
  final last = pieces.map((p) => p.bottom).reduce(math.max);
  bool drop(_Piece p) {
    final atTop = p.top < first + height * 1.5;
    final atBottom = p.bottom > last - height * 1.5;
    if (!atTop && !atBottom) return false;
    final t = p.text;
    return RegExp(r'^[\W_]*\d{1,3}[\W_]*$').hasMatch(t) ||
        RegExp(r'^\d{1,3}\s*[|•·]\s*\D+$').hasMatch(t) ||
        RegExp(r'^\D+\s*[|•·]\s*\d{1,3}$').hasMatch(t) ||
        (atTop && RegExp(r'^\d{1,2}:\d{2}\b.{0,12}$').hasMatch(t));
  }

  return [
    for (final p in pieces)
      if (!drop(p)) p,
  ];
}

/// The recipe's name: the biggest print on the page, clearly bigger than
/// the rest, on one row or a few below each other. Empty when nothing
/// stands out. Taken out of the text, since it's often above the steps
/// with the ingredients in a column beside it.
List<_Piece> _titleOf(List<_Piece> pieces, double height) {
  bool nameLike(_Piece p) =>
      RegExp(r'\p{L}{3}', unicode: true).hasMatch(p.text) &&
      recipeSectionOf(p.text) == null &&
      p.text.length <= 60;
  final big = [
    for (final p in pieces)
      if (nameLike(p) && p.height >= height * 1.2) p,
  ];
  if (big.isEmpty) return const [];
  final tallest = big.reduce((a, b) => b.height > a.height ? b : a);
  if (tallest.height < height * 1.4) return const [];
  final out = [tallest];
  for (final up in [true, false]) {
    final rest = (up ? big.reversed : big).where(
      (p) => up ? p.centerY < tallest.centerY : p.centerY > tallest.centerY,
    );
    for (final p in rest) {
      final near = up ? out.first : out.last;
      final gap = up ? near.top - p.bottom : p.top - near.bottom;
      // A row without a "g" or "y" is a good deal lower.
      if (p.height < tallest.height * 0.65 || gap > tallest.height) break;
      up ? out.insert(0, p) : out.add(p);
    }
  }
  return out.map((p) => p.text).join(' ').length <= 80 ? out : [tallest];
}

/// "Serves 4", "PREP TIME: 10 mins", "Makes 12 | Total time 25 min"; not
/// the "Cook 10 minutes." of a step.
final _fact = RegExp(
  r'^(?:(?:(?:prep(?:aration)?|cook(?:ing)?|total|bake|baking|active)'
  r'(?:\s+time\b\s*:?|\s*:)|prep|total|ready in|serves|servings?|yields?'
  r'|makes)\s*:?\s*(?:about\s+)?\d[^.;]*)$',
  caseSensitive: false,
);

final _label = RegExp(
  r'^(?:(?:prep(?:aration)?|cook(?:ing)?|total|bake|baking|active)(?:\s+time)?'
  r'|serves|servings|yield|makes)\s*:?$',
  caseSensitive: false,
);

/// Recipe cards print "PREP TIME" with "10 min" under it: one line.
List<_Piece> _joinLabels(List<_Piece> pieces, double height) {
  final out = [...pieces];
  for (final label in pieces) {
    if (!_label.hasMatch(label.text)) continue;
    // Beside it on the same row: _joinRows puts those together.
    final value = out
        .where(
          (p) =>
              p.top > label.centerY &&
              p.top - label.bottom < height * 1.5 &&
              p.left < label.right &&
              p.right > label.left &&
              p.text.length <= 20 &&
              RegExp(r'^\d').hasMatch(p.text),
        )
        .firstOrNull;
    if (value == null) continue;
    out[out.indexOf(label)] = label.and(value, ': ');
    out.remove(value);
  }
  return out;
}

/// An amount or a step's number on its own, printed in a column of its own
/// beside the ingredients or the steps.
final _amountAlone = RegExp(
  r'^(?:about\s+)?[\d½⅓⅔¼¾⅛⅜⅝⅞][\d\s½⅓⅔¼¾⅛⅜⅝⅞/.–-]*'
  r'(?:cups?|c|tbsps?|tablespoons?|tsps?|teaspoons?|oz|ounces?|lbs?|pounds?'
  r'|g|kg|ml|l|cloves?|cans?|sticks?)?\s*[.)]?$',
  caseSensitive: false,
);

/// Pieces of one printed line put back together: those close by, and an
/// amount or number in its own column with what's to its right.
List<_Piece> _joinRows(List<_Piece> pieces, double height) {
  final left = [...pieces]..sort((a, b) => a.left.compareTo(b.left));
  final out = <_Piece>[];
  while (left.isNotEmpty) {
    var p = left.removeAt(0);
    while (true) {
      final alone = _amountAlone.hasMatch(p.text) || _label.hasMatch(p.text);
      final digit = RegExp(r'^\d{1,2}[.)]?$').hasMatch(p.text);
      _Piece? next;
      for (final o in left) {
        final gap = o.left - p.right;
        if (gap < -height || gap > height * (alone ? 8 : 1.2)) continue;
        // A big step number stands beside its step's first two lines.
        final sameRow =
            (o.centerY - p.centerY).abs() <= height * 0.5 ||
            (digit && o.centerY > p.top && o.centerY < p.bottom);
        if (!sameRow) continue;
        if (alone && _amountAlone.hasMatch(o.text) && !digit) {
          // Two columns of amounts, or a table: not one line.
          if (gap > height * 1.2) continue;
        }
        if (next == null ||
            (digit ? o.centerY < next.centerY : o.left < next.left)) {
          next = o;
        }
      }
      if (next == null) break;
      left.remove(next);
      p = digit
          // The line's own place, not the big number's.
          ? _Piece(
              '${p.text} ${next.text}',
              p.left,
              next.top,
              next.right,
              next.bottom,
            )
          : p.and(next);
    }
    out.add(p);
  }
  return out..sort((a, b) => a.centerY.compareTo(b.centerY));
}

/// The page's columns of text in reading order, each top to bottom. Text
/// across the whole page (an introduction, a heading) is a column too.
List<List<_Piece>> _columns(List<_Piece> pieces, double height) {
  final out = <List<_Piece>>[];
  var plain = <_Piece>[];
  void flush() {
    if (plain.isNotEmpty) out.add(plain);
    plain = [];
  }

  var i = 0;
  while (i < pieces.length) {
    final split = _split(pieces, i, height);
    if (split == null) {
      plain.add(pieces[i++]);
      continue;
    }
    // Lines above the columns that belong to neither stay before them.
    flush();
    final run = pieces.sublist(i, split.end);
    out
      ..addAll(
        _columns([
          for (final p in run)
            if (p.right <= split.x) p,
        ], height),
      )
      ..addAll(
        _columns([
          for (final p in run)
            if (p.right > split.x) p,
        ], height),
      );
    i = split.end;
  }
  flush();
  return out;
}

/// The longest run of lines from [start] with an empty strip down it, at
/// [x], and at least two lines side by side: two columns.
({double x, int end})? _split(List<_Piece> pieces, int start, double height) {
  // What the lines so far cover across the page, left to right.
  var covered = <(double, double)>[];
  ({double x, int end})? best;
  for (var j = start; j < pieces.length; j++) {
    var (a, b) = (pieces[j].left, pieces[j].right);
    final next = <(double, double)>[];
    for (final (l, r) in covered) {
      // Closer than a letter or so: no strip between them.
      if (r + height * 0.8 < a || l - height * 0.8 > b) {
        next.add((l, r));
      } else {
        a = math.min(a, l);
        b = math.max(b, r);
      }
    }
    covered = next
      ..add((a, b))
      ..sort((x, y) => x.$1.compareTo(y.$1));
    final run = pieces.sublist(start, j + 1);
    for (var k = 0; k + 1 < covered.length; k++) {
      final x = (covered[k].$2 + covered[k + 1].$1) / 2;
      if (_sideBySide(run, x, height)) {
        best = (x: x, end: j + 1);
        break;
      }
    }
  }
  if (best == null) return null;
  // A heading under both columns ("Method") starts what comes after them.
  final (:x, :end) = best;
  for (var h = start + 1; h < end; h++) {
    if (recipeSectionOf(pieces[h].text) == null) continue;
    final left = pieces[h].right <= x;
    final beside = pieces.sublist(h, end).any((p) => (p.right <= x) != left);
    if (!beside && _sideBySide(pieces.sublist(start, h), x, height)) {
      return (x: x, end: h);
    }
  }
  return best;
}

/// Whether [run] has two lines or more on each side of [x], next to each
/// other, starting with a line that's part of it.
bool _sideBySide(List<_Piece> run, double x, double height) {
  final left = run.where((p) => p.right <= x).toList();
  final right = run.where((p) => p.right > x).toList();
  if (left.length < 2 || right.length < 2) return false;
  final top = math.max(left.first.top, right.first.top);
  final bottom = math.min(left.last.bottom, right.last.bottom);
  return bottom - top > height * 1.5;
}

/// Puts one column's wrapped lines back together.
class _Unwrapper {
  _Unwrapper(this.lines, this.height, _Place at)
    : section = at.section,
      _step = at.step,
      right = lines.map((p) => p.right).reduce(math.max),
      leading = _median([
        for (var i = 1; i < lines.length; i++)
          lines[i].centerY - lines[i - 1].centerY,
      ]);

  final List<_Piece> lines;
  final double height;

  /// Where the column ends across the page, and how far apart its lines are.
  final double right, leading;

  RecipeSection? section;
  final out = <String>[];

  /// The line [out]'s last one started with, and the one it got last.
  _Piece? _first, _last;
  int _step;

  _Place get at => _Place(section, _step);

  void run() {
    for (final p in lines) {
      final text = _numberedStep(
        section == RecipeSection.ingredients
            // "I lemon": in a list of food it's a 1.
            ? p.text.replaceFirst(
                RegExp(r'^[I|](?=\s\p{Ll})', unicode: true),
                '1',
              )
            : p.text,
      );
      final line = p.withText(text);
      final heading = recipeSectionOf(text);
      if (heading != null) {
        section = heading;
        _step = 0;
        out.add(text);
        _first = _last = null;
        continue;
      }
      if (_last != null && !_startsNew(line)) {
        out.last = _join(out.last, text);
      } else {
        out.add(_calmHeading(text));
        _first = line;
      }
      _last = line;
    }
  }

  /// "1 Preheat the oven" (books often print no dot) as "1. Preheat …",
  /// when it's the number that comes next.
  String _numberedStep(String text) {
    if (section == RecipeSection.ingredients) return text;
    final m = RegExp(
      r'^(\d{1,2})([.):]?)\s+(?=["“(]?\p{Lu})',
      unicode: true,
    ).firstMatch(text);
    if (m == null) return text;
    final n = int.parse(m[1]!);
    if (m[2]!.isEmpty &&
        // Or the one after: the number before it can be misread.
        (n <= _step ||
            n > _step + (_step == 0 ? 1 : 2) ||
            // Without a heading, "1 Large onion" could be next.
            (section != RecipeSection.steps &&
                !_stepStart.hasMatch(text.substring(m.end))))) {
      return text;
    }
    _step = n;
    return '$n. ${text.substring(m.end)}';
  }

  bool _startsNew(_Piece p) {
    final first = _first!;
    final last = _last!;
    final text = p.text;
    if (RegExp(r'^[-*•·▢□☐◦‣⁃▪●○✓✔]').hasMatch(text)) return true;
    if (RegExp(
      r'^(?:step\s*\d+\b|\d{1,2}[.)]\s+\D)',
      caseSensitive: false,
    ).hasMatch(text)) {
      return true;
    }
    final open =
        '('.allMatches(out.last).length > ')'.allMatches(out.last).length;
    if (open) return false;
    final far = leading > 0 && p.centerY - last.centerY > leading * 1.6;
    // The first word had room on the line above, so that line ended there.
    final word = text.split(' ').first.length + 1;
    final hadRoom = last.right + (word + 1.5) * last.letter < right;
    final lower = _startsLower(text);
    final quantity = RegExp(
      r'^(?:[\d½⅓⅔¼¾⅛⅜⅝⅞]|(?:an?\s+)?(?:pinch|dash|handful|splash|sprig|bunch)\b)',
      caseSensitive: false,
    ).hasMatch(text);
    final goesOn = RegExp(
      r'(?:\b(?:or|plus|and|about|to|with|of|the|a|for)|[&+–-])$',
      caseSensitive: false,
    ).hasMatch(last.text);

    final inList = switch (section) {
      RecipeSection.ingredients => true,
      RecipeSection.steps || RecipeSection.notes => false,
      // Without a heading: a list if this one is, or it's only a few words.
      _ =>
        RegExp(r'^[\d½⅓⅔¼¾⅛⅜⅝⅞](?!\d*[.)]\s)').hasMatch(first.text) ||
            _words(out.last) < 8,
    };
    if (inList) {
      if (quantity) return !(goesOn && !hadRoom);
      // "teaspoon cumin", its number not read, after a whole ingredient.
      if (_measureFirst.hasMatch(text) &&
          _words(out.last) >= 3 &&
          !_wantsMeasure.hasMatch(out.last)) {
        return true;
      }
      // Wrapped lines set in under their ingredient. Not after a line that
      // ended early: that one's bullet wasn't read.
      if (p.left > first.left + first.letter * 1.2 && !far) {
        return last.right < right - (right - first.left) * 0.4 && hadRoom;
      }
      if (hadRoom || far) return !(lower && goesOn);
      return !lower;
    }
    if (lower && !_ended(last.text)) return false;
    // A book's paragraphs start a little to the right.
    final setIn =
        !RegExp(r'^\d').hasMatch(first.text) &&
        p.left > last.left + last.letter * 1.5 &&
        _ended(last.text);
    return far || hadRoom || setIn;
  }
}

final _measureFirst = RegExp(
  r'^(?:cups?|tbsps?|tablespoons?|tsps?|teaspoons?)\s',
  caseSensitive: false,
);

/// The end of a line whose measure is on the next one.
final _wantsMeasure = RegExp(
  r'(?:[\d½⅓⅔¼¾⅛⅜⅝⅞]|\b(?:heaped|heaping|level|rounded|scant|generous|to|or'
  r'|plus|and))$',
  caseSensitive: false,
);

/// Words steps start with, for telling "1 Heat the oil" from "1 Onion".
final _stepStart = RegExp(
  r'^(?:pre-?heat|heat|warm|melt|add|stir|mix|combine|whisk|beat|cream|fold'
  r'|toss|place|put|pour|bring|boil|simmer|cook|bake|roast|grill|broil|fry'
  r'|saut[eé]|sear|brown|season|sprinkle|spread|arrange|line|grease|butter'
  r'|cut|chop|slice|dice|peel|wash|rinse|drain|soak|make|prepare|roll|knead'
  r'|shape|form|divide|transfer|remove|return|reduce|lower|turn|flip|cover'
  r'|let|leave|set|rest|cool|chill|refrigerate|freeze|serve|top|garnish'
  r'|spoon|drizzle|brush|blend|process|pur[eé]e|mash|crush|squeeze|use|check'
  r'|taste|start|begin|finish|repeat|meanwhile|once|when|while|after|before'
  r'|then|next|now|finally|in|on|to|for|with|using|if|pat|rub|marinate'
  r'|microwave|steam|poach|layer|fill|dip|coat|dust|scatter|lay|get|take)\b',
  caseSensitive: false,
);

/// "Prep 10 min | Cook 20 min | Serves 4" as three lines, and "Makes 12
/// Total time 25 min", its line between them not read, as two.
List<String> _splitFacts(String line) {
  final parts = line.split(
    RegExp(
      r'\s+[|•·/]\s+|(?<=\d.*)\s+(?=(?:prep|cook|total)\s+time\b\W*\d)',
      caseSensitive: false,
    ),
  );
  final facts = parts.where(
    (p) => RegExp(
      r'^(?:prep|cook|bak|total|active|serves|servings|yield|makes)',
      caseSensitive: false,
    ).hasMatch(p),
  );
  return parts.length > 1 && facts.isNotEmpty && line.length <= 90
      ? parts
      : [line];
}

/// How many lines at the start of [next] the pages before already had:
/// screenshots of one page usually overlap.
int _repeated(List<String> before, List<String> next) {
  String plain(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final a = [for (final l in before) plain(l)];
  final b = [for (final l in next) plain(l)];
  for (var n = math.min(a.length, b.length); n >= 1; n--) {
    var same = true;
    for (var i = 0; i < n && same; i++) {
      same = a[a.length - n + i] == b[i];
    }
    // One short line alike ("Salt") can be two.
    if (same && (n > 1 || b.first.length >= 20)) return n;
  }
  return 0;
}

/// Words that keep their hyphen when a line ends on it.
const _hyphenated = {
  'all', 'self', 'low', 'non', 'half', 'extra', 'bite', 'semi', 'full', //
  'medium', 'well', 'store', 'home', 'oven', 'hard', 'soft', 'large', 'small',
  'high', 'heavy', 'sugar', 'gluten', 'dairy', 'fat', 'one', 'two', 'three',
  'four', 'free', 'cold', 'deep', 'pan', 'pre', 'old', 'fine', 'thick', 'thin',
};

String _join(String a, String b) {
  final m = RegExp(r'(\p{L}+)[-‐¬]$', unicode: true).firstMatch(a);
  if (m == null || !_startsLower(b)) return '$a $b';
  return _hyphenated.contains(m[1]!.toLowerCase())
      ? '$a$b'
      : a.substring(0, a.length - 1) + b;
}

/// "CLASSIC PANCAKES" as "Classic Pancakes".
String _calm(String s) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t != t.toUpperCase() || t == t.toLowerCase()) return t;
  const small = {'and', 'with', 'of', 'the', 'in', 'on', 'a', 'for', 'or'};
  final words = t.toLowerCase().split(' ');
  return [
    for (final (i, w) in words.indexed)
      i > 0 && small.contains(w)
          ? w
          : w.replaceFirstMapped(
              RegExp(r'\p{L}', unicode: true),
              (m) => m[0]!.toUpperCase(),
            ),
  ].join(' ');
}

/// "FOR THE SAUCE" as "For the sauce"; other lines as they are.
String _calmHeading(String s) {
  if (s.length > 40 || RegExp(r'\d').hasMatch(s) || s != s.toUpperCase()) {
    return s;
  }
  final low = s.toLowerCase();
  return low.length < 4 ? s : low[0].toUpperCase() + low.substring(1);
}

bool _startsLower(String s) => RegExp(r'^\p{Ll}', unicode: true).hasMatch(s);

bool _ended(String s) => RegExp(r'[.!?:][)"”’]?$').hasMatch(s);

int _words(String s) => s.split(' ').where((w) => w.isNotEmpty).length;

double _median(List<double> values) {
  if (values.isEmpty) return 0;
  final s = [...values]..sort();
  return s[s.length ~/ 2];
}
