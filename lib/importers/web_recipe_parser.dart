import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../domain/recipes/recipe_draft.dart';
import '../domain/recipes/recipe_enums.dart';
import 'html_text.dart';
import 'recipe_parser.dart';
import 'schema_recipe.dart';

/// Reads a recipe page (D-015). Almost every recipe site embeds a
/// schema.org `Recipe` for Google, so that comes first:
/// 1. JSON-LD (`<script type="application/ld+json">`), including `@graph`
///    pages and `{"@id"}` references;
/// 2. microdata (`itemtype=".../Recipe"`, `itemprop=…`), on older sites;
/// 3. otherwise just the page's title, photo and description, marked
///    incomplete, for the owner to finish.
class WebRecipeParser implements RecipeParser {
  WebRecipeParser({required this.newId});

  final String Function() newId;

  @override
  ImportedRecipe? parse(String source, {required Uri pageUrl}) {
    final doc = html.parse(source);
    final page = _PageMeta.read(doc, pageUrl);
    final found =
        _fromJsonLd(doc, pageUrl, page) ?? _fromMicrodata(doc, pageUrl, page);
    if (found != null) return found;
    final title = page.sharedTitle;
    if (title == null) return null;
    return ImportedRecipe(
      draft: RecipeDraft(
        title: title,
        description: page.description,
        sourceType: RecipeSource.url,
        sourceUrl: pageUrl.toString(),
      ),
      imageUrl: page.image,
      complete: false,
    );
  }

  ImportedRecipe? _fromJsonLd(Document doc, Uri pageUrl, _PageMeta page) {
    final nodes = <Map<String, Object?>>[];
    final byId = <String, Map<String, Object?>>{};
    void collect(Object? v) {
      switch (v) {
        case final List<Object?> l:
          l.forEach(collect);
        case final Map<String, Object?> m:
          nodes.add(m);
          final id = m['@id'];
          if (id is String && !_isReference(m)) byId.putIfAbsent(id, () => m);
          m.values.forEach(collect);
      }
    }

    for (final script in doc.querySelectorAll('script')) {
      final type = script.attributes['type']?.toLowerCase() ?? '';
      if (type.contains('ld+json')) collect(_decodeJson(script.text));
    }
    final recipes = [
      for (final n in nodes)
        if (schemaTypes(n).contains('Recipe')) n,
    ];
    if (recipes.isEmpty) return null;
    // A page can hold several (a roundup); the first with ingredients wins.
    final recipe = recipes.firstWhere(
      (r) => r['recipeIngredient'] != null || r['ingredients'] != null,
      orElse: () => recipes.first,
    );
    return recipeFromSchema(
      recipe,
      pageUrl: pageUrl,
      newId: newId,
      resolve: (v) => v is Map && _isReference(v) ? byId[v['@id']] ?? v : v,
      fallbackTitle: page.title,
      fallbackImage: page.image,
    );
  }

  ImportedRecipe? _fromMicrodata(Document doc, Uri pageUrl, _PageMeta page) {
    final scope = doc
        .querySelectorAll('[itemscope]')
        .where(
          (e) => RegExp(
            r'schema\.org/Recipe\b',
          ).hasMatch(e.attributes['itemtype'] ?? ''),
        )
        .firstOrNull;
    if (scope == null) return null;
    return recipeFromSchema(
      _microdataItem(scope),
      pageUrl: pageUrl,
      newId: newId,
      fallbackTitle: page.title,
      fallbackImage: page.image,
    );
  }
}

/// `{"@id": "…"}` (perhaps with a `@type`): a pointer to another node.
bool _isReference(Map<Object?, Object?> m) =>
    m['@id'] is String && m.keys.every((k) => k == '@id' || k == '@type');

/// JSON-LD as sites write it. Some wrap it in comments or CDATA, or leave
/// raw line breaks inside strings or trailing commas, which strict JSON
/// rejects: those get one repair attempt.
Object? _decodeJson(String raw) {
  final s = raw
      .trim()
      .replaceFirst(RegExp(r'^(?://\s*)?<!\[CDATA\['), '')
      .replaceFirst(RegExp(r'(?://\s*)?\]\]>$'), '')
      .replaceFirst(RegExp(r'^<!--'), '')
      .replaceFirst(RegExp(r'-->$'), '');
  try {
    return jsonDecode(s);
  } on FormatException {
    final repaired = s
        .replaceAll(RegExp(r'[\u0000-\u001f]'), ' ')
        .replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!);
    try {
      return jsonDecode(repaired);
    } on FormatException {
      return null;
    }
  }
}

/// A microdata item as a JSON-LD-like map: each `itemprop` becomes a key
/// holding a list of values; nested `itemscope`s become maps.
Map<String, Object?> _microdataItem(Element scope) {
  final type = (scope.attributes['itemtype'] ?? '').trim().split(' ').first;
  final map = <String, Object?>{'@type': type.split('/').last};
  void visit(Element e) {
    for (final child in e.children) {
      final props = child.attributes['itemprop'];
      final isScope = child.attributes.containsKey('itemscope');
      if (props != null) {
        final value = isScope ? _microdataItem(child) : _microdataValue(child);
        for (final p in props.trim().split(RegExp(r'\s+'))) {
          (map.putIfAbsent(p, () => <Object?>[]) as List<Object?>).add(value);
        }
      } else if (!isScope) {
        visit(child);
      }
    }
  }

  visit(scope);
  return map;
}

String _microdataValue(Element e) {
  final a = e.attributes;
  return a['content'] ??
      switch (e.localName) {
        'img' ||
        'source' ||
        'video' ||
        'audio' ||
        'iframe' ||
        'embed' => a['data-src'] ?? a['data-lazy-src'] ?? a['src'],
        'a' || 'link' || 'area' => a['href'],
        'time' => a['datetime'],
        'data' || 'meter' => a['value'],
        _ => null,
      } ??
      tidyText(blockText(e));
}

/// What any page says about itself, from its `<meta>` tags and `<title>`.
class _PageMeta {
  factory _PageMeta.read(Document doc, Uri pageUrl) {
    String? meta(String key) {
      for (final m in doc.querySelectorAll('meta')) {
        final name = (m.attributes['property'] ?? m.attributes['name'])
            ?.toLowerCase();
        final content = m.attributes['content'];
        if (name == key && content != null && content.trim().isNotEmpty) {
          return cleanText(content);
        }
      }
      return null;
    }

    String? short(String? title) =>
        title == null ? null : _withoutSiteName(title, pageUrl);
    final shared = meta('og:title') ?? meta('twitter:title');
    final image =
        meta('og:image') ?? meta('og:image:url') ?? meta('twitter:image');
    final imageUrl = image == null ? null : Uri.tryParse(image);
    return _PageMeta(
      short(
        shared ?? _nonEmpty(tidyText(doc.querySelector('title')?.text ?? '')),
      ),
      short(shared),
      meta('og:description') ?? meta('description'),
      imageUrl == null ? null : pageUrl.resolveUri(imageUrl),
    );
  }

  const _PageMeta(this.title, this.sharedTitle, this.description, this.image);

  /// The page's title for sharing, else its `<title>`.
  final String? title;

  /// Only the title made for sharing (`og:title`). Block and error pages
  /// ("Just a moment…", "Access Denied") don't have one, so a page without
  /// recipe data needs it to count as a recipe at all.
  final String? sharedTitle;
  final String? description;
  final Uri? image;
}

String? _nonEmpty(String s) => s.isEmpty ? null : s;

/// "Easy Chili | Budget Bytes" → "Easy Chili", when the last part is the
/// site's own name (it appears in the address).
String _withoutSiteName(String title, Uri pageUrl) {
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
