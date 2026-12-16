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
  // Chrome's "link to highlighted text" (#:~:text=…) only marks a passage.
  return uri.fragment.startsWith(':~:') ? uri.removeFragment() : uri;
}

/// Android refuses plain-http pages (target SDK 28+), and almost every
/// site serves https too, so http links are opened over https.
Uri withHttps(Uri url) =>
    url.scheme == 'http' ? url.replace(scheme: 'https') : url;

/// [text] without its web links, for telling a shared link from shared
/// recipe text.
String withoutLinks(String text) =>
    text.replaceAll(RegExp(r'https?://[^\s<>"]+', caseSensitive: false), '');

/// "www.allrecipes.com" → "allrecipes.com", for messages.
String siteName(Uri url) => url.host.replaceFirst(RegExp(r'^www\.'), '');

/// "Easy Chili | Budget Bytes" → "Easy Chili", when the last part is the
/// site's own name (it appears in the address).
String withoutSiteName(String title, Uri pageUrl) {
  final parts = title.split(RegExp(r'\s+[|–—-]\s+'));
  if (parts.length < 2) return title;
  String squash(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final site = squash(parts.last);
  if (site.isEmpty || !squash(pageUrl.host).contains(site)) return title;
  return title
      .substring(0, title.lastIndexOf(parts.last))
      .replaceFirst(RegExp(r'\s+[|–—-]\s+$'), '');
}

/// A recipe name guessed from its address, for text shared without one:
/// ".../recipe/23600/worlds-best-lasagna/" → "Worlds best lasagna". Null
/// when the address doesn't read as a name.
String? titleFromLink(Uri url) {
  final segment = url.pathSegments.lastWhere(
    (s) => s.isNotEmpty,
    orElse: () => '',
  );
  final words = segment
      .replaceFirst(RegExp(r'\.(html?|php|aspx?)$'), '')
      .split(RegExp(r'[-_]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  // "...-recipe-1940592": the id and the word "recipe" aren't the name.
  while (words.isNotEmpty &&
      RegExp(r'^(\d+|recipes?)$', caseSensitive: false).hasMatch(words.last)) {
    words.removeLast();
  }
  if (words.length < 2 ||
      words.any(
        (w) => !RegExp(r'^[a-z0-9]+$', caseSensitive: false).hasMatch(w),
      )) {
    return null;
  }
  final name = words.join(' ').toLowerCase();
  return name[0].toUpperCase() + name.substring(1);
}
