import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// A recipe's (or step's) photo, filling its box. Without a photo, a tile
/// tinted by [colorKey] (the cuisine) showing [title]'s first letter.
class RecipePhoto extends ConsumerWidget {
  const RecipePhoto({
    super.key,
    required this.path,
    required this.title,
    this.colorKey,
  });

  /// Relative to the app's documents folder (`photos/<uuid>.jpg`).
  final String? path;
  final String title;
  final String? colorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = _Placeholder(title: title, colorKey: colorKey);
    final rel = path;
    if (rel == null) return placeholder;
    final file = ref.watch(photoStoreProvider).file(rel);
    return LayoutBuilder(
      builder: (context, box) {
        // Decode at about the size shown, not the photo's full 1600 px, to
        // keep the grid's memory low. Twice the box width, because
        // BoxFit.cover may scale a wide photo up to fill the box's height.
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final width = box.maxWidth.isFinite
            ? (box.maxWidth * dpr * 2).round()
            : null;
        return Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: width,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => placeholder,
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.title, this.colorKey});

  final String title;
  final String? colorKey;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hue = _hue(colorKey ?? title);
    final background = HSLColor.fromAHSL(
      1,
      hue,
      dark ? 0.25 : 0.45,
      dark ? 0.25 : 0.86,
    ).toColor();
    final foreground = HSLColor.fromAHSL(
      1,
      hue,
      dark ? 0.35 : 0.4,
      dark ? 0.7 : 0.35,
    ).toColor();
    final letter = title.trim().isEmpty
        ? '?'
        : title.trim().characters.first.toUpperCase();
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(
          box.maxWidth.isFinite ? box.maxWidth : 200.0,
          box.maxHeight.isFinite ? box.maxHeight : 200.0,
        );
        return ColoredBox(
          color: background,
          child: Center(
            child: Text(
              letter,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: side * 0.42,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        );
      },
    );
  }

  /// A stable hue for a word (String.hashCode isn't guaranteed stable).
  static double _hue(String key) {
    var h = 0;
    for (final c in key.toLowerCase().codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return (h % 360).toDouble();
  }
}
