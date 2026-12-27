import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/sharing/recipe_files.dart';
import '../../domain/recipes/recipe_file.dart';
import '../recipe_edit/recipe_editor_screen.dart';

/// A file opened in the app, as the router's `extra`: its bytes, or why
/// Android couldn't read it.
typedef ReceivedFile = ({Uint8List? bytes, String? error});

/// `/recipe/received`: a recipe another phone sent as a file (5a, D-275),
/// in the editor, filled in, for the owner to check and save. Nothing is
/// saved before Save (D-004).
class ReceivedRecipeScreen extends ConsumerStatefulWidget {
  const ReceivedRecipeScreen({super.key, required this.file});

  final ReceivedFile? file;

  @override
  ConsumerState<ReceivedRecipeScreen> createState() =>
      _ReceivedRecipeScreenState();
}

class _ReceivedRecipeScreenState extends ConsumerState<ReceivedRecipeScreen> {
  ReceivedRecipe? _recipe;
  String? _error;

  @override
  void initState() {
    super.initState();
    final bytes = widget.file?.bytes;
    if (bytes == null) {
      _error = widget.file?.error ?? "Couldn't open the file.";
    } else {
      _open(bytes);
    }
  }

  Future<void> _open(Uint8List bytes) async {
    final photos = ref.read(photoStoreProvider);
    try {
      final r = await ref.read(recipeFilesProvider).open(bytes);
      if (!mounted) {
        // Closed while opening: don't leave its photos behind.
        for (final p in {
          r.draft.coverPhoto,
          for (final s in r.draft.steps) s.photo,
        }) {
          if (p != null) await photos.delete(p);
        }
        return;
      }
      setState(() => _recipe = r);
    } on RecipeFileError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = "Couldn't open the file ($e).");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_recipe case final r?) {
      return RecipeEditorScreen(
        draft: r.draft,
        sideNames: r.sideNames,
        notice: receivedNotice(r),
      );
    }
    final theme = Theme.of(context);
    final error = _error;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: const Text('Recipe file'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: error == null
                ? [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 24),
                    Text(
                      'Opening the recipe…',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ]
                : [
                    Icon(
                      Icons.description_outlined,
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
                    FilledButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('OK'),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}

/// The editor's card over a received recipe: where it's from, and the
/// tags and sides it named that this phone doesn't have.
String receivedNotice(ReceivedRecipe r) {
  String named(String one, String many, List<String> names) =>
      '${names.length == 1 ? one : many} ${names.join(', ')}';
  final missing = [
    if (r.missingTags.isNotEmpty) named('the tag', 'the tags', r.missingTags),
    if (r.missingSides.isNotEmpty)
      named('the side', 'the sides', r.missingSides),
  ];
  return [
    'Sent from Meal Planner. Check it over, then Save.',
    if (missing.isNotEmpty)
      "Not added, as you don't have them: ${missing.join('; ')}.",
  ].join(' ');
}
