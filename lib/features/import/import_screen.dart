import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/import/recipe_importer.dart';
import '../../data/providers.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../importers/links.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../recipe_edit/recipe_editor_screen.dart';

/// The "+" sheet's "From a link": asks for the link, filled in from the
/// clipboard when it holds one, then opens [ImportScreen].
Future<void> importFromLink(BuildContext context) async {
  var initial = '';
  try {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    initial = firstWebLink(clip?.text ?? '')?.toString() ?? '';
  } on Exception {
    // No clipboard to read: start empty.
  }
  if (!context.mounted) return;
  final text = await askText(
    context,
    title: 'Recipe link',
    hint: 'Paste the link',
    initial: initial,
    action: 'Get recipe',
    keyboardType: TextInputType.url,
  );
  if (text == null || !context.mounted) return;
  final url = firstWebLink(text);
  if (url == null) {
    showSnack(context, "That doesn't look like a link");
    return;
  }
  context.push(Paths.importRecipe(url.toString()));
}

/// `/recipe/import?url=…`: gets the recipe from a link, then turns into the
/// editor, filled in for the owner to check and save (D-004, D-015).
/// Opened from the "+" sheet and by sharing a link to the app.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key, required this.url});

  final String url;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  late final Uri? _url = firstWebLink(widget.url);
  ImportResult? _result;

  /// "Type it in instead": an empty recipe that keeps the link.
  RecipeDraft? _manual;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_url == null) {
      _error = "That isn't a link.";
    } else {
      _run();
    }
  }

  Future<void> _run() async {
    final importer = ref.read(recipeImporterProvider);
    final photos = ref.read(photoStoreProvider);
    try {
      // Listened to while waiting: a StreamProvider nobody listens to is
      // paused, and its future never completes (L-028).
      final keepAlive = ref.listenManual(tagsProvider, (_, _) {});
      final List<Tag> tags;
      try {
        tags = await ref.read(tagsProvider.future);
      } finally {
        keepAlive.close();
      }
      final result = await importer.importFrom(_url!, tags: tags);
      if (!mounted) {
        // Closed while loading: don't leave the photo behind.
        if (result.draft.coverPhoto case final photo?) photos.delete(photo);
        return;
      }
      setState(() => _result = result);
    } on ImportFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      // A page shaped in a way the parser didn't expect.
      if (mounted) setState(() => _error = "Couldn't read that page ($e).");
    }
  }

  void _retry() {
    setState(() => _error = null);
    _run();
  }

  String _notice(ImportResult r) {
    final site = siteName(_url!);
    final missedPhoto = r.photoMissed
        ? " The photo couldn't be downloaded."
        : '';
    if (!r.complete) {
      return "$site's page doesn't list the ingredients and steps in a way "
          'the app can read, so only the name came through. Add the rest, '
          'or try "Paste steps".$missedPhoto';
    }
    return 'From $site. Check it over, then Save.$missedPhoto';
  }

  @override
  Widget build(BuildContext context) {
    if (_result case final r?) {
      return RecipeEditorScreen(draft: r.draft, notice: _notice(r));
    }
    if (_manual case final d?) return RecipeEditorScreen(draft: d);
    final theme = Theme.of(context);
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: const Text('From a link'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: error == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 24),
                    Text(
                      'Getting the recipe from ${siteName(_url!)}…',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.link_off,
                      size: 48,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      error,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),
                    if (_url != null) ...[
                      FilledButton.icon(
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => setState(
                        () => _manual = RecipeDraft(
                          title: '',
                          sourceType: _url == null
                              ? RecipeSource.manual
                              : RecipeSource.url,
                          sourceUrl: _url?.toString(),
                        ),
                      ),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Type it in instead'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
