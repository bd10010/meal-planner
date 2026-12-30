import 'package:flutter/material.dart';

/// Settings screens and sheets (D-151): each section starts with a line
/// and a heading that is bigger and bolder than the controls under it, and
/// what a setting does is behind an ⓘ next to its name rather than in grey
/// text under it.

/// A section heading: 18 sp, semibold.
TextStyle? sectionStyle(BuildContext context) => Theme.of(
  context,
).textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w600);

/// A heading inside a section (Time, Effort under "All meals"): 16 sp,
/// semibold, still bigger than a chip's or a button's 14 sp.
TextStyle? subsectionStyle(BuildContext context) => Theme.of(
  context,
).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);

/// A section's heading: a line above it (none when [first]), [title] in
/// [sectionStyle], an ⓘ when there's [info], and [trailing] at the right
/// (People's − 1 +).
class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.title, {
    super.key,
    this.info,
    this.first = false,
    this.trailing,
  });

  final String title;
  final String? info;
  final bool first;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!first) const Divider(height: 32),
      _HeadingRow(
        title: title,
        style: sectionStyle(context),
        info: info,
        trailing: trailing,
      ),
    ],
  );
}

/// A heading inside a section: no line, [subsectionStyle].
class SubHeading extends StatelessWidget {
  const SubHeading(this.title, {super.key, this.info, this.trailing});

  final String title;
  final String? info;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: _HeadingRow(
      title: title,
      style: subsectionStyle(context),
      info: info,
      trailing: trailing,
    ),
  );
}

class _HeadingRow extends StatelessWidget {
  const _HeadingRow({
    required this.title,
    required this.style,
    required this.info,
    required this.trailing,
  });

  final String title;
  final TextStyle? style;
  final String? info;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // The same height with or without an ⓘ, so headings line up.
    constraints: const BoxConstraints(minHeight: 40),
    child: Row(
      children: [
        // All the width the trailing part leaves, with the ⓘ right after
        // the words (a Spacer here would take half of it, L-160).
        Expanded(
          child: Row(
            children: [
              Flexible(child: Text(title, style: style)),
              if (info case final text?) InfoButton(title: title, info: text),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// ⓘ: opens [info] in a small dialog titled [title].
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.title, required this.info});

  final String title;
  final String info;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'About $title',
    visualDensity: VisualDensity.compact,
    icon: Icon(
      Icons.info_outline,
      size: 20,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
    onPressed: () => showInfo(context, title, info),
  );
}

/// One short muted line and an ⓘ with the rest (D-405), in place of a
/// paragraph. [title] is the dialog's.
class InfoLine extends StatelessWidget {
  const InfoLine(
    this.text, {
    super.key,
    required this.title,
    required this.info,
  });

  final String text;
  final String title;
  final String info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        InfoButton(title: title, info: info),
      ],
    );
  }
}

/// An empty page's middle (D-405): a big icon, what's missing, one line on
/// what to do, an ⓘ next to it when there's more to say, and [actions].
class EmptyPage extends StatelessWidget {
  const EmptyPage({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.infoTitle,
    this.info,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String text;
  final String? infoTitle;
  final String? info;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 64, 32, 0),
      child: Column(
        children: [
          Icon(icon, size: 48, color: muted),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (info case final more?)
                InfoButton(title: infoTitle ?? title, info: more),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
          if (actions.isNotEmpty) const SizedBox(height: 16),
          ...actions,
        ],
      ),
    );
  }
}

/// What a setting does, in a dialog with OK.
Future<void> showInfo(BuildContext context, String title, String info) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(info),
        // The longest ones, with big text, are taller than the screen.
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
