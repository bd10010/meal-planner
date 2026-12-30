/// A piece of what someone wrote: plain, a web link, or an @name.
class TextPart {
  const TextPart(this.text, {this.link, this.username});

  final String text;

  /// Where a tap goes; only ever http or https.
  final Uri? link;

  /// Whose page a tap opens, without the @, in small letters.
  final String? username;

  @override
  bool operator ==(Object other) =>
      other is TextPart &&
      other.text == text &&
      other.link == link &&
      other.username == username;

  @override
  int get hashCode => Object.hash(text, link, username);

  @override
  String toString() => 'TextPart($text, $link, $username)';
}

final _special = RegExp(
  // A link: http(s)://… or www.…
  r'(?<![\w@./])(?:https?://|www\.)[^\s<>"]+'
  // An @name: a username (D-305), not the middle of an email address.
  r'|(?<![\w@./+-])@[a-z][a-z0-9_]{2,19}(?![\w@])',
  caseSensitive: false,
);

/// [text] cut up where its links and @names are.
List<TextPart> textParts(String text) {
  final parts = <TextPart>[];
  var from = 0;
  void plain(int to) {
    if (to > from) parts.add(TextPart(text.substring(from, to)));
  }

  for (final m in _special.allMatches(text)) {
    final found = m[0]!;
    if (found.startsWith('@')) {
      plain(m.start);
      parts.add(TextPart(found, username: found.substring(1).toLowerCase()));
      from = m.end;
      continue;
    }
    final shown = _withoutEnd(found);
    final uri = Uri.tryParse(
      shown.toLowerCase().startsWith('www.') ? 'https://$shown' : shown,
    );
    // "https://" alone, or something no browser opens.
    if (uri == null || !uri.host.contains('.')) continue;
    plain(m.start);
    parts.add(TextPart(shown, link: uri));
    from = m.start + shown.length;
  }
  plain(text.length);
  return parts;
}

/// A link without the sentence's own punctuation after it: "(see
/// https://a.com/b)." ends at the b, but "…/Rice_(food)" keeps its bracket.
String _withoutEnd(String link) {
  var end = link.length;
  while (end > 0) {
    final last = link[end - 1];
    if ('.,;:!?\'*'.contains(last)) {
      end--;
    } else if (last == ')' || last == ']') {
      final open = last == ')' ? '(' : '[';
      final part = link.substring(0, end);
      if (open.allMatches(part).length >= last.allMatches(part).length) break;
      end--;
    } else {
      break;
    }
  }
  return link.substring(0, end);
}
