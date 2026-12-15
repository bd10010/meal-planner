import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../importers/links.dart';

/// What the page in the in-app browser tells the screen as it loads.
/// [onProgress] goes from 0 to 100; [onAddress] says where the page is
/// after a link was followed or back was pressed.
typedef BrowserEvents = ({
  void Function(int percent) onProgress,
  void Function(Uri address) onAddress,
});

/// A page in the in-app browser (D-028): what the screen shows, and the
/// HTML "Get recipe" reads. [WebBrowserPage] is a real WebView; widget
/// tests swap in a fake through [browserPageProvider].
abstract interface class BrowserPage {
  /// The page itself, for the screen to show.
  Widget get view;

  Future<void> open(Uri url);

  /// The page's HTML as it stands now, including what its scripts added.
  Future<String> html();

  /// Where the page is now; null before anything has loaded.
  Future<Uri?> address();

  /// Back in the page's own history; false when there's nothing before.
  Future<bool> back();
}

/// Makes the in-app browser's page. Overridden in widget tests.
final browserPageProvider = Provider<BrowserPage Function(BrowserEvents)>(
  (ref) => WebBrowserPage.new,
);

/// The page in a WebView: Android's own browser engine, with its own
/// User-Agent. The owner is the one looking at the page, so this is the
/// honest way into sites that refuse apps (D-025, D-028, L-027): the app
/// never changes what the WebView says it is.
class WebBrowserPage implements BrowserPage {
  WebBrowserPage(BrowserEvents events) {
    _controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: events.onProgress,
          onUrlChange: (change) {
            final address = Uri.tryParse(change.url ?? '');
            if (address != null && address.hasScheme) {
              events.onAddress(address);
            }
          },
          onNavigationRequest: _allow,
        ),
      );
  }

  final _controller = WebViewController();

  /// Links to other apps (intent:, market:, mailto:) go nowhere: the
  /// browser is only for reading the recipe. An http page the owner goes
  /// to loads over https instead (frames inside a page are left alone).
  NavigationDecision _allow(NavigationRequest request) {
    if (!isWebAddress(request.url)) return NavigationDecision.prevent;
    final url = Uri.parse(request.url);
    if (url.scheme == 'https' || !request.isMainFrame) {
      return NavigationDecision.navigate;
    }
    _controller.loadRequest(withHttps(url));
    return NavigationDecision.prevent;
  }

  @override
  Widget get view => WebViewWidget(controller: _controller);

  @override
  Future<void> open(Uri url) => _controller.loadRequest(withHttps(url));

  @override
  Future<String> html() async => javaScriptString(
    await _controller.runJavaScriptReturningResult(
      'document.documentElement.outerHTML',
    ),
  );

  @override
  Future<Uri?> address() async =>
      Uri.tryParse(await _controller.currentUrl() ?? '');

  @override
  Future<bool> back() async {
    if (!await _controller.canGoBack()) return false;
    await _controller.goBack();
    return true;
  }
}

/// Only http and https pages open in the in-app browser.
bool isWebAddress(String url) {
  final scheme = Uri.tryParse(url)?.scheme;
  return scheme == 'https' || scheme == 'http';
}

/// Whether two addresses are the same page, whatever their query, fragment,
/// "www." or trailing slash.
bool samePage(Uri a, Uri b) {
  String path(Uri u) =>
      u.path.endsWith('/') ? u.path.substring(0, u.path.length - 1) : u.path;
  return siteName(a) == siteName(b) && path(a) == path(b);
}

/// A string returned by `runJavaScriptReturningResult`. Android hands it
/// back JSON-encoded (in quotes, with escapes); iOS as it is.
String javaScriptString(Object result) {
  if (result is String && result.length >= 2 && result.startsWith('"')) {
    try {
      final decoded = jsonDecode(result);
      if (decoded is String) return decoded;
    } on FormatException {
      // Not JSON after all: use it as it is.
    }
  }
  return result.toString();
}
