import 'package:flutter/material.dart';

/// A section's heading and its rows, as the shopping list's aisles.
class StoredSection extends StatelessWidget {
  const StoredSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          Card.filled(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

/// The green of "Used up" and "Eaten" behind a row swiped right.
const usedGreen = Color(0xFF2E7D32);

/// What shows behind a row while it's swiped.
class SwipeBack extends StatelessWidget {
  const SwipeBack({
    super.key,
    required this.color,
    required this.onColor,
    required this.icon,
    required this.label,
    required this.start,
  });

  final Color color;
  final Color onColor;
  final IconData icon;
  final String label;

  /// Shown at the start (left) edge: the row is swiped right.
  final bool start;

  @override
  Widget build(BuildContext context) {
    final parts = [
      Icon(icon, color: onColor),
      const SizedBox(width: 8),
      Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(color: onColor),
      ),
    ];
    return ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisAlignment: start
              ? MainAxisAlignment.start
              : MainAxisAlignment.end,
          children: start ? parts : parts.reversed.toList(),
        ),
      ),
    );
  }
}
