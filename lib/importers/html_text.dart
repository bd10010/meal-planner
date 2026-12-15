import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// Plain text from a string that may hold HTML tags or entities, as recipe
/// data often does ("Mac &amp; cheese", "<p>Stir.</p><p>Bake.</p>").
/// Paragraphs and list items become separate lines; spaces are tidied.
/// Entities encoded twice ("&amp;#39;") are decoded twice.
String cleanText(String text) {
  var s = text;
  for (var i = 0; i < 2 && _markup.hasMatch(s); i++) {
    s = blockText(html.parseFragment(s));
  }
  return tidyText(s);
}

/// A tag, or an entity: "&#188;", "&#xBC;", "&amp;", "&frac14;" (names can
/// hold digits).
final _markup = RegExp(
  r'<[a-zA-Z/!]|&(?:#\d+|#x[0-9a-fA-F]+|[a-zA-Z][a-zA-Z0-9]*);',
);

/// The text of [node], with a line break around each block element (p, li,
/// div, …) and for each `<br>`. Scripts and styles are skipped.
String blockText(Node node) {
  final out = StringBuffer();
  void walk(Node n) {
    if (n is Text) {
      out.write(n.text);
    } else if (n is Element) {
      final tag = n.localName;
      if (tag == 'script' || tag == 'style' || tag == 'noscript') return;
      if (tag == 'br') {
        out.write('\n');
        return;
      }
      final block = _blocks.contains(tag);
      if (block) out.write('\n');
      n.nodes.forEach(walk);
      if (block) out.write('\n');
    } else {
      n.nodes.forEach(walk);
    }
  }

  walk(node);
  return out.toString();
}

const _blocks = {
  'p',
  'div',
  'li',
  'ul',
  'ol',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'tr',
  'table',
  'section',
  'article',
  'header',
  'footer',
  'blockquote',
  'dd',
  'dt',
  'figure',
  'figcaption',
};

/// Each line trimmed with its runs of spaces collapsed; blank lines,
/// non-breaking and zero-width spaces dropped.
String tidyText(String s) => s
    .replaceAll(RegExp('[​‌‍﻿]'), '')
    .replaceAll(RegExp('[   ]'), ' ')
    .replaceAll('\r', '')
    .split('\n')
    .map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
    .where((l) => l.isNotEmpty)
    .join('\n');
