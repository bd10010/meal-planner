/// The first web link in [text]: a pasted link, or what Chrome shares
/// ("Easy chili https://…"). A bare "site.com/recipe" gets https added.
/// Null when there's none.
Uri? firstWebLink(String text) {
  final full = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);
  var link = full.firstMatch(text)?.group(0);
  if (link == null) {
    final bare = RegExp(
      r'^(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}(?:/\S*)?$',
      caseSensitive: false,
    );
    final word = text.trim();
    if (!bare.hasMatch(word)) return null;
    link = 'https://$word';
  }
  // A sentence's punctuation after the link isn't part of it.
  link = link.replaceFirst(RegExp(r'''[.,;:!?'")\]]+$'''), '');
  final uri = Uri.tryParse(link);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return null;
  return uri;
}

/// "www.allrecipes.com" → "allrecipes.com", for messages.
String siteName(Uri url) => url.host.replaceFirst(RegExp(r'^www\.'), '');
