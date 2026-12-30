import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/pantry/pantry.dart';
import '../common/sheets.dart';
import 'leftover_parts.dart';

/// Leftovers' "+", in `HomeShell`'s Scaffold (L-018).
class LeftoversFab extends StatelessWidget {
  const LeftoversFab({super.key});

  @override
  Widget build(BuildContext context) => FloatingActionButton(
    tooltip: 'Add leftovers',
    onPressed: () => showAppSheet<void>(
      context,
      scrollControlled: true,
      builder: (_) => const LeftoverAddSheet(),
    ),
    child: const Icon(Icons.add),
  );
}

/// Adds a dish that isn't from the plan: its name, servings and place.
class LeftoverAddSheet extends ConsumerStatefulWidget {
  const LeftoverAddSheet({super.key});

  @override
  ConsumerState<LeftoverAddSheet> createState() => _LeftoverAddSheetState();
}

class _LeftoverAddSheetState extends ConsumerState<LeftoverAddSheet> {
  // The sheet's own, so it lives as long as it does (L-023).
  final _name = TextEditingController();
  var _servings = 1.0;
  var _place = PantryPlace.fridge;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add() {
    if (_name.text.trim().isEmpty) return;
    ref
        .read(leftoverRepositoryProvider)
        .add(_name.text, servings: _servings, place: _place);
    unfocus(); // L-010
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SheetScaffold(
    title: 'Add leftovers',
    avoidKeyboard: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'Pizza, soup, rice…'),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 8),
        ServingsCounter(
          label: 'Servings',
          value: _servings,
          min: 1,
          onChanged: (n) => setState(() => _servings = n),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final p in const [PantryPlace.fridge, PantryPlace.freezer])
              ChoiceChip(
                label: Text(p.label),
                selected: p == _place,
                onSelected: (_) => setState(() => _place = p),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _name.text.trim().isEmpty ? null : _add,
            child: const Text('Add'),
          ),
        ),
      ],
    ),
  );
}
