import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/providers.dart';
import '../../domain/format/durations.dart';
import '../../domain/ingredients/scaler.dart';
import '../common/recipe_photo.dart';
import '../timers/timer_widgets.dart';

/// Grey body text, for "nothing here yet" lines.
class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// Five stars; tapping the current rating again clears it.
class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.rating, required this.onChanged});

  final int? rating;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = Colors.amber.shade700;
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            tooltip: rating == i ? 'Clear rating' : 'Rate $i of 5',
            icon: Icon(
              i <= (rating ?? 0) ? Icons.star : Icons.star_border,
              color: i <= (rating ?? 0) ? color : null,
            ),
            onPressed: () => onChanged(rating == i ? null : i),
          ),
      ],
    );
  }
}

/// Small label-over-value pairs in a wrapping row: Prep 10 min, Cook …
class FactsRow extends StatelessWidget {
  const FactsRow({super.key, required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Wrap(
      spacing: 24,
      runSpacing: 12,
      children: [
        for (final (label, value) in facts)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(value, style: theme.textTheme.titleSmall),
            ],
          ),
      ],
    );
  }
}

/// "Start 8 h ahead: marinate the chicken." Kept out in the open, because
/// missing it means not cooking that meal.
class AdvancePrepCard extends StatelessWidget {
  const AdvancePrepCard({super.key, this.leadTimeMinutes, this.notes});

  final int? leadTimeMinutes;
  final String? notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lead = leadTimeMinutes;
    return Card.filled(
      margin: const EdgeInsets.only(top: 16),
      color: theme.colorScheme.tertiaryContainer,
      child: ListTile(
        leading: Icon(
          Icons.alarm,
          color: theme.colorScheme.onTertiaryContainer,
        ),
        textColor: theme.colorScheme.onTertiaryContainer,
        title: Text(
          lead == null
              ? 'Needs prep ahead'
              : 'Start ${formatMinutes(lead)} ahead',
        ),
        subtitle: notes == null ? null : Text(notes!),
      ),
    );
  }
}

/// − 4 servings +
class ServingsStepper extends StatelessWidget {
  const ServingsStepper({
    super.key,
    required this.servings,
    required this.onChanged,
  });

  final int servings;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Fewer servings',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: servings > 1 ? () => onChanged(servings - 1) : null,
        ),
        Text(
          servings == 1 ? '1 serving' : '$servings servings',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        IconButton(
          tooltip: 'More servings',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: servings < 99 ? () => onChanged(servings + 1) : null,
        ),
      ],
    );
  }
}

/// Ingredients with amounts scaled by [factor], under their group headings.
class IngredientList extends StatelessWidget {
  const IngredientList({
    super.key,
    required this.ingredients,
    this.factor = 1,
    this.large = false,
  });

  final List<RecipeIngredient> ingredients;
  final double factor;

  /// Bigger text, for cook mode.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = large
        ? theme.textTheme.titleLarge
        : theme.textTheme.bodyLarge;
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final children = <Widget>[];
    String? group;
    for (final i in ingredients) {
      if (i.groupName != group) {
        group = i.groupName;
        if (group != null) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                group,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          );
        }
      }
      final amount = formatAmount(
        quantity: i.quantity,
        quantityMax: i.quantityMax,
        unitKey: i.unit,
        factor: factor,
      );
      children.add(
        Padding(
          padding: EdgeInsets.symmetric(vertical: large ? 6 : 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('•  ', style: style),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: style,
                    children: [
                      if (amount.isNotEmpty)
                        TextSpan(
                          text: '$amount ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      TextSpan(text: i.name),
                      if (i.note case final note?)
                        TextSpan(text: ', $note', style: muted),
                      if (i.optional)
                        TextSpan(text: ' (optional)', style: muted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// Numbered steps, with each one's photo and its times to start a timer
/// from (its own timer, or the times in its text: `StepTimerChips`).
class StepList extends StatelessWidget {
  const StepList({
    super.key,
    required this.steps,
    required this.title,
    required this.recipeId,
  });

  final List<RecipeStep> steps;

  /// The recipe's title, for the photo placeholder and the timers' names.
  final String title;
  final String recipeId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final children = <Widget>[];
    String? group;
    for (final (i, s) in steps.indexed) {
      if (s.groupName != group) {
        group = s.groupName;
        if (group != null) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Text(
                group,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          );
        }
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 14,
                child: Text('${i + 1}', style: theme.textTheme.labelLarge),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.body, style: theme.textTheme.bodyLarge),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: StepTimerChips(
                        recipeId: recipeId,
                        recipeTitle: title,
                        stepId: s.id,
                        number: i + 1,
                        text: s.body,
                        timerSeconds: s.timerSeconds,
                      ),
                    ),
                    if (s.photo case final photo?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AspectRatio(
                            aspectRatio: 4 / 3,
                            child: RecipePhoto(path: photo, title: title),
                          ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// A folded-away section of text lines.
class InfoSection extends StatelessWidget {
  const InfoSection({
    super.key,
    required this.icon,
    required this.title,
    required this.lines,
    this.onTapLine,
  });

  final IconData icon;
  final String title;
  final List<String> lines;
  final VoidCallback? onTapLine;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: Icon(icon),
      title: Text(title),
      shape: const Border(),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          InkWell(
            onTap: onTapLine,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(line, style: Theme.of(context).textTheme.bodyMedium),
            ),
          ),
      ],
    );
  }
}

/// The owner's own notes on a recipe ("less salt next time"), with a box to
/// add one. Each can be deleted (with Undo). They stay on this phone; what
/// others see are `RecipeCommentsSection`'s (D-310).
class CommentsSection extends StatefulWidget {
  const CommentsSection({
    super.key,
    required this.comments,
    required this.onAdd,
    required this.onDelete,
  });

  final List<Comment> comments;
  final Future<void> Function(String text) onAdd;
  final void Function(Comment comment) onDelete;

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    await widget.onAdd(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dates = DateFormat.yMMMd();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('My notes', style: theme.textTheme.titleMedium),
        Text(
          'Only you see these',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        for (final c in widget.comments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.body),
            subtitle: Text(dates.format(c.createdAt)),
            trailing: IconButton(
              tooltip: 'Delete note',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => widget.onDelete(c),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          minLines: 1,
          maxLines: 4,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.send,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _add(),
          decoration: InputDecoration(
            hintText: 'Add a note ("less salt next time")',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Add note',
              icon: const Icon(Icons.send),
              onPressed: _add,
            ),
          ),
        ),
      ],
    );
  }
}
