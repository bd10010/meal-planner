/// Turns typed or pasted ingredient lines into structured parts:
/// "1½ cups flour, sifted" → 1.5 · cup · flour · note "sifted".
///
/// The parser is forgiving: anything it can't understand becomes the name,
/// so no line is ever lost. The original text is always kept.
library;

import 'units.dart';

sealed class ParsedLine {
  const ParsedLine();
}

/// A section heading such as "For the sauce:" → "Sauce".
class HeadingLine extends ParsedLine {
  const HeadingLine(this.name);
  final String name;

  @override
  String toString() => 'HeadingLine($name)';
}

class IngredientLine extends ParsedLine {
  const IngredientLine({
    required this.raw,
    required this.name,
    this.quantity,
    this.quantityMax,
    this.unit,
    this.note,
    this.optional = false,
  });

  /// The line as typed, trimmed.
  final String raw;
  final String name;
  final double? quantity;

  /// Upper end of a range ("2-3"), else null.
  final double? quantityMax;

  /// A unit key (see `units.dart`), or null.
  final String? unit;
  final String? note;
  final bool optional;

  @override
  String toString() =>
      'IngredientLine($quantity${quantityMax == null ? '' : '-$quantityMax'} '
      '$unit | $name | $note${optional ? ' | optional' : ''})';
}

/// Parses each non-blank line of [text].
List<ParsedLine> parseIngredientLines(String text) => [
  for (final line in text.split('\n')) ?parseIngredientLine(line),
];

/// Parses one line, or returns null for a blank line.
ParsedLine? parseIngredientLine(String line) {
  final raw = line.trim();
  var s = raw.replaceFirst(_bullet, '').trim();
  if (s.isEmpty) return null;

  if (s.endsWith(':') && !_startsWithNumber.hasMatch(s)) {
    return HeadingLine(_headingName(s));
  }

  s = _normalize(s);

  var optional = false;
  final notes = <String>[];

  // "(optional)", ", optional", "optional:" anywhere.
  if (_optional.hasMatch(s)) {
    optional = true;
    s = s.replaceAll(_optional, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s
        .replaceAll(RegExp(r'\s*,\s*$'), '')
        .replaceFirst(RegExp(r'^,\s*'), '');
  }

  // Quantity (or a range) at the start.
  double? quantity, quantityMax;
  final q = _quantity.firstMatch(s);
  // "400g" or "400 g", as written, for a package size note.
  var quantityGap = '';
  if (q != null) {
    quantity = _number(q.group(1)!);
    if (q.group(2) != null) quantityMax = _number(q.group(2)!);
    quantityGap = s.substring(q.end).startsWith(' ') ? ' ' : '';
    s = s.substring(q.end).trim();
  }

  // A package size right after the quantity: "1 (14 oz) can tomatoes".
  if (quantity != null) {
    final size = RegExp(r'^\(([^)]*)\)\s*').firstMatch(s);
    if (size != null) {
      notes.add(size.group(1)!.trim());
      s = s.substring(size.end);
    }
  }

  String? unit;

  // "2 x 400g tins tomatoes": two cans of 400 g each.
  if (quantity != null) {
    final times = _timesPackage.firstMatch(s);
    final size = times == null ? null : unitFromWord(times.group(2)!);
    final package = times == null ? null : unitFromWord(times.group(3)!);
    if (size?.toBase != null && _packageKeys.contains(package?.key)) {
      unit = package!.key;
      notes.add(times!.group(1)!.trim());
      s = s.substring(times.end).trim();
    }
  }

  // A word saying how full the spoon is ("1 heaped tsp", "2 level tbsp")
  // goes to the note, so the unit after it is still read.
  if (quantity != null && unit == null) {
    final fill = _spoonFill.firstMatch(s);
    if (fill != null && _unitAtStart(s.substring(fill.end)) != null) {
      notes.add(fill.group(1)!.toLowerCase());
      s = s.substring(fill.end);
    }
  }

  // A unit written against a slash and a second measure: "400 g/14oz".
  if (quantity != null && unit == null) {
    s = s.replaceFirstMapped(
      RegExp(r'^([a-zA-Z.]+)/(?=\s*\d)'),
      (m) => '${m.group(1)} / ',
    );
  }

  // Unit: only after a quantity, or after "a"/"an" ("a pinch of salt").
  if (quantity == null) {
    final article = RegExp(
      r'^(a|an)\s+(\S+)',
      caseSensitive: false,
    ).firstMatch(s);
    if (article != null && unitFromWord(article.group(2)!) != null) {
      quantity = 1;
      s = s.substring(article.group(1)!.length).trim();
    }
  }
  if (quantity != null && unit == null) {
    final match = _unitAtStart(s);
    if (match != null) {
      unit = match.unit.key;
      final unitText = s.substring(0, match.length).trim();
      s = s.substring(match.length).trim();

      // The same amount in other units after a slash ("1 lb / 500g beef
      // mince", "400 g/14oz coconut milk") goes to the note.
      final other = _otherMeasure.firstMatch(s);
      if (other != null &&
          unitFromWord(other.group(2)!.replaceAll('.', '')) != null) {
        notes.add(other.group(1)!.trim());
        s = s.substring(other.end).trim();
      }

      // A weight or volume of one package: "400g can chopped tomatoes" is
      // one can, its size in the note.
      final package = RegExp(r'^(\S+?)[.,]?(?=\s)').firstMatch(s);
      final packageUnit = package == null
          ? null
          : unitFromWord(package.group(1)!);
      if (q != null &&
          match.unit.toBase != null &&
          quantityMax == null &&
          _packageKeys.contains(packageUnit?.key)) {
        notes.insert(0, '${q.group(0)!.trim()}$quantityGap$unitText');
        quantity = 1;
        unit = packageUnit!.key;
        s = s.substring(package!.end).trim();
      }
      s = s.replaceFirst(RegExp(r'^of\s+', caseSensitive: false), '');
    }
  }

  // The rest is the name, with notes in parentheses or after a comma.
  for (final p in RegExp(r'\(([^)]*)\)').allMatches(s)) {
    final inner = p.group(1)!.trim();
    if (inner.isNotEmpty) notes.add(inner);
  }
  s = s.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();

  var name = s;
  final comma = _nameEnd(s);
  if (comma >= 0) {
    name = s.substring(0, comma).trim();
    final after = s.substring(comma + 1).trim();
    if (after.isNotEmpty) notes.add(after);
  } else {
    final toTaste = RegExp(r'\s+to taste$', caseSensitive: false);
    if (toTaste.hasMatch(s)) {
      name = s.replaceFirst(toTaste, '').trim();
      notes.add('to taste');
    }
  }

  if (name.isEmpty) name = notes.isEmpty ? raw : notes.removeAt(0);

  return IngredientLine(
    raw: raw,
    name: name,
    quantity: quantity,
    quantityMax: quantityMax,
    unit: unit,
    note: notes.isEmpty ? null : notes.join(', '),
    optional: optional,
  );
}

/// Where the name ends: at the first comma that follows a real word. A
/// comma after describing words only belongs to the name, so "boneless,
/// skinless chicken thighs" and "1 large, ripe avocado, diced" keep their
/// food in the name (L-056). -1 when the whole of [s] is the name.
int _nameEnd(String s) {
  var start = 0;
  while (true) {
    final comma = s.indexOf(',', start);
    if (comma < 0) return -1;
    if (!_onlyDescribing(s.substring(start, comma))) return comma;
    start = comma + 1;
  }
}

/// True when [part] is describing words only ("boneless", "large, ripe",
/// "bone-in or boneless"), with at least one of them.
bool _onlyDescribing(String part) {
  final words = part
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  return words.any(_describingWords.contains) &&
      words.every(
        (w) => _describingWords.contains(w) || _joiningWords.contains(w),
      );
}

/// Words that only say what kind, size or state a food is. A recipe may put
/// a comma after them, before the food itself ("boneless, skinless …").
const _describingWords = {
  'boneless',
  'skinless',
  'bone-in',
  'skin-on',
  'lean',
  'extra-lean',
  'raw',
  'fresh',
  'freshly',
  'frozen',
  'thawed',
  'dried',
  'cooked',
  'uncooked',
  'ripe',
  'large',
  'extra-large',
  'medium',
  'small',
  'organic',
  'chopped',
  'diced',
  'minced',
  'sliced',
  'grated',
  'shredded',
  'peeled',
  'finely',
  'roughly',
  'coarsely',
  'thinly',
  'softened',
  'melted',
};

/// Words that join describing words ("bone-in or boneless").
const _joiningWords = {'and', 'or', '&'};

final _bullet = RegExp(r'^[-*•·▢□☐◦‣⁃▪●○]+\s*');
final _startsWithNumber = RegExp(r'^[\d½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞]');
final _optional = RegExp(
  r'\(\s*optional\s*\)|,\s*optional\b|^optional:?\s+',
  caseSensitive: false,
);

const _num = r'(?:\d+\s+\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?)';
final _quantity = RegExp('^($_num)(?:\\s*(?:-|–|—|to)\\s*($_num))?');

/// Units a food is sold in: "400g can tomatoes" is one of them.
const _packageKeys = {'can', 'jar', 'bag', 'box', 'bottle', 'package'};

/// "x 400g tins" after a count: (1) the size, (2) its unit, (3) the package.
final _timesPackage = RegExp(
  '^[x×]\\s*($_num\\s*([a-zA-Z]+))\\.?\\s+([a-zA-Z]+)\\b\\.?\\s*(?:of\\s+)?',
);

/// How full a spoon or cup is, before the unit.
final _spoonFill = RegExp(
  r'^(heaped|heaping|level|rounded|scant|generous)\s+',
  caseSensitive: false,
);

/// "/ 500g", "/14oz", "/ 28 oz." after a unit: (1) the measure, (2) its
/// unit.
final _otherMeasure = RegExp(
  '^/\\s*($_num\\s*-?\\s*(fl\\.?\\s*oz|[a-zA-Z]+)\\.?)(?=[\\s,(]|\$)',
);

const _fractions = {
  '½': '1/2',
  '⅓': '1/3',
  '⅔': '2/3',
  '¼': '1/4',
  '¾': '3/4',
  '⅕': '1/5',
  '⅖': '2/5',
  '⅗': '3/5',
  '⅘': '4/5',
  '⅙': '1/6',
  '⅚': '5/6',
  '⅛': '1/8',
  '⅜': '3/8',
  '⅝': '5/8',
  '⅞': '7/8',
};

/// Unicode fractions become "n/d" ("1½" → "1 1/2"), the fraction slash
/// becomes "/", and runs of spaces collapse.
String _normalize(String s) {
  var out = s.replaceAll('⁄', '/');
  _fractions.forEach((glyph, text) {
    out = out.replaceAllMapped(
      RegExp('(\\d?)$glyph'),
      (m) => m.group(1)!.isEmpty ? ' $text ' : '${m.group(1)} $text ',
    );
  });
  return out.replaceAll(RegExp(r'\s+'), ' ').trim();
}

double _number(String text) {
  final t = text.trim().replaceAll(',', '.');
  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)$').firstMatch(t);
  if (mixed != null) {
    return int.parse(mixed.group(1)!) +
        _fraction(mixed.group(2)!, mixed.group(3)!);
  }
  final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(t);
  if (frac != null) return _fraction(frac.group(1)!, frac.group(2)!);
  return double.parse(t);
}

double _fraction(String n, String d) {
  final den = int.parse(d);
  return den == 0 ? 0 : int.parse(n) / den;
}

/// "For the sauce:" → "Sauce", "MARINADE:" → "Marinade".
String _headingName(String s) {
  var h = s.substring(0, s.length - 1).trim();
  h = h.replaceFirst(RegExp(r'^for( the)?\s+', caseSensitive: false), '');
  if (h.isEmpty) return s;
  if (h == h.toUpperCase()) h = h.toLowerCase();
  return h[0].toUpperCase() + h.substring(1);
}

class _UnitMatch {
  const _UnitMatch(this.unit, this.length);
  final Unit unit;
  final int length;
}

/// The unit at the start of [s] (two-word units first, e.g. "fl oz"), with
/// how many characters it used.
_UnitMatch? _unitAtStart(String s) {
  final words = RegExp(r'^(\S+)(?:\s+(\S+))?').firstMatch(s);
  if (words == null) return null;
  final first = words.group(1)!;
  final second = words.group(2);
  if (second != null) {
    final two = '$first ${second.replaceAll(RegExp(r'[,.]$'), '')}';
    final unit = unitFromWord(two);
    if (unit != null) return _UnitMatch(unit, words.group(0)!.length);
  }
  final one = first.replaceAll(RegExp(r',$'), '');
  final unit = unitFromWord(one);
  if (unit != null) return _UnitMatch(unit, first.length);
  return null;
}
