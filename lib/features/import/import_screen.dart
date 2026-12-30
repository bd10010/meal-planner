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
import '../../importers/recipe_page_text.dart';
import '../../importers/recipe_parser.dart';
import '../../importers/shared_text.dart';
import '../../importers/tag_matching.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../recipe_edit/recipe_editor_screen.dart';
import 'recipe_browser.dart';

/// The "+" sheet's "From a link": asks for the link, filled in from the
/// clipboard when it holds one, then opens [ImportScreen]. [versionOf]:
/// the recipe is another version of that one's dish (D-230).
Future<void> importFromLink(BuildContext context, {String? versionOf}) async {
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
  context.push(Paths.importRecipe(url.toString(), versionOf: versionOf));
}

/// The "+" sheet's "Paste a recipe": reads what was copied, a recipe's text
/// or a link, and opens it (D-026). [versionOf] as [importFromLink].
Future<void> pasteRecipe(BuildContext context, {String? versionOf}) async {
  var text = '';
  try {
    text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  } on Exception {
    // No clipboard to read: same as an empty one.
  }
  if (!context.mounted) return;
  if (!openShared(
    GoRouter.of(context),
    readSharedText(text),
    versionOf: versionOf,
  )) {
    showSnack(
      context,
      text.trim().isEmpty
          ? "Nothing's copied. Copy the recipe's text, or its link, first."
          : "The copied text isn't a recipe. Copy its ingredients and steps, "
                'or its link.',
    );
  }
}

/// [readShared] with the app's ids.
Shared readSharedText(String text, {String? subject}) =>
    readShared(text, subject: subject, newId: newId);

/// Opens what was shared or pasted: a link in [ImportScreen], a recipe's
/// text in [PastedRecipeScreen]. False when it held neither, for the caller
/// to say so.
bool openShared(GoRouter router, Shared shared, {String? versionOf}) {
  switch (shared) {
    case SharedLink(:final url):
      router.push(Paths.importRecipe(url.toString(), versionOf: versionOf));
    case SharedRecipe(:final recipe):
      router.push(
        versionOf == null ? Paths.pasteRecipe : Paths.pasteVersion(versionOf),
        extra: recipe,
      );
    case SharedNothing():
      return false;
  }
  return true;
}

/// The owner's tags, for matching an import's cuisine and category.
Future<List<Tag>> loadTags(WidgetRef ref) async {
  // Listened to while waiting: a StreamProvider nobody listens to is
  // paused, and its future never completes (L-028).
  final keepAlive = ref.listenManual(tagsProvider, (_, _) {});
  try {
    return await ref.read(tagsProvider.future);
  } finally {
    keepAlive.close();
  }
}

/// `/recipe/import?url=…`: gets the recipe from a link, then turns into the
/// editor, filled in for the owner to check and save (D-004, D-015).
/// Opened from the "+" sheet and by sharing a link to the app. When the
/// site refuses the app, "Open the page" turns it into the in-app browser
/// (D-028), whose "Get recipe" leads to the same editor.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key, required this.url, this.versionOf});

  final String url;

  /// Saved as another version of that recipe's dish (D-230).
  final String? versionOf;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  late final Uri? _url = firstWebLink(widget.url);
  ImportResult? _result;

  /// "Type it in instead": an empty recipe that keeps the link.
  RecipeDraft? _manual;
  String? _error;

  /// The in-app browser might still get the recipe (`ImportFailure`).
  bool _browsable = false;

  /// "Open the page": the in-app browser is showing.
  bool _browsing = false;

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
      final tags = await loadTags(ref);
      final result = await importer.importFrom(_url!, tags: tags);
      if (!mounted) {
        // Closed while loading: don't leave the photo behind.
        if (result.draft.coverPhoto case final photo?) photos.delete(photo);
        return;
      }
      setState(() => _result = result);
    } on ImportFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _browsable = e.browsable;
        });
      }
    } catch (e) {
      // A page shaped in a way the parser didn't expect.
      if (mounted) {
        setState(() {
          _error = "Couldn't read that page ($e).";
          _browsable = true;
        });
      }
    }
  }

  /// The in-app browser's "Get recipe": false when the page has no recipe.
  Future<bool> _readPage(String html, Uri address) async {
    final importer = ref.read(recipeImporterProvider);
    final photos = ref.read(photoStoreProvider);
    final tags = await loadTags(ref);
    final result = await importer.importFromPage(html, address, tags: tags);
    if (result == null) return false;
    if (!mounted) {
      // Closed while reading: don't leave the photo behind.
      if (result.draft.coverPhoto case final photo?) photos.delete(photo);
      return true;
    }
    setState(() {
      _browsing = false;
      _result = result;
    });
    return true;
  }

  void _retry() {
    setState(() => _error = null);
    _run();
  }

  String _notice(ImportResult r) {
    // The browser may have followed links to another page.
    final source = r.draft.sourceUrl;
    final site = siteName(source == null ? _url! : Uri.parse(source));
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
      return RecipeEditorScreen(
        draft: r.draft,
        notice: _notice(r),
        versionOf: widget.versionOf,
      );
    }
    if (_manual case final d?) {
      return RecipeEditorScreen(draft: d, versionOf: widget.versionOf);
    }
    if (_browsing) return RecipeBrowser(url: _url!, read: _readPage);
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
                    if (_url != null && _browsable) ...[
                      FilledButton.icon(
                        onPressed: () => setState(() => _browsing = true),
                        icon: const Icon(Icons.open_in_browser),
                        label: const Text('Open the page'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_url != null) ...[
                      (_browsable ? OutlinedButton.icon : FilledButton.icon)(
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

/// `/recipe/paste`: a recipe read from shared or copied text (D-026), or
/// from a photo (`/recipe/photo`, D-355), its
/// cuisine and category matched to the owner's tags, in the editor for the
/// owner to check and save. Without a recipe (a route opened without one),
/// it's a blank new recipe.
class PastedRecipeScreen extends ConsumerStatefulWidget {
  const PastedRecipeScreen({super.key, required this.recipe, this.versionOf});

  final ImportedRecipe? recipe;

  /// Saved as another version of that recipe's dish (D-230).
  final String? versionOf;

  @override
  ConsumerState<PastedRecipeScreen> createState() => _PastedRecipeScreenState();
}

class _PastedRecipeScreenState extends ConsumerState<PastedRecipeScreen> {
  RecipeDraft? _draft;

  @override
  void initState() {
    super.initState();
    if (widget.recipe case final recipe?) _matchTags(recipe);
  }

  Future<void> _matchTags(ImportedRecipe recipe) async {
    var draft = recipe.draft;
    try {
      final tags = await loadTags(ref);
      draft = draft.withPhotoAndTags(
        tagIds: matchTagIds(recipe, [
          for (final t in tags) (id: t.id, name: t.name, kind: t.kind),
        ]),
      );
    } catch (_) {
      // Without tags, the rest is still worth having.
    }
    if (mounted) setState(() => _draft = draft);
  }

  String _notice(ImportedRecipe r) {
    if (!r.complete) {
      return "Couldn't tell the ingredients from the steps, so the text is "
          'in Notes. Move it where it belongs, then Save.';
    }
    // Amounts are what text recognition gets wrong.
    if (r.draft.sourceType == RecipeSource.photo) {
      const check =
          'Filled in from the photo. Check the amounts and the steps '
          'against it, then Save.';
      // The ones that look wrong, by name (D-356). Three are enough to read.
      final doubtful = doubtfulAmounts([
        for (final i in r.draft.ingredients) i.rawText,
      ]);
      if (doubtful.isEmpty) return check;
      final names = [for (final d in doubtful.take(3)) '“$d”'].join(', ');
      final more = doubtful.length > 3 ? ' and more' : '';
      return '$check These were hard to read: $names$more.';
    }
    final link = r.draft.sourceUrl;
    final on = link == null ? '' : ' on ${siteName(Uri.parse(link))}';
    return "Filled in from the recipe's text$on. Check the ingredients and "
        'steps, then Save.';
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    if (recipe == null) return RecipeEditorScreen(versionOf: widget.versionOf);
    if (_draft case final draft?) {
      return RecipeEditorScreen(
        draft: draft,
        notice: _notice(recipe),
        versionOf: widget.versionOf,
      );
    }
    // Only while the tags load, which is quick.
    return Scaffold(appBar: AppBar(leading: const CloseButton()));
  }
}
