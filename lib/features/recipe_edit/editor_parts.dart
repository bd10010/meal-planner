import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/ingredients/ingredient_line_parser.dart';
import '../../domain/ingredients/scaler.dart';
import '../common/recipe_photo.dart';
import '../common/settings_parts.dart';
import '../common/sheets.dart';

/// The editor's Save. With [onSaveAsVersion] it has an arrow on its right,
/// which opens a menu with "Save as a version of…" (D-440). [onSave] null:
/// both are off.
class SaveButton extends StatelessWidget {
  const SaveButton({super.key, required this.onSave, this.onSaveAsVersion});

  final VoidCallback? onSave;
  final VoidCallback? onSaveAsVersion;

  static const _outer = Radius.circular(20);
  static const _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final saveAs = onSaveAsVersion;
    if (saveAs == null) {
      return FilledButton(onPressed: onSave, child: const Text('Save'));
    }
    final c = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.only(left: 20, right: 16),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(
                left: _outer,
                right: _inner,
              ),
            ),
          ),
          onPressed: onSave,
          child: const Text('Save'),
        ),
        const SizedBox(width: 2),
        PopupMenuButton<VoidCallback>(
          tooltip: 'More ways to save',
          enabled: onSave != null,
          position: PopupMenuPosition.under,
          // Just below the button, not over its edge.
          offset: const Offset(0, 8),
          onOpened: unfocus,
          onSelected: (action) => action(),
          icon: const Icon(Icons.arrow_drop_down),
          style: IconButton.styleFrom(
            // As wide as a finger needs, as tall as Save.
            fixedSize: const Size(48, 40),
            padding: EdgeInsets.zero,
            backgroundColor: c.primary,
            foregroundColor: c.onPrimary,
            disabledBackgroundColor: c.onSurface.withValues(alpha: 0.12),
            disabledForegroundColor: c.onSurface.withValues(alpha: 0.38),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(
                left: _inner,
                right: _outer,
              ),
            ),
          ),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: saveAs,
              child: const ListTile(
                leading: Icon(Icons.layers_outlined),
                title: Text('Save as a version of…'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One step while it's being edited.
class StepEdit {
  StepEdit({
    String? id,
    String text = '',
    this.groupName,
    this.photo,
    this.timerSeconds,
    this.variantId,
  }) : id = id ?? newId(),
       text = TextEditingController(text: text);

  final String id;
  final TextEditingController text;
  final String? groupName;
  String? photo;
  int? timerSeconds;
  String? variantId;

  void dispose() => text.dispose();
}

/// One cooking method (variant) while it's being edited.
class VariantEdit {
  VariantEdit({
    String? id,
    String name = '',
    this.methodTagId,
    int? prep,
    int? cook,
    int? total,
  }) : id = id ?? newId(),
       name = TextEditingController(text: name),
       prep = TextEditingController(text: prep?.toString() ?? ''),
       cook = TextEditingController(text: cook?.toString() ?? ''),
       total = TextEditingController(text: total?.toString() ?? '');

  final String id;
  final String? methodTagId;
  final TextEditingController name;
  final TextEditingController prep;
  final TextEditingController cook;
  final TextEditingController total;

  void dispose() {
    name.dispose();
    prep.dispose();
    cook.dispose();
    total.dispose();
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// A whole number of minutes (or [suffix]).
class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix = 'min',
    this.hint,
    this.floatHint = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String suffix;
  final String? hint;

  /// Shows [hint] while the box is empty, even when it isn't focused (the
  /// label moves up to make room).
  final bool floatHint;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
      onChanged: onChanged == null ? null : (_) => onChanged!(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: suffix,
        floatingLabelBehavior: floatHint && hint != null
            ? FloatingLabelBehavior.always
            : null,
        isDense: true,
      ),
    );
  }
}

/// The cover photo as a square next to the name: tap to add or change it.
class CoverPhotoBox extends StatelessWidget {
  const CoverPhotoBox({
    super.key,
    required this.path,
    required this.title,
    required this.onTap,
  });

  final String? path;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: path == null ? 'Add a photo' : 'Change the photo',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox.square(
            dimension: 96,
            child: path == null
                ? ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_a_photo_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Photo',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                : RecipePhoto(path: path, title: title),
          ),
        ),
      ),
    );
  }
}

enum PhotoChoice { camera, gallery, remove }

class PhotoChoiceSheet extends StatelessWidget {
  const PhotoChoiceSheet({super.key, required this.hasPhoto});

  final bool hasPhoto;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Take a photo'),
          onTap: () => Navigator.pop(context, PhotoChoice.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Choose from gallery'),
          onTap: () => Navigator.pop(context, PhotoChoice.gallery),
        ),
        if (hasPhoto)
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Remove photo'),
            onTap: () => Navigator.pop(context, PhotoChoice.remove),
          ),
      ],
    );
  }
}

/// The ingredients as typed, one per line, with what the app understood
/// under it, so a misread line shows before saving.
class IngredientsField extends StatelessWidget {
  const IngredientsField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          minLines: 4,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText:
                'One per line, e.g.\n2 cups flour, sifted\n1 tsp salt\n'
                'Sauce:\n3 tbsp soy sauce',
            border: OutlineInputBorder(),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) =>
              _IngredientPreview(lines: parseIngredientLines(value.text)),
        ),
      ],
    );
  }
}

class _IngredientPreview extends StatelessWidget {
  const _IngredientPreview({required this.lines});

  final List<ParsedLine> lines;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final strong = TextStyle(
      fontWeight: FontWeight.w600,
      color: theme.colorScheme.primary,
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Read as', style: theme.textTheme.labelSmall?.merge(muted)),
          for (final line in lines)
            switch (line) {
              HeadingLine(:final name) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(name, style: theme.textTheme.titleSmall),
              ),
              final IngredientLine i => Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text.rich(
                  TextSpan(
                    style: theme.textTheme.bodyMedium,
                    children: [
                      if (formatAmount(
                            quantity: i.quantity,
                            quantityMax: i.quantityMax,
                            unitKey: i.unit,
                          )
                          case final amount when amount.isNotEmpty) ...[
                        TextSpan(text: amount, style: strong),
                        const TextSpan(text: '  ·  '),
                      ],
                      TextSpan(text: i.name.isEmpty ? '(no name)' : i.name),
                      if (i.note case final note?)
                        TextSpan(text: '  ·  $note', style: muted),
                      if (i.optional)
                        TextSpan(text: '  ·  optional', style: muted),
                    ],
                  ),
                ),
              ),
            },
        ],
      ),
    );
  }
}

/// One step: drag handle, number, text, ⋮ menu, and chips for its photo,
/// timer and cooking method.
class StepTile extends StatefulWidget {
  const StepTile({
    super.key,
    required this.index,
    required this.step,
    required this.variantName,
    required this.focusRequest,
    required this.onDone,
    required this.onMenu,
    required this.onEditTimer,
    required this.onRemoveTimer,
    required this.onEditPhoto,
    required this.onPickVariant,
    required this.onClearVariant,
  });

  final int index;
  final StepEdit step;
  final String? variantName;

  /// Set to a new number to move the keyboard focus to this step's text.
  /// (`autofocus` isn't enough: it does nothing while another box, such as
  /// the step before, still has focus.)
  final int? focusRequest;
  final VoidCallback onDone;
  final VoidCallback onMenu;
  final VoidCallback onEditTimer;
  final VoidCallback onRemoveTimer;
  final VoidCallback onEditPhoto;
  final VoidCallback onPickVariant;
  final VoidCallback onClearVariant;

  @override
  State<StepTile> createState() => _StepTileState();
}

class _StepTileState extends State<StepTile> {
  // Owned by this State, not by [StepEdit]: while a step is dragged, the
  // list builds a second tile for it (the drag proxy), and a FocusNode can
  // only belong to one text box.
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.focusRequest != null) _focusSoon();
  }

  @override
  void didUpdateWidget(StepTile old) {
    super.didUpdateWidget(old);
    final request = widget.focusRequest;
    if (request != null && request != old.focusRequest) _focusSoon();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// After this frame, once the text box is laid out; focusing it also
  /// scrolls it into view above the keyboard.
  void _focusSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _focus.requestFocus();
  });

  @override
  Widget build(BuildContext context) {
    final StepTile(
      :index,
      :step,
      :variantName,
      :onDone,
      :onMenu,
      :onEditTimer,
      :onRemoveTimer,
      :onEditPhoto,
      :onPickVariant,
      :onClearVariant,
    ) = widget;
    final theme = Theme.of(context);
    final photo = step.photo;
    final timer = step.timerSeconds;
    final hasExtras = photo != null || timer != null || variantName != null;
    return Card.outlined(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(8, 12, 4, 12),
                    child: Icon(Icons.drag_indicator),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    '${index + 1}.',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: step.text,
                    focusNode: _focus,
                    // Wraps like a paragraph, but the keyboard's Enter moves
                    // on to the next step instead of starting a new line.
                    keyboardType: TextInputType.text,
                    maxLines: null,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    onEditingComplete: onDone,
                    decoration: const InputDecoration(
                      hintText: 'What to do',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                // Out of the keyboard's "next" order, which goes from one
                // step's text to the next step's.
                ExcludeFocus(
                  child: IconButton(
                    tooltip: 'Step options',
                    icon: const Icon(Icons.more_vert),
                    onPressed: onMenu,
                  ),
                ),
              ],
            ),
            if (hasExtras)
              ExcludeFocus(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(44, 0, 12, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (photo != null)
                        InkWell(
                          onTap: onEditPhoto,
                          borderRadius: BorderRadius.circular(8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox.square(
                              dimension: 48,
                              child: RecipePhoto(path: photo, title: ''),
                            ),
                          ),
                        ),
                      if (timer != null)
                        InputChip(
                          avatar: const Icon(Icons.timer_outlined),
                          label: Text(formatSeconds(timer)),
                          onPressed: onEditTimer,
                          onDeleted: onRemoveTimer,
                          deleteButtonTooltipMessage: 'Remove timer',
                        ),
                      if (variantName case final name?)
                        InputChip(
                          avatar: const Icon(Icons.alt_route),
                          label: Text(
                            name.isEmpty ? 'One method' : '$name only',
                          ),
                          onPressed: onPickVariant,
                          onDeleted: onClearVariant,
                          deleteButtonTooltipMessage: 'For every method',
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum StepAction { photo, timer, variant, delete }

class StepMenuSheet extends StatelessWidget {
  const StepMenuSheet({
    super.key,
    required this.hasPhoto,
    required this.hasTimer,
    required this.canPickVariant,
    required this.variantName,
  });

  final bool hasPhoto;
  final bool hasTimer;
  final bool canPickVariant;
  final String? variantName;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.add_a_photo_outlined),
          title: Text(hasPhoto ? 'Change or remove photo' : 'Add a photo'),
          onTap: () => Navigator.pop(context, StepAction.photo),
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: Text(hasTimer ? 'Change timer' : 'Add a timer'),
          onTap: () => Navigator.pop(context, StepAction.timer),
        ),
        if (canPickVariant)
          ListTile(
            leading: const Icon(Icons.alt_route),
            title: const Text('Cooking method'),
            subtitle: Text(
              variantName == null ? 'Every method' : '$variantName only',
            ),
            onTap: () => Navigator.pop(context, StepAction.variant),
          ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Delete step'),
          onTap: () => Navigator.pop(context, StepAction.delete),
        ),
      ],
    );
  }
}

/// Paste a whole method at once: one step per line, numbering removed.
class PasteStepsDialog extends StatefulWidget {
  const PasteStepsDialog({super.key, required this.initial});

  final String initial;

  @override
  State<PasteStepsDialog> createState() => _PasteStepsDialogState();
}

class _PasteStepsDialogState extends State<PasteStepsDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Paste steps'),
      content: TextField(
        controller: _controller,
        minLines: 6,
        maxLines: 12,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          hintText: 'One step per line. "1." or "Step 1:" is removed.',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Add steps'),
        ),
      ],
    );
  }
}

/// One cooking method: its name and its own times.
class VariantCard extends StatelessWidget {
  const VariantCard({
    super.key,
    required this.variant,
    required this.onDelete,
    required this.onChanged,
  });

  final VariantEdit variant;
  final VoidCallback onDelete;

  /// The name shows on step chips, so they're rebuilt as it changes.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: variant.name,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => onChanged(),
                    decoration: const InputDecoration(labelText: 'Method'),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove this method',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onDelete,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: NumberField(controller: variant.prep, label: 'Prep'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NumberField(controller: variant.cook, label: 'Cook'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: NumberField(
                      controller: variant.total,
                      label: 'Total',
                      hint: 'auto',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A folded section of the editor's "more" part.
class FoldSection extends StatelessWidget {
  const FoldSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.initiallyExpanded = false,
    this.info,
  });

  final IconData icon;
  final String title;

  /// Behind an ⓘ after the title.
  final String? info;
  final List<Widget> children;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: Icon(icon),
      title: Row(
        children: [
          Flexible(child: Text(title)),
          if (info case final text?) InfoButton(title: title, info: text),
        ],
      ),
      initiallyExpanded: initiallyExpanded,
      shape: const Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}
