import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../importers/links.dart';
import '../common/snack.dart';
import 'browser_page.dart';

/// The in-app browser (D-028): the recipe's page, opened from a link the
/// site wouldn't let the app read, with "Get recipe" at the bottom. The
/// owner can scroll, close pop-ups and follow links; "Get recipe" reads the
/// page as it is now.
///
/// Back goes back in the page's history, then closes; ✕ closes at once.
/// Back on the first page closes even when that page added history entries
/// of its own (Food Network does).
class RecipeBrowser extends ConsumerStatefulWidget {
  const RecipeBrowser({super.key, required this.url, required this.read});

  final Uri url;

  /// Reads a recipe from the page's [html] at [address]. True when it found
  /// one (the caller then moves on to the editor); false when the page has
  /// none.
  final Future<bool> Function(String html, Uri address) read;

  @override
  ConsumerState<RecipeBrowser> createState() => _RecipeBrowserState();
}

class _RecipeBrowserState extends ConsumerState<RecipeBrowser> {
  late final BrowserPage _page = ref.read(browserPageProvider)((
    onProgress: _onProgress,
    onAddress: _onAddress,
  ));
  late Uri _address = widget.url;

  /// Where the browser landed first.
  Uri? _start;
  int _percent = 0;
  bool _getting = false;

  @override
  void initState() {
    super.initState();
    _page.open(widget.url);
  }

  void _onProgress(int percent) {
    if (mounted) setState(() => _percent = percent);
  }

  void _onAddress(Uri address) {
    _start ??= address;
    if (mounted) setState(() => _address = address);
  }

  Future<void> _getRecipe() async {
    setState(() => _getting = true);
    try {
      final html = await _page.html();
      final address = await _page.address() ?? _address;
      final found = await widget.read(html, address);
      if (!found && mounted) {
        showSnack(
          context,
          _percent < 100
              ? 'The page is still loading. Try again when it has finished.'
              : 'No recipe on this page. Open the recipe itself, or select '
                    'its text and tap Add recipe.',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, "Couldn't read this page ($e).");
    } finally {
      if (mounted) setState(() => _getting = false);
    }
  }

  Future<void> _back() async {
    final start = _start;
    final onFirstPage = start != null && samePage(_address, start);
    if (!onFirstPage && await _page.back()) return;
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () => context.pop(),
          ),
          title: Text(siteName(_address)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: _percent < 100
                ? LinearProgressIndicator(
                    value: _percent == 0 ? null : _percent / 100,
                  )
                : const SizedBox.shrink(),
          ),
        ),
        body: _page.view,
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: FilledButton.icon(
              onPressed: _getting ? null : _getRecipe,
              icon: _getting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download),
              label: Text(_getting ? 'Getting the recipe…' : 'Get recipe'),
            ),
          ),
        ),
      ),
    );
  }
}
