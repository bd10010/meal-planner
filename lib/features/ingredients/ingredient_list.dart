import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/nutrition/display.dart';
import '../common/snack.dart';
import 'ingredient_sheet.dart';

/// The recipe editor's ingredients as a list (D-104): a row per line of
/// [controller]'s text (which is still what's saved), "+ Add ingredient"
/// for the pop-up, a tap to change a row, a swipe to remove it, and "Type
/// or paste several" for the old box ([typed]).
class IngredientRows extends ConsumerStatefulWidget {
  const IngredientRows({super.key, required this.controller, this.typed});

  final TextEditingController controller;

  /// The old box with its "Read as" preview, shown while typing.
  final Widget? typed;

  @override
  ConsumerState<IngredientRows> createState() => _IngredientRowsState();
}

class _IngredientRowsState extends ConsumerState<IngredientRows> {
  bool _typing = false;

  TextEditingController get _c => widget.controller;

  List<String> get _rawLines =>
      _c.text.isEmpty ? <String>[] : _c.text.split('\n');

  void _setLines(List<String> lines) {
    _c.text = lines.join('\n');
  }

  void _add(String line) {
    final lines = _rawLines;
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    _setLines([...lines, line]);
  }

  void _replace(int index, String line) {
    final lines = _rawLines;
    lines[index] = line;
    _setLines(lines);
  }

  void _remove(int index, String name) {
    final before = _c.text;
    final lines = _rawLines..removeAt(index);
    _setLines(lines);
    showSnack(
      context,
      'Removed $name',
      actionLabel: 'Undo',
      onAction: () => _c.text = before,
    );
  }

  void _openAdd() => showIngredientSheet(context, onLine: _add);

  void _openEdit(int index, IngredientLine line) => showIngredientSheet(
    context,
    editing: line,
    onLine: (text) => _replace(index, text),
    onRemove: () => _remove(index, line.name),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Rows show their calories: redone when own ingredients change.
    ref.watch(ownFoodsProvider);
    if (_typing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?widget.typed,
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.list),
              label: const Text('Show as a list'),
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _typing = false);
              },
            ),
          ),
        ],
      );
    }
    return ValueListenableBuilder(
      valueListenable: _c,
      builder: (context, value, _) {
        final rows = <Widget>[];
        final lines = value.text.isEmpty ? <String>[] : value.text.split('\n');
        for (final (i, raw) in lines.indexed) {
          switch (parseIngredientLine(raw)) {
            case null:
              break;
            case HeadingLine(:final name):
              rows.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                  child: Text(name, style: theme.textTheme.titleSmall),
                ),
              );
            case final IngredientLine line:
              rows.add(
                _IngredientRow(
                  // The line's text in the key: a removed row's neighbours
                  // don't take its swipe state.
                  key: ValueKey('$i:$raw'),
                  index: i,
                  line: line,
                  onTap: () => _openEdit(i, line),
                  onRemove: () => _remove(i, line.name),
                ),
              );
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...rows,
            const SizedBox(height: 4),
            // Wraps onto two lines with large text.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add ingredient'),
                  onPressed: _openAdd,
                ),
                TextButton(
                  onPressed: () => setState(() => _typing = true),
                  child: const Text('Type or paste several'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({
    super.key,
    required this.index,
    required this.line,
    required this.onTap,
    required this.onRemove,
  });

  final int index;
  final IngredientLine line;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final amount = formatAmount(
      quantity: line.quantity,
      quantityMax: line.quantityMax,
      unitKey: line.unit,
    );
    final hasAmount = (line.quantity ?? 0) > 0;
    final n = hasAmount ? lineNutrition(line) : null;
    final Widget? trailing = n == null
        ? null
        : n.measured != null
        ? Text(kcalText(n.measured!.kcal), style: muted)
        : Tooltip(
            message: 'No nutrition: tap to add it',
            child: Icon(
              Icons.help_outline,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );
    final details = [?line.note, if (line.optional) 'optional'].join(' · ');
    return Dismissible(
      key: ValueKey('dismiss:$index:${line.raw}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        color: theme.colorScheme.errorContainer,
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => onRemove(),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: theme.textTheme.bodyLarge,
                    children: [
                      if (amount.isNotEmpty)
                        TextSpan(
                          text: '$amount  ',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      TextSpan(
                        text: line.name.isEmpty ? '(no name)' : line.name,
                      ),
                      if (details.isNotEmpty)
                        TextSpan(text: '  ·  $details', style: muted),
                    ],
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing],
            ],
          ),
        ),
      ),
    );
  }
}
