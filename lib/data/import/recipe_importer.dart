import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/recipes/recipe_draft.dart';
import '../../importers/links.dart';
import '../../importers/recipe_parser.dart';
import '../../importers/tag_matching.dart';
import '../../importers/web_recipe_parser.dart';
import '../db/database.dart' show Tag;
import '../db/tables.dart' show newId;
import '../photos/photo_store.dart';

/// Why an import failed, worded for the owner.
class ImportFailure implements Exception {
  const ImportFailure(this.message, {this.browsable = false});

  final String message;

  /// Opening the page in the in-app browser might still get the recipe
  /// (D-028): the site refused the app, or its recipe wasn't in the page
  /// as sent. False when the page is missing or the phone is offline.
  final bool browsable;

  @override
  String toString() => message;
}

class ImportResult {
  const ImportResult({
    required this.draft,
    required this.complete,
    required this.photoMissed,
  });

  /// Ready for the editor: photo downloaded, tags matched. Not saved.
  final RecipeDraft draft;

  /// False when the page had no recipe data, only its title and photo.
  final bool complete;

  /// The page named a photo, but it couldn't be downloaded.
  final bool photoMissed;
}

/// Imports a recipe from a link (Phase 1b, D-015): fetches the page, parses
/// it, downloads its photo into the [PhotoStore] and matches its cuisine
/// and category to the owner's tags. Nothing is saved: the editor shows the
/// draft for review (D-004). If the editor is closed without saving, it
/// deletes the photo again.
class RecipeImporter {
  RecipeImporter({
    required http.Client client,
    required PhotoStore photos,
    RecipeParser? parser,
    this.photoAnswerTimeout = const Duration(seconds: 10),
  }) : _client = client,
       _photos = photos,
       _parser = parser ?? WebRecipeParser(newId: newId);

  final http.Client _client;
  final PhotoStore _photos;
  final RecipeParser _parser;

  /// How long a photo server gets to start answering. One that hasn't by
  /// then usually never will, and the owner is waiting (L-032).
  final Duration photoAnswerTimeout;

  /// The app says honestly what it is. Sites that refuse apps (Allrecipes,
  /// Food Network, Cloudflare checks) get a clear message and the "Type it
  /// in instead" route, never workarounds (L-027).
  static const _headers = {
    'User-Agent':
        'MealPlanner/1.0 (personal recipe app; imports one page when its '
        'owner asks)',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9',
  };

  static const _pageTimeout = Duration(seconds: 20);

  /// For downloading the photo once the server has answered.
  static const _photoTimeout = Duration(seconds: 30);

  /// Bigger photos are skipped rather than filling the phone.
  static const _maxPhotoBytes = 15 * 1024 * 1024;

  /// Throws [ImportFailure] when the page can't be fetched or holds no
  /// recipe (not even a title).
  Future<ImportResult> importFrom(Uri url, {required List<Tag> tags}) async {
    final page = await _fetchPage(url);
    final found = _parser.parse(page, pageUrl: url);
    if (found == null) {
      throw const ImportFailure(
        "Couldn't find a recipe on that page.",
        browsable: true,
      );
    }
    return _finish(found, url, tags);
  }

  /// Imports from a page the owner opened in the in-app browser (D-028):
  /// [html] is the page as the browser shows it, and [url] its address.
  /// Only a whole recipe counts here (ingredients or steps): null when the
  /// page has none, so the owner can go to the recipe and try again.
  Future<ImportResult?> importFromPage(
    String html,
    Uri url, {
    required List<Tag> tags,
  }) async {
    final found = _parser.parse(html, pageUrl: url);
    if (found == null || !found.complete) return null;
    return _finish(found, url, tags);
  }

  Future<ImportResult> _finish(
    ImportedRecipe found,
    Uri url,
    List<Tag> tags,
  ) async {
    final imageUrl = found.imageUrl;
    final photo = imageUrl == null
        ? null
        : await _downloadPhoto(imageUrl, page: url);
    final tagIds = matchTagIds(found, [
      for (final t in tags) (id: t.id, name: t.name, kind: t.kind),
    ]);
    return ImportResult(
      draft: found.draft.withPhotoAndTags(coverPhoto: photo, tagIds: tagIds),
      complete: found.complete,
      photoMissed: imageUrl != null && photo == null,
    );
  }

  Future<String> _fetchPage(Uri url) async {
    final site = siteName(url);
    final http.Response res;
    try {
      res = await _client
          .get(withHttps(url), headers: _headers)
          .timeout(_pageTimeout);
    } on TimeoutException {
      throw ImportFailure('$site took too long to answer.', browsable: true);
    } on IOException {
      throw ImportFailure(
        "Couldn't reach $site. Check the internet connection and the link.",
      );
    } on http.ClientException {
      throw ImportFailure(
        "Couldn't reach $site. Check the internet connection and the link.",
      );
    }
    final code = res.statusCode;
    if (code == 404 || code == 410) {
      throw ImportFailure(
        "$site says that page doesn't exist (error $code). Check the link.",
      );
    }
    if (code == 401 || code == 403 || code == 429 || code == 503) {
      throw ImportFailure(
        "$site doesn't let apps read its pages (error $code). Open the page "
        'here instead, then tap Get recipe.',
        browsable: true,
      );
    }
    if (code < 200 || code >= 300) {
      throw ImportFailure(
        '$site answered with an error ($code).',
        browsable: true,
      );
    }
    return decodeBody(res);
  }

  /// Null when the photo can't be had; the recipe imports without it.
  Future<String?> _downloadPhoto(Uri url, {required Uri page}) async {
    try {
      final request = http.Request('GET', withHttps(url))
        ..headers.addAll({
          ..._headers,
          // No AVIF: Flutter can't show it on every Android version.
          'Accept': 'image/webp,image/png,image/jpeg,*/*;q=0.5',
          // Some photo servers only serve their own site's pages.
          'Referer': page.toString(),
        });
      final res = await _client.send(request).timeout(photoAnswerTimeout);
      if (res.statusCode != 200 || (res.contentLength ?? 0) > _maxPhotoBytes) {
        res.stream.listen(null).cancel();
        return null;
      }
      final bytes = await res.stream.toBytes().timeout(_photoTimeout);
      if (bytes.length > _maxPhotoBytes) return null;
      final ext = imageExtension(bytes);
      return ext == null ? null : _photos.saveBytes(bytes, ext);
    } on Exception {
      return null;
    }
  }
}

/// The page's text. `http` reads a page without a declared charset as
/// Latin-1, which garbles "½" and "–" on the many UTF-8 pages that only
/// declare it in a `<meta>` tag, so UTF-8 is the default here.
String decodeBody(http.Response res) {
  final charset = RegExp(
    r'''charset=["']?([\w-]+)''',
    caseSensitive: false,
  ).firstMatch(res.headers['content-type'] ?? '')?.group(1);
  final encoding = charset == null ? null : Encoding.getByName(charset);
  if (encoding != null && encoding != utf8) {
    try {
      return encoding.decode(res.bodyBytes);
    } on FormatException {
      // Fall through to UTF-8.
    }
  }
  return utf8.decode(res.bodyBytes, allowMalformed: true);
}

/// The file extension for an image the app can show (JPEG, PNG, WebP,
/// GIF), from its first bytes; null for anything else (AVIF, SVG, an error
/// page). Servers' content types are often missing or wrong.
String? imageExtension(List<int> b) {
  bool starts(List<int> sig, [int at = 0]) {
    if (b.length < at + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[at + i] != sig[i]) return false;
    }
    return true;
  }

  if (starts([0xFF, 0xD8, 0xFF])) return '.jpg';
  if (starts([0x89, 0x50, 0x4E, 0x47])) return '.png';
  if (starts([0x47, 0x49, 0x46, 0x38])) return '.gif';
  if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
    return '.webp';
  }
  return null;
}
