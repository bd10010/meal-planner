import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/router.dart';
import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/nutrition/display.dart';
import '../../domain/nutrition/estimate.dart';
import '../../domain/nutrition/serving_nutrition.dart';
import '../../domain/recipes/ingredient_text.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../../domain/planner/planner.dart';
import '../../domain/recipes/recipe_names.dart';
import '../../domain/recipes/versions.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../common/tag_picker.dart';
import '../ingredients/ingredient_list.dart';
import '../plan/plan_pickers.dart';
import '../recipe/recipe_parts.dart';
import '../recipe/sides_parts.dart';
import 'editor_parts.dart';

/// Creates a recipe ([recipeId] null) or edits one. Saving goes through
/// `RecipeRepository.saveRecipe`, which replaces all the recipe's parts
/// (D-018). Back with unsaved changes asks first.
class RecipeEditorScreen extends ConsumerStatefulWidget {
  const RecipeEditorScreen({
    super.key,
    this.recipeId,
    this.draft,
    this.notice,
    this.versionOf,
    this.copy = false,
    this.sideNames,
  });

  final String? recipeId;

  /// A new recipe that comes filled in (imported from a link, 1b). It
  /// counts as unsaved: back asks before dropping it, and dropping it
  /// deletes its downloaded photo.
  final RecipeDraft? draft;

  /// Shown in a card at the top, e.g. where an import came from.
  final String? notice;

  /// A new recipe saved as another version of this recipe's dish (the
  /// recipe page's "Add version", D-230).
  final String? versionOf;

  /// Starts as a copy of [versionOf], to change (D-387).
  final bool copy;

  /// The names of [draft]'s "Goes with" lines (a recipe sent from another
  /// phone, D-275).
  final Map<SideDraft, String>? sideNames;

  @override
  ConsumerState<RecipeEditorScreen> createState() => _RecipeEditorState();
}

class _RecipeEditorState extends ConsumerState<RecipeEditorScreen> {
  /// The recipe as loaded (a blank one when new); null while loading.
  RecipeDraft? _original;
  bool _missing = false;

  /// [_snapshot] as last loaded or saved, to spot unsaved changes.
  String _savedSnapshot = '';

  final _title = TextEditingController();
  final _description = TextEditingController();
  final _prep = TextEditingController();
  final _cook = TextEditingController();
  final _total = TextEditingController();
  final _ingredients = TextEditingController();
  final _advanceNotes = TextEditingController();
  final _fridgeDays = TextEditingController();
  final _freezerDays = TextEditingController();
  final _freezeHow = TextEditingController();
  final _reheatHow = TextEditingController();
  final _cost = TextEditingController();
  final _kcal = TextEditingController();
  final _protein = TextEditingController();
  final _fat = TextEditingController();
  final _carbs = TextEditingController();
  final _tools = TextEditingController();
  final _notes = TextEditingController();
  final _sourceUrl = TextEditingController();
  late final _controllers = [
    _title,
    _description,
    _prep,
    _cook,
    _total,
    _ingredients,
    _advanceNotes,
    _fridgeDays,
    _freezerDays,
    _freezeHow,
    _reheatHow,
    _cost,
    _kcal,
    _protein,
    _fat,
    _carbs,
    _tools,
    _notes,
    _sourceUrl,
  ];

  late final _nutritionBoxes = [_kcal, _protein, _fat, _carbs];

  /// The nutrition boxes' text as filled in: unchanged, the recipe keeps
  /// its numbers exactly as they were, and where they came from (D-085).
  String _loadedNutrition = '';

  String? _cover;
  int _servings = 4;
  Effort? _effort;
  int? _leadMinutes;
  bool _autoPlan = true;
  final Set<String> _tagIds = {};

  /// "Goes with" (D-115), set here as well as on the page (D-190): the
  /// number of sides, "Only these sides", the sides shown (with their
  /// names) and those pointing at a deleted recipe or tag, kept unseen.
  int _sideCount = 0;
  bool _onlyListedSides = false;
  final List<SideDraft> _sides = [];
  final Map<SideDraft, String> _sideNames = {};
  List<SideDraft> _hiddenSides = const [];
  final List<StepEdit> _steps = [];
  final List<VariantEdit> _variants = [];

  /// Every step and variant ever made here, to dispose their controllers.
  final List<StepEdit> _allSteps = [];
  final List<VariantEdit> _allVariants = [];

  /// Photos copied in during this edit. Deleted again if not saved.
  final Set<String> _newPhotos = {};

  /// Ingredient lines keep their ids when their text is unchanged.
  Map<String, String> _keepIds = const {};

  String? _titleError;

  /// A new recipe is saved as a version of this recipe's dish (D-230):
  /// from "Add version", "Add as version D" or Save's arrow, "Save as a
  /// version of…" (D-440).
  String? _versionOf;
  String _versionOfTitle = '';
  String _versionLetter = '';

  /// A recipe whose name says it's the same dish: "Add as version D, or
  /// keep separate?" (D-230). Null when there's none.
  SameDish? _sameDish;

  /// Who can see the recipe this is a copy of (D-387): the copy starts the
  /// same, so a copy of an Only me recipe isn't shown to everyone.
  RecipeVisibility? _copiedVisibility;

  /// The recipe the owner chose to keep this one apart from.
  String? _keptApartFrom;
  Timer? _nameTimer;

  /// To scroll back up to the name box when its name can't be used. (A
  /// key on the box wouldn't do: far down the page, the list has dropped
  /// it.)
  final _scroll = ScrollController();
  bool _saving = false;

  /// The step to move the keyboard focus to, and a number that changes
  /// with each request (see `StepTile.focusRequest`).
  String? _focusStepId;
  int _focusRequest = 0;

  @override
  void initState() {
    super.initState();
    final id = widget.recipeId;
    final versionOf = widget.versionOf;
    if (id == null && versionOf != null && widget.copy) {
      _loadCopy(versionOf);
    } else if (id == null) {
      final draft = widget.draft;
      _fill(draft ?? const RecipeDraft(title: ''), sideNames: widget.sideNames);
      if (widget.versionOf case final of?) _setVersionOf(of);
      if (_prefilled) {
        _savedSnapshot = '';
        // An import's photo, or a sent recipe's (D-275): gone again if
        // it's not saved.
        _newPhotos.addAll({
          ?draft!.coverPhoto,
          for (final s in draft.steps) ?s.photo,
        });
        _checkName();
      }
    } else {
      ref.read(recipeRepositoryProvider).loadRecipe(id).then((d) {
        if (!mounted) return;
        setState(() {
          if (d == null) {
            _missing = true;
          } else {
            _fill(
              d.toDraft(),
              sideNames: {for (final s in d.goesWith) s.draft: s.name},
            );
          }
        });
      });
    }
  }

  /// A copy of the recipe [of], to save as its dish's next version
  /// (D-387). Its photos are files of its own, gone again if it's not
  /// saved.
  Future<void> _loadCopy(String of) async {
    final d = await ref.read(recipeRepositoryProvider).loadRecipe(of);
    if (!mounted) return;
    if (d == null) {
      setState(() => _missing = true);
      return;
    }
    final draft = d.toDraft().asCopy(
      newId: newId,
      copyPhoto: ref.read(photoStoreProvider).copy,
    );
    _newPhotos.addAll({
      ?draft.coverPhoto,
      for (final s in draft.steps) ?s.photo,
    });
    _copiedVisibility = d.recipe.visibility;
    setState(
      () => _fill(
        draft,
        sideNames: {for (final s in d.goesWith) s.draft: s.name},
      ),
    );
    await _setVersionOf(of);
  }

  /// A new recipe that arrived with content (an import), as opposed to a
  /// blank one, or one that only keeps a link ("Type it in instead").
  bool get _prefilled {
    final d = widget.draft;
    return d != null &&
        (d.title.isNotEmpty ||
            d.ingredients.isNotEmpty ||
            d.steps.isNotEmpty ||
            d.coverPhoto != null ||
            (d.notes?.isNotEmpty ?? false));
  }

  @override
  void dispose() {
    _nameTimer?.cancel();
    _scroll.dispose();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final s in _allSteps) {
      s.dispose();
    }
    for (final v in _allVariants) {
      v.dispose();
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Draft ⇄ form

  /// [sideNames]: the live sides' names, for a recipe loaded from the
  /// library; the others on its list are kept but not shown.
  void _fill(RecipeDraft d, {Map<SideDraft, String>? sideNames}) {
    String text(int? n) => n?.toString() ?? '';
    _title.text = d.title;
    _description.text = d.description ?? '';
    _prep.text = text(d.prepMinutes);
    _cook.text = text(d.cookMinutes);
    _total.text = text(d.totalMinutes);
    _ingredients.text = ingredientTextFromDrafts(d.ingredients);
    _advanceNotes.text = d.advancePrepNotes ?? '';
    _fridgeDays.text = text(d.fridgeDays);
    _freezerDays.text = text(d.freezerDays);
    _freezeHow.text = d.freezeInstructions ?? '';
    _reheatHow.text = d.reheatInstructions ?? '';
    _cost.text = d.costPerServingCents == null
        ? ''
        : (d.costPerServingCents! / 100).toStringAsFixed(2);
    String whole(double? v) => v?.round().toString() ?? '';
    _kcal.text = whole(d.nutrition.kcal);
    _protein.text = whole(d.nutrition.protein);
    _fat.text = whole(d.nutrition.fat);
    _carbs.text = whole(d.nutrition.carbs);
    _loadedNutrition = _nutritionText();
    _tools.text = d.tools.join(', ');
    _notes.text = d.notes ?? '';
    _sourceUrl.text = d.sourceUrl ?? '';
    _cover = d.coverPhoto;
    _servings = d.servings;
    _effort = d.effort;
    _leadMinutes = d.leadTimeMinutes;
    _autoPlan = d.autoPlan;
    _tagIds
      ..clear()
      ..addAll(d.tagIds);
    _sideCount = d.sideCount;
    _onlyListedSides = d.onlyListedSides;
    _sideNames
      ..clear()
      ..addAll(sideNames ?? const {});
    _sides
      ..clear()
      ..addAll([
        for (final s in d.goesWith)
          if (sideNames == null || sideNames.containsKey(s)) s,
      ]);
    _hiddenSides = [
      for (final s in d.goesWith)
        if (!_sides.contains(s)) s,
    ];
    _steps.clear();
    for (final s in d.steps) {
      _steps.add(
        _track(
          StepEdit(
            id: s.id,
            text: s.text,
            groupName: s.groupName,
            photo: s.photo,
            timerSeconds: s.timerSeconds,
            variantId: s.variantId,
          ),
        ),
      );
    }
    // Something to type into straight away.
    if (_steps.isEmpty) _steps.add(_track(StepEdit()));
    _variants.clear();
    for (final v in d.variants) {
      final edit = VariantEdit(
        id: v.id,
        name: v.name,
        methodTagId: v.methodTagId,
        prep: v.prepMinutes,
        cook: v.cookMinutes,
        total: v.totalMinutes,
      );
      _allVariants.add(edit);
      _variants.add(edit);
    }
    _keepIds = {for (final i in d.ingredients) i.rawText: i.id};
    _original = d;
    _savedSnapshot = _snapshot();
  }

  StepEdit _track(StepEdit s) {
    _allSteps.add(s);
    return s;
  }

  /// Everything the form holds, as one string: unsaved changes = it differs
  /// from [_savedSnapshot].
  String _snapshot() => jsonEncode([
    for (final c in _controllers) c.text,
    _cover,
    _servings,
    _effort?.name,
    _leadMinutes,
    _autoPlan,
    _tagIds.toList()..sort(),
    _sideCount,
    _onlyListedSides,
    [for (final s in _sides) s.recipeId ?? 't:${s.tagId}'],
    for (final s in _steps)
      [s.id, s.text.text, s.photo, s.timerSeconds, s.variantId],
    for (final v in _variants)
      [
        v.id,
        v.name.text,
        v.methodTagId,
        v.prep.text,
        v.cook.text,
        v.total.text,
      ],
  ]);

  static int? _int(TextEditingController c) => int.tryParse(c.text.trim());

  String _nutritionText() =>
      _nutritionBoxes.map((c) => c.text.trim()).join('|');

  /// The recipe's own nutrition: as it was while the boxes are unchanged
  /// (the site's exact numbers stay the site's); otherwise what's typed,
  /// as the owner's. All empty = the estimate (D-085).
  (ServingNutrition, NutritionSource?) _nutrition() {
    final o = _original!;
    if (_nutritionText() == _loadedNutrition) {
      return (o.nutrition, o.nutritionSource);
    }
    double? n(TextEditingController c) => double.tryParse(c.text.trim());
    final typed = ServingNutrition(
      kcal: n(_kcal),
      protein: n(_protein),
      fat: n(_fat),
      carbs: n(_carbs),
    );
    return (typed, typed.isEmpty ? null : NutritionSource.manual);
  }

  /// The estimate from the ingredients as typed so far, for the grey hints
  /// in the empty boxes.
  RecipeEstimate _liveEstimate() => estimateRecipe(
    ingredientDraftsFromText(_ingredients.text, newId: () => ''),
    _servings,
  );

  static int? _cents(String text) {
    final value = double.tryParse(
      text.trim().replaceAll(',', '.').replaceAll(RegExp(r'[^\d.]'), ''),
    );
    return value == null ? null : (value * 100).round();
  }

  RecipeDraft _draft() {
    final o = _original!;
    final (nutrition, nutritionSource) = _nutrition();
    return RecipeDraft(
      id: o.id,
      title: _title.text.trim(),
      description: _description.text,
      coverPhoto: _cover,
      servings: _servings,
      prepMinutes: _int(_prep),
      cookMinutes: _int(_cook),
      totalMinutes: _int(_total),
      effort: _effort,
      leadTimeMinutes: _leadMinutes,
      advancePrepNotes: _advanceNotes.text,
      fridgeDays: _int(_fridgeDays),
      freezerDays: _int(_freezerDays),
      freezeInstructions: _freezeHow.text,
      reheatInstructions: _reheatHow.text,
      costPerServingCents: _cents(_cost.text),
      nutrition: nutrition,
      nutritionSource: nutritionSource,
      autoPlan: _autoPlan,
      sourceType: o.sourceType,
      sourceUrl: _sourceUrl.text,
      notes: _notes.text,
      tagIds: {..._tagIds},
      variants: [
        for (final v in _variants)
          if (v.name.text.trim().isNotEmpty)
            VariantDraft(
              id: v.id,
              name: v.name.text.trim(),
              methodTagId: v.methodTagId,
              prepMinutes: _int(v.prep),
              cookMinutes: _int(v.cook),
              totalMinutes: _int(v.total),
            ),
      ],
      steps: [
        for (final s in _steps)
          if (s.text.text.trim().isNotEmpty)
            StepDraft(
              id: s.id,
              text: s.text.text.trim(),
              groupName: s.groupName,
              photo: s.photo,
              timerSeconds: s.timerSeconds,
              variantId: s.variantId,
            ),
      ],
      ingredients: ingredientDraftsFromText(
        _ingredients.text,
        newId: newId,
        keepIds: _keepIds,
      ),
      tools: [
        for (final t in _tools.text.split(RegExp(r'[,\n]')))
          if (t.trim().isNotEmpty) t.trim(),
      ],
      // Also on the recipe page (D-115); deleted sides stay listed (Undo).
      sideCount: _sideCount,
      onlyListedSides: _onlyListedSides && _sides.isNotEmpty,
      goesWith: [..._sides, ..._hiddenSides],
    );
  }

  // ---------------------------------------------------------------------------
  // Save and leave

  /// An import may already be in the library: say so before the owner
  /// checks the rest (D-027). A new recipe that names a dish the owner
  /// has offers to be its next version (D-230); the name is only an error
  /// once they keep it apart.
  Future<void> _checkName() async {
    final repo = ref.read(recipeRepositoryProvider);
    final title = _title.text;
    final same = _versionOf == null && widget.recipeId == null
        ? await repo.sameDishAs(title)
        : null;
    final taken = await repo.sameNameAs(title, versionOf: _versionOf);
    if (!mounted || _title.text != title) return;
    setState(() {
      _sameDish = same?.id == _keptApartFrom ? null : same;
      if (taken != null && _sameDish == null) _titleError = _nameTaken;
    });
  }

  /// [_checkName] once typing stops, for a new recipe.
  void _nameChanged() {
    if (widget.recipeId != null) return;
    _nameTimer?.cancel();
    _nameTimer = Timer(const Duration(milliseconds: 400), _checkName);
  }

  /// The new recipe becomes the next version of [id]'s dish (D-230). A
  /// blank name takes the dish's.
  Future<void> _setVersionOf(String id) async {
    final repo = ref.read(recipeRepositoryProvider);
    final d = await repo.loadRecipe(id);
    final versions = await repo.versionsOf(id);
    if (!mounted || d == null) return;
    setState(() {
      _versionOf = id;
      _versionOfTitle = d.recipe.title;
      _versionLetter = versionLetter(versions.isEmpty ? 1 : versions.length);
      _sameDish = null;
      if (_titleError == _nameTaken) _titleError = null;
      if (_title.text.trim().isEmpty) {
        _title.text = d.recipe.title;
        if (!_prefilled) _savedSnapshot = _snapshot();
      }
    });
  }

  /// Save's arrow → "Save as a version of…" (D-440): picks the dish, then
  /// saves. With nothing filled in yet there's nothing to save: the recipe
  /// only becomes a version, and the editor stays open.
  Future<void> _saveAsVersionOf() async {
    final blank = !_prefilled && !widget.copy && _snapshot() == _savedSnapshot;
    final card = await pickRecipe(context, title: 'A version of…');
    if (card == null || !mounted) return;
    await _setVersionOf(card.id);
    if (!blank && mounted && _versionOf == card.id) await _save();
  }

  /// For a new recipe, under its name: which dish it's a version of, or the
  /// offer to make it one (D-230).
  List<Widget> _versionParts(ThemeData theme) {
    final on = theme.colorScheme.onSecondaryContainer;
    Widget card(Widget child) => Card(
      margin: const EdgeInsets.only(top: 8),
      color: theme.colorScheme.secondaryContainer,
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
    if (_versionOf != null) {
      return [
        card(
          Row(
            children: [
              Icon(Icons.layers_outlined, color: on),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Version $_versionLetter of $_versionOfTitle',
                  style: TextStyle(color: on),
                ),
              ),
              IconButton(
                tooltip: 'Not a version',
                icon: Icon(Icons.close, color: on),
                onPressed: () {
                  setState(() => _versionOf = null);
                  _checkName();
                },
              ),
            ],
          ),
        ),
      ];
    }
    if (_sameDish case final same?) {
      return [
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You already have ${same.title}. Add this as its version '
                '${same.nextLetter}?',
                style: TextStyle(color: on),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton(
                    onPressed: () => _setVersionOf(same.id),
                    child: Text('Add as version ${same.nextLetter}'),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _keptApartFrom = same.id;
                        _sameDish = null;
                      });
                      if (same.exactName) _showTitleError(_nameTaken);
                    },
                    child: const Text('Keep separate'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ];
    }
    return const [];
  }

  static const _nameTaken = 'You already have a recipe with this name';

  /// Shows [message] under the name, scrolled into view: Save is often
  /// tapped far down the page. The name is at the top.
  void _showTitleError(String message) {
    setState(() => _titleError = message);
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _save() async {
    if (_saving || _original == null) return;
    if (_title.text.trim().isEmpty) {
      _showTitleError('Give the recipe a name');
      return;
    }
    unfocus();
    setState(() => _saving = true);
    final draft = _draft();
    final repo = ref.read(recipeRepositoryProvider);
    final photos = ref.read(photoStoreProvider);
    final String id;
    try {
      id = await repo.saveRecipe(
        draft,
        versionOf: _versionOf,
        visibility: _copiedVisibility ?? RecipeVisibility.public,
      );
    } on DuplicateRecipeName {
      if (mounted) {
        setState(() => _saving = false);
        _showTitleError(_nameTaken);
        // Kept apart, or not seen yet: the offer shows again (D-230).
        _keptApartFrom = null;
        await _checkName();
      }
      return;
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, "Couldn't save: $e");
      }
      return;
    }
    // Photos replaced or removed in this edit aren't needed any more.
    final used = {draft.coverPhoto, for (final s in draft.steps) s.photo};
    final before = {
      _original!.coverPhoto,
      for (final s in _original!.steps) s.photo,
    };
    for (final p in {...before, ..._newPhotos}.difference(used)) {
      if (p != null) await photos.delete(p);
    }
    _newPhotos.clear();
    _savedSnapshot = _snapshot();
    if (!mounted) return;
    if (widget.versionOf case final from? when from == _versionOf) {
      // From a recipe page's "Add a version": back to that page, which
      // switches to the new version (D-230), rather than a page on top.
      ref.read(addedVersionProvider.notifier).added(from, id);
      context.pop();
    } else if (_original!.id == null) {
      context.pushReplacement(Paths.recipe(id));
    } else {
      context.pop();
    }
  }

  Future<void> _onBack() async {
    if (_original != null && _snapshot() != _savedSnapshot) {
      unfocus();
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard changes?'),
          content: const Text("What you changed here won't be saved."),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (discard != true) return;
    }
    final photos = ref.read(photoStoreProvider);
    for (final p in _newPhotos) {
      photos.delete(p);
    }
    _newPhotos.clear();
    if (mounted) context.pop();
  }

  // ---------------------------------------------------------------------------
  // Photos

  /// Asks camera / gallery / remove, then copies a picked photo into the
  /// app. Returns the new path, or [_removePhoto] for "remove", or null.
  Future<String?> _choosePhoto({required bool hasPhoto}) async {
    final choice = await showAppSheet<PhotoChoice>(
      context,
      builder: (ctx) => PhotoChoiceSheet(hasPhoto: hasPhoto),
    );
    if (choice == null) return null;
    if (choice == PhotoChoice.remove) return _removePhoto;
    try {
      final picked = await ImagePicker().pickImage(
        source: choice == PhotoChoice.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return null;
      final path = await ref.read(photoStoreProvider).import(picked.path);
      _newPhotos.add(path);
      return path;
    } catch (e) {
      if (mounted) showSnack(context, "Couldn't get the photo");
      return null;
    }
  }

  static const _removePhoto = '';

  Future<void> _editCover() async {
    final result = await _choosePhoto(hasPhoto: _cover != null);
    if (result == null) return;
    setState(() => _cover = result == _removePhoto ? null : result);
  }

  // ---------------------------------------------------------------------------
  // Steps

  void _addStep({String text = '', bool focus = true}) {
    final s = _track(StepEdit(text: text));
    setState(() {
      _steps.add(s);
      if (focus) _focusStep(s);
    });
  }

  /// Moves the keyboard focus to [s] on the next build. Call in setState.
  void _focusStep(StepEdit s) {
    _focusStepId = s.id;
    _focusRequest++;
  }

  /// The keyboard's "next" in a step: on to the next step, or a new one
  /// after the last.
  void _stepDone(int index) {
    if (index < _steps.length - 1) {
      setState(() => _focusStep(_steps[index + 1]));
    } else if (_steps[index].text.text.trim().isNotEmpty) {
      _addStep();
    } else {
      unfocus();
    }
  }

  void _deleteStep(StepEdit s) {
    final index = _steps.indexOf(s);
    setState(() => _steps.remove(s));
    showSnack(
      context,
      'Step deleted',
      actionLabel: 'Undo',
      onAction: () {
        if (mounted) {
          setState(() => _steps.insert(index.clamp(0, _steps.length), s));
        }
      },
    );
  }

  Future<void> _stepMenu(StepEdit s) async {
    final variantName = _variantName(s.variantId);
    final action = await showAppSheet<StepAction>(
      context,
      builder: (ctx) => StepMenuSheet(
        hasPhoto: s.photo != null,
        hasTimer: s.timerSeconds != null,
        canPickVariant: _variants.isNotEmpty,
        variantName: variantName,
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case StepAction.photo:
        final result = await _choosePhoto(hasPhoto: s.photo != null);
        if (result != null) {
          setState(() => s.photo = result == _removePhoto ? null : result);
        }
      case StepAction.timer:
        await _editTimer(s);
      case StepAction.variant:
        await _pickStepVariant(s);
      case StepAction.delete:
        _deleteStep(s);
    }
  }

  Future<void> _editTimer(StepEdit s) async {
    final current = s.timerSeconds;
    final text = await askText(
      context,
      title: 'Timer for this step',
      hint: 'Minutes',
      initial: current == null ? '' : '${(current / 60).round()}',
      action: 'Set',
      keyboardType: TextInputType.number,
      suffix: 'min',
    );
    if (text == null) return;
    final minutes = int.tryParse(text);
    setState(
      () => s.timerSeconds = (minutes == null || minutes <= 0)
          ? null
          : minutes * 60,
    );
  }

  Future<void> _pickStepVariant(StepEdit s) async {
    final picked = await showAppSheet<String>(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              s.variantId == null ? Icons.check : null,
              color: Theme.of(ctx).colorScheme.primary,
            ),
            title: const Text('Every cooking method'),
            onTap: () => Navigator.pop(ctx, ''),
          ),
          for (final v in _variants)
            ListTile(
              leading: Icon(
                s.variantId == v.id ? Icons.check : null,
                color: Theme.of(ctx).colorScheme.primary,
              ),
              title: Text(
                v.name.text.trim().isEmpty ? 'Unnamed' : '${v.name.text} only',
              ),
              onTap: () => Navigator.pop(ctx, v.id),
            ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() => s.variantId = picked.isEmpty ? null : picked);
  }

  String? _variantName(String? id) {
    if (id == null) return null;
    final v = _variants.where((v) => v.id == id).firstOrNull;
    return v?.name.text.trim();
  }

  Future<void> _pasteSteps() async {
    unfocus();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => PasteStepsDialog(initial: clip?.text ?? ''),
    );
    if (text == null) return;
    final lines = stepTextsFromPaste(text);
    if (lines.isEmpty) return;
    setState(() {
      // Fill the empty step a new recipe starts with, rather than leaving
      // it above the pasted ones.
      _steps.removeWhere((s) => s.text.text.trim().isEmpty && s.photo == null);
      for (final line in lines) {
        _steps.add(_track(StepEdit(text: line)));
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Variants

  Future<void> _addVariant() async {
    final methods = [
      for (final t in ref.read(tagsProvider).value ?? const <Tag>[])
        if (t.kind == TagKind.method) t,
    ];
    final picked = await showAppSheet<Object>(
      context,
      scrollControlled: true,
      builder: (ctx) => SheetScaffold(
        title: 'Cooking method',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in methods)
              ActionChip(
                label: Text(t.name),
                onPressed: () => Navigator.pop(ctx, t),
              ),
            ActionChip(
              avatar: const Icon(Icons.edit),
              label: const Text('Other…'),
              onPressed: () => Navigator.pop(ctx, 'other'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    final VariantEdit edit;
    if (picked is Tag) {
      edit = VariantEdit(name: picked.name, methodTagId: picked.id);
      // So the library's Method filter finds the recipe this way too.
      _tagIds.add(picked.id);
    } else {
      final name = await askText(
        context,
        title: 'Cooking method',
        hint: 'e.g. Campfire',
      );
      if (name == null) return;
      edit = VariantEdit(name: name);
    }
    _allVariants.add(edit);
    setState(() => _variants.add(edit));
  }

  void _deleteVariant(VariantEdit v) {
    setState(() {
      _variants.remove(v);
      for (final s in _steps) {
        if (s.variantId == v.id) s.variantId = null;
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Build

  @override
  Widget build(BuildContext context) {
    final original = _original;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const CloseButton(),
          title: Text(widget.recipeId == null ? 'New recipe' : 'Edit recipe'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SaveButton(
                onSave: original == null || _saving ? null : _save,
                // Only a new recipe that isn't a version yet (D-440).
                onSaveAsVersion: widget.recipeId == null && _versionOf == null
                    ? _saveAsVersionOf
                    : null,
              ),
            ),
          ],
        ),
        body: _missing
            ? const Center(child: Text('This recipe was deleted.'))
            : original == null
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    sliver: SliverList.list(
                      children: [
                        ..._basics(theme),
                        const SectionHeader('Ingredients'),
                        IngredientRows(
                          controller: _ingredients,
                          typed: IngredientsField(controller: _ingredients),
                        ),
                        const SectionHeader('Steps'),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    sliver: SliverReorderableList(
                      itemCount: _steps.length,
                      onReorder: (from, to) => setState(() {
                        final s = _steps.removeAt(from);
                        _steps.insert(to > from ? to - 1 : to, s);
                      }),
                      proxyDecorator: (child, _, _) => Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(12),
                        child: child,
                      ),
                      itemBuilder: (context, i) {
                        final s = _steps[i];
                        final focus = s.id == _focusStepId;
                        if (focus) {
                          // Once only: not again when the tile is rebuilt
                          // after scrolling away and back.
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _focusStepId = null,
                          );
                        }
                        return StepTile(
                          key: ValueKey(s.id),
                          index: i,
                          step: s,
                          variantName: _variantName(s.variantId),
                          focusRequest: focus ? _focusRequest : null,
                          onDone: () => _stepDone(i),
                          onMenu: () => _stepMenu(s),
                          onEditTimer: () => _editTimer(s),
                          onRemoveTimer: () =>
                              setState(() => s.timerSeconds = null),
                          onEditPhoto: () => _stepMenu(s),
                          onPickVariant: () => _pickStepVariant(s),
                          onClearVariant: () =>
                              setState(() => s.variantId = null),
                        );
                      },
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      MediaQuery.paddingOf(context).bottom + 32,
                    ),
                    sliver: SliverList.list(
                      children: [
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _addStep,
                              icon: const Icon(Icons.add),
                              label: const Text('Add step'),
                            ),
                            TextButton.icon(
                              onPressed: _pasteSteps,
                              icon: const Icon(Icons.content_paste),
                              label: const Text('Paste steps'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ..._moreSections(original),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Photo and name, servings, effort, times, tags.
  List<Widget> _basics(ThemeData theme) {
    final tags = ref.watch(tagsProvider).value ?? const <Tag>[];
    return [
      if (widget.notice case final notice?)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    notice,
                    style: TextStyle(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CoverPhotoBox(path: _cover, title: _title.text, onTap: _editCover),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _title,
              // Not for an import: the keyboard would hide what to check.
              autofocus: widget.recipeId == null && !_prefilled,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.titleLarge,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
                _nameChanged();
              },
              decoration: InputDecoration(
                labelText: 'Recipe name',
                errorText: _titleError,
              ),
            ),
          ),
        ],
      ),
      if (widget.recipeId == null) ..._versionParts(theme),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: Text('Servings', style: theme.textTheme.titleSmall)),
          ServingsStepper(
            servings: _servings,
            onChanged: (n) => setState(() => _servings = n),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(child: Text('Effort', style: theme.textTheme.titleSmall)),
          for (final e in Effort.values) ...[
            const SizedBox(width: 6),
            ChoiceChip(
              label: Text(e.label),
              selected: _effort == e,
              onSelected: (on) => setState(() => _effort = on ? e : null),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: NumberField(controller: _prep, label: 'Prep'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: NumberField(controller: _cook, label: 'Cook'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: NumberField(
              controller: _total,
              label: 'Total',
              hint: 'auto',
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      for (final kind in const [
        TagKind.mealType,
        TagKind.cuisine,
        TagKind.method,
        TagKind.course,
        TagKind.diet,
        TagKind.custom,
      ])
        _tagSection(kind, tags),
      const Padding(padding: EdgeInsets.only(top: 8), child: TagHint()),
    ];
  }

  /// A kind's tags as chips. Kinds with few tags show them all; long ones
  /// (35 cuisines) show only the chosen ones plus "More…", which opens the
  /// full list in a sheet.
  Widget _tagSection(TagKind kind, List<Tag> all) {
    final tags = [
      for (final t in all)
        if (t.kind == kind) t,
    ];
    final inline = tags.length <= 8;
    final shown = inline
        ? tags
        : [
            for (final t in tags)
              if (_tagIds.contains(t.id)) t,
          ];
    void toggle(Tag t) => setState(() {
      if (!_tagIds.remove(t.id)) _tagIds.add(t.id);
    });
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind == TagKind.custom ? 'Other tags' : kind.label,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in shown)
                TagChip(
                  tag: t,
                  selected: _tagIds.contains(t.id),
                  onToggle: () => toggle(t),
                  onDeleted: () => setState(() => _tagIds.remove(t.id)),
                ),
              ActionChip(
                avatar: Icon(inline ? Icons.add : Icons.expand_more),
                label: Text(
                  inline
                      ? 'Add…'
                      : shown.isEmpty
                      ? 'Choose…'
                      : 'More…',
                ),
                onPressed: () async {
                  if (inline) {
                    final tag = await addTagInteractive(context, ref, kind);
                    if (tag != null && mounted) {
                      setState(() => _tagIds.add(tag.id));
                    }
                  } else {
                    await showTagPicker(
                      context,
                      kind: kind,
                      isSelected: (t) => _tagIds.contains(t.id),
                      onToggle: toggle,
                      canAdd: true,
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// "Pick sides": the page's sheet (D-115), changing the form; saved
  /// with the rest (D-190).
  Future<void> _pickSides() async {
    final edit = SidesEdit(
      count: _sideCount,
      onlyListed: _onlyListedSides,
      list: [..._sides],
      names: {..._sideNames},
    );
    await editSides(context, edit: edit, selfId: _original?.id);
    if (!mounted) return;
    setState(() {
      _sideCount = edit.count;
      _onlyListedSides = edit.onlyListed && edit.list.isNotEmpty;
      _sides
        ..clear()
        ..addAll(edit.list);
      _sideNames.addAll(edit.names);
    });
  }

  /// Whether the chosen course tags make it a side, sauce, dessert, drink
  /// or appetizer, which never leads a meal and so has no sides (D-035).
  bool _isSideOnly(List<Tag> tags) => isSideOnly([
    for (final t in tags)
      if (t.kind == TagKind.course && _tagIds.contains(t.id)) t.name,
  ]);

  /// "Suggested sides" (D-190): what the recipe page shows, the sides as chips
  /// that come off with their ×, and "Pick sides" for the sheet.
  Widget _goesWithSection() {
    final tags = ref.watch(tagsProvider).value ?? const <Tag>[];
    if (_isSideOnly(tags)) return const SizedBox.shrink();
    return FoldSection(
      icon: Icons.dinner_dining_outlined,
      title: 'Suggested sides',
      initiallyExpanded: _sides.isNotEmpty || _sideCount > 0,
      children: [
        MutedText(
          sidesSummary(
            count: _sideCount,
            onlyListed: _onlyListedSides,
            hasList: _sides.isNotEmpty,
          ),
        ),
        if (_sides.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in _sides)
                InputChip(
                  avatar: Icon(
                    s.tagId != null
                        ? Icons.sell_outlined
                        : Icons.restaurant_outlined,
                  ),
                  label: Text(
                    s.tagId != null
                        ? anyTagLabel(_sideNames[s] ?? '')
                        : _sideNames[s] ?? '',
                  ),
                  visualDensity: VisualDensity.compact,
                  deleteButtonTooltipMessage: 'Take off the list',
                  onDeleted: () => setState(() {
                    _sides.remove(s);
                    if (_sides.isEmpty) _onlyListedSides = false;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Pick sides'),
            onPressed: _pickSides,
          ),
        ),
      ],
    );
  }

  /// The less-used parts, folded away (open when they have something).
  List<Widget> _moreSections(RecipeDraft o) {
    final theme = Theme.of(context);
    return [
      _goesWithSection(),
      FoldSection(
        icon: Icons.alt_route,
        title: 'Cooking methods',
        info:
            'For a recipe you can make more than one way, like in the oven '
            'or an air fryer.\n'
            'Each way can have its own times, and a step can belong to just '
            'one way (its ⋮ menu).',
        initiallyExpanded: _variants.isNotEmpty,
        children: [
          for (final v in _variants)
            VariantCard(
              key: ValueKey(v.id),
              variant: v,
              onDelete: () => _deleteVariant(v),
              onChanged: () => setState(() {}),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _addVariant,
            icon: const Icon(Icons.add),
            label: const Text('Add a cooking method'),
          ),
        ],
      ),
      FoldSection(
        icon: Icons.alarm,
        title: 'Prep ahead',
        initiallyExpanded:
            o.leadTimeMinutes != null || o.advancePrepNotes != null,
        children: [
          Text(
            'Marinating, thawing, soaking: how long before the meal to '
            'start.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in {
                null,
                60,
                240,
                480,
                720,
                1440,
                2880,
                ?_leadMinutes,
              })
                ChoiceChip(
                  label: Text(
                    m == null
                        ? 'None'
                        : m == 720
                        ? 'Overnight'
                        : formatMinutes(m),
                  ),
                  selected: _leadMinutes == m,
                  onSelected: (_) => setState(() => _leadMinutes = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _advanceNotes,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What to do ahead',
              hintText: 'Marinate the chicken in the fridge',
            ),
          ),
        ],
      ),
      FoldSection(
        icon: Icons.ac_unit,
        title: 'Storage and freezing',
        initiallyExpanded:
            o.fridgeDays != null ||
            o.freezerDays != null ||
            o.freezeInstructions != null ||
            o.reheatInstructions != null,
        children: [
          Row(
            children: [
              Expanded(
                child: NumberField(
                  controller: _fridgeDays,
                  label: 'Fridge',
                  suffix: 'days',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NumberField(
                  controller: _freezerDays,
                  label: 'Freezer',
                  suffix: 'days',
                ),
              ),
            ],
          ),
          TextField(
            controller: _freezeHow,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'How to freeze'),
          ),
          TextField(
            controller: _reheatHow,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'How to reheat'),
          ),
        ],
      ),
      FoldSection(
        icon: Icons.notes,
        title: 'Description and notes',
        initiallyExpanded:
            o.description != null || o.notes != null || o.sourceUrl != null,
        children: [
          TextField(
            controller: _description,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Description',
              hintText: 'Shown under the name',
            ),
          ),
          TextField(
            controller: _notes,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes'),
          ),
          TextField(
            controller: _sourceUrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Source link'),
          ),
        ],
      ),
      FoldSection(
        icon: Icons.pie_chart_outline,
        title: 'Nutrition and cost',
        initiallyExpanded:
            !o.nutrition.isEmpty || o.costPerServingCents != null,
        children: [_nutritionFields(o)],
      ),
      FoldSection(
        icon: Icons.tune,
        title: 'Tools and planning',
        initiallyExpanded: o.tools.isNotEmpty || !o.autoPlan,
        children: [
          TextField(
            controller: _tools,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Tools',
              hintText: 'Sheet pan, blender',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use in generated plans'),
            subtitle: const Text('Off: Generate never picks it'),
            value: _autoPlan,
            onChanged: (v) => setState(() => _autoPlan = v),
          ),
        ],
      ),
    ];
  }

  /// Calories, protein, fat, carbs and cost per serving. An empty box shows
  /// the app's estimate in grey, worked out from the ingredients as they're
  /// typed (D-085).
  Widget _nutritionFields(RecipeDraft o) => ListenableBuilder(
    listenable: _ingredients,
    builder: (context, _) {
      final theme = Theme.of(context);
      final e = _liveEstimate();
      String? approx(String text) => e.isEmpty ? null : '≈ $text';
      Widget box(TextEditingController c, String label, String? hint) =>
          Expanded(
            child: NumberField(
              controller: c,
              label: label,
              suffix: c == _kcal ? 'kcal' : 'g',
              hint: hint,
              floatHint: true,
            ),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            o.nutritionSource == NutritionSource.site
                ? "Per serving, from the recipe's site. Empty boxes use the "
                      'estimate in grey.'
                : 'Per serving. Empty boxes use the estimate in grey.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              box(_kcal, 'Calories', approx(kcalNumber(e.kcal))),
              const SizedBox(width: 8),
              box(_protein, 'Protein', approx('${roundGrams(e.protein)}')),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              box(_fat, 'Fat', approx('${roundGrams(e.fat)}')),
              const SizedBox(width: 8),
              box(_carbs, 'Carbs', approx('${roundGrams(e.carbs)}')),
            ],
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _cost,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Cost per serving',
              prefixText: r'$ ',
              hintText: e.cents > 0
                  ? '≈ ${(roundCents(e.cents) / 100).toStringAsFixed(2)}'
                  : null,
              floatingLabelBehavior: e.cents > 0
                  ? FloatingLabelBehavior.always
                  : null,
            ),
          ),
        ],
      );
    },
  );
}
