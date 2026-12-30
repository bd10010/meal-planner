import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/planner/plan_enums.dart';
import '../../domain/planner/planner.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import 'formula_format.dart';
import 'formula_part_sheet.dart';
import 'formulas_screen.dart' show deleteFormula;

/// A meal formula, new or to change (D-415): its dishes, the meals it's
/// for, and a name it can do without. [formulaId] null: a new one, for
/// [meal] when it was started from a meal's settings.
class FormulaEditorScreen extends ConsumerStatefulWidget {
  const FormulaEditorScreen({super.key, this.formulaId, this.meal});

  final String? formulaId;
  final MealSlot? meal;

  @override
  ConsumerState<FormulaEditorScreen> createState() =>
      _FormulaEditorScreenState();
}

class _FormulaEditorScreenState extends ConsumerState<FormulaEditorScreen> {
  final _name = TextEditingController();

  /// As opened; null while it loads.
  MealFormula? _original;
  Set<MealSlot> _meals = {};
  List<FormulaPart> _parts = [];
  bool _saving = false;

  /// A formula deleted meanwhile, or a link to none.
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    if (widget.formulaId case final id?) {
      ref.read(formulaRepositoryProvider).byId(id).then((f) {
        if (!mounted) return;
        setState(() {
          _missing = f == null;
          if (f != null) _open(f);
        });
      });
    } else {
      _open(MealFormula(id: '', name: '', meals: {?widget.meal}));
    }
  }

  void _open(MealFormula f) {
    _original = f;
    _name.text = f.name;
    _meals = {...f.meals};
    _parts = [...f.parts];
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _changed {
    final o = _original;
    return o != null &&
        (_name.text.trim() != o.name ||
            !setEquals(_meals, o.meals) ||
            '$_parts' != '${o.parts}');
  }

  String _defaultName(FormulaChoices c) => formulaNameFrom([
    for (final p in _parts) partChoices(p, c).firstOrNull ?? 'Dish',
  ]);

  /// Adds a part, or changes the one at [index]; one left with nothing
  /// picked goes.
  Future<void> _editPart([int? index]) async {
    final edited = await editFormulaPart(
      context,
      part: index == null ? const FormulaPart() : _parts[index],
      isMain: (index ?? _parts.length) == 0,
    );
    if (!mounted) return;
    setState(() {
      if (index != null) {
        if (edited.isEmpty) {
          _parts.removeAt(index);
        } else {
          _parts[index] = edited;
        }
      } else if (!edited.isEmpty) {
        _parts.add(edited);
      }
    });
  }

  Future<void> _save(FormulaChoices choices) async {
    if (_parts.isEmpty) {
      showSnack(context, 'Add a dish first');
      return;
    }
    if (_meals.isEmpty) {
      showSnack(context, 'Pick a meal it’s for');
      return;
    }
    unfocus();
    setState(() => _saving = true);
    final typed = _name.text.trim();
    await ref
        .read(formulaRepositoryProvider)
        .save(
          MealFormula(
            id: _original!.id,
            name: typed.isEmpty ? _defaultName(choices) : typed,
            meals: _meals,
            parts: _parts,
          ),
        );
    if (mounted) context.pop();
  }

  Future<void> _onBack() async {
    if (_changed) {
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
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final f = _original!;
    final router = GoRouter.of(context);
    await deleteFormula(context, ref, f);
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final choices =
        ref.watch(formulaChoicesProvider).value ?? const FormulaChoices();
    final ready = _original != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const CloseButton(),
          // Smaller rather than cut off at large text (L-405).
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.formulaId == null ? 'New meal formula' : 'Meal formula',
            ),
          ),
          actions: [
            if (widget.formulaId != null && ready)
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: _saving ? null : _delete,
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: !ready || _saving ? null : () => _save(choices),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: _missing
            ? const Center(child: Text('This meal formula was deleted.'))
            : !ready
            ? const SizedBox.shrink()
            : SafeArea(top: false, child: _form(context, choices)),
      ),
    );
  }

  Widget _form(BuildContext context, FormulaChoices choices) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const SectionHeading(
          'Dishes',
          first: true,
          info:
              'A plan picks something for each line, and never the same dish '
              'twice in a meal. The first line is the main dish.\n'
              'For a sandwich lunch: Any Sandwich, then 3 of Any side.',
        ),
        for (final (i, p) in _parts.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(partText(p, choices)),
            subtitle: choices.tooFew(p)
                ? Text(
                    tooFewText(p, choices),
                    style: TextStyle(color: colors.error),
                  )
                : i == 0
                ? const Text('Main dish')
                : null,
            trailing: IconButton(
              tooltip: 'Remove ${partText(p, choices)}',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _parts.removeAt(i)),
            ),
            onTap: () => _editPart(i),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: Text(_parts.isEmpty ? 'Main dish' : 'Add a dish'),
            onPressed: _editPart,
          ),
        ),
        const SectionHeading('Meals'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in mealsInOrder)
              FilterChip(
                label: Text(s.label),
                selected: _meals.contains(s),
                onSelected: (on) => setState(
                  () => _meals = on ? {..._meals, s} : ({..._meals}..remove(s)),
                ),
              ),
          ],
        ),
        const SectionHeading('Name (optional)'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: _parts.isEmpty ? 'Sandwich lunch' : _defaultName(choices),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
