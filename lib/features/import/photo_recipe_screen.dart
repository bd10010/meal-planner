import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/receipts/receipt_ocr.dart';
import '../../importers/photo_recipe_parser.dart';
import '../../importers/recipe_parser.dart';
import '../common/snack.dart';
import '../receipts/receipt_providers.dart';
import 'import_screen.dart';

/// "From a photo" (2c, D-355): opens the scanner, then
/// [PhotoRecipeScreen] with the photos taken or picked. Backing out of the
/// scanner does nothing. [versionOf]: the recipe is another version of that
/// one's dish (D-230).
Future<void> recipeFromPhoto(BuildContext context, {String? versionOf}) async {
  // Taken now: the sheet that asked is closing.
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final scanner = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(receiptScannerProvider);
  final List<String>? photos;
  try {
    photos = await scanner.scan();
  } on Object catch (e) {
    // A message of its own, so a report says which way it failed (L-031).
    showSnackOn(messenger, "The scanner couldn't start ($e)");
    return;
  }
  if (photos == null || photos.isEmpty) return;
  await router.push(Paths.photoRecipe(versionOf: versionOf), extra: photos);
}

/// `/recipe/photo`: reads the [photos] of one recipe, then turns into the
/// editor, filled in for the owner to check and save (D-004).
class PhotoRecipeScreen extends ConsumerStatefulWidget {
  const PhotoRecipeScreen({super.key, required this.photos, this.versionOf});

  final List<String> photos;
  final String? versionOf;

  @override
  ConsumerState<PhotoRecipeScreen> createState() => _PhotoRecipeScreenState();
}

class _PhotoRecipeScreenState extends ConsumerState<PhotoRecipeScreen> {
  ImportedRecipe? _recipe;

  /// Why there's no recipe to show.
  String? _problem;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    // Taken before the first wait: the owner may leave while it reads.
    final scanner = ref.read(receiptScannerProvider);
    final log = ref.read(recipeTextLogProvider);
    final now = ref.read(clockProvider)();
    final pages = <OcrPage>[];
    try {
      for (final p in widget.photos) {
        pages.add(await scanner.read(p));
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() => _problem = "The photo couldn't be read ($e).");
      }
      return;
    } finally {
      unawaited(scanner.discard(widget.photos));
    }
    // Saved or not, for calibrating the rules (D-068).
    unawaited(log.keep(pages, now));
    final recipe = PhotoRecipeParser(newId: newId).parse(pages);
    if (!mounted) return;
    setState(() {
      _recipe = recipe;
      if (recipe == null) _problem = 'No recipe found in the photo.';
    });
  }

  Future<void> _scanAgain() async {
    final navigator = Navigator.of(context);
    final again = recipeFromPhoto(context, versionOf: widget.versionOf);
    navigator.pop();
    await again;
  }

  @override
  Widget build(BuildContext context) {
    if (_recipe case final recipe?) {
      return PastedRecipeScreen(recipe: recipe, versionOf: widget.versionOf);
    }
    final theme = Theme.of(context);
    final problem = _problem;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: const Text('From a photo'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: problem == null
                ? [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 24),
                    Text(
                      'Reading the recipe…',
                      style: theme.textTheme.bodyLarge,
                    ),
                  ]
                : [
                    Text(
                      problem,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lay the page flat in good light, with all of the '
                      'recipe in the photo. Handwriting often can\'t be read.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _scanAgain,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Scan again'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.pushReplacement(
                        widget.versionOf == null
                            ? Paths.newRecipe
                            : Paths.newVersion(widget.versionOf!),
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
