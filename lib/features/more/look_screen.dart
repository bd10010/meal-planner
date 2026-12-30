import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/looks.dart';
import '../../data/providers.dart';

/// More → Theme (D-430): a tap on a look shows the whole app in it at once,
/// this page included. The last one is how the app was before.
class LookScreen extends ConsumerWidget {
  const LookScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(lookProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Theme')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final look in AppLook.values)
            _LookTile(
              look: look,
              selected: look == now,
              onTap: () =>
                  ref.read(settingsRepositoryProvider).setLook(look.name),
            ),
        ],
      ),
    );
  }
}

class _LookTile extends StatelessWidget {
  const _LookTile({
    required this.look,
    required this.selected,
    required this.onTap,
  });

  final AppLook look;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Card.filled(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        color: selected ? colors.primaryContainer : null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _Swatch(
                  look.swatch(
                    theme.brightness,
                    wallpaper: WallpaperColor.of(context, theme.brightness),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        look.label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: selected ? colors.onPrimaryContainer : null,
                        ),
                      ),
                      Text(
                        look.about,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: selected
                              ? colors.onPrimaryContainer
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Always there, so the text doesn't move when it's picked.
                Icon(
                  Icons.check_circle,
                  color: selected ? colors.primary : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A look's colors as overlapping dots.
class _Swatch extends StatelessWidget {
  const _Swatch(this.colors);

  final List<Color> colors;

  static const _dot = 32.0;
  static const _step = 18.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _dot + _step * (colors.length - 1),
    height: _dot,
    child: Stack(
      children: [
        for (final (i, color) in colors.indexed.toList().reversed)
          Positioned(
            left: i * _step,
            child: Container(
              width: _dot,
              height: _dot,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
