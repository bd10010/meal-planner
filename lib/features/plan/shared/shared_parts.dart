import 'package:flutter/material.dart';

import 'shared_format.dart';

/// A person's initial in a circle, in their own colour (PLAN_5c1).
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.profileId,
    required this.name,
    this.size = 32,
    this.ring,
  });

  final String profileId;
  final String name;
  final double size;

  /// A ring in this colour round it, so avatars that overlap stay apart.
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ring = this.ring;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: avatarColor(profileId, theme.brightness),
        border: ring == null ? null : Border.all(color: ring, width: 2),
      ),
      child: Text(
        initialOf(name),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.45,
          height: 1,
        ),
      ),
    );
  }
}

/// Up to [max] avatars overlapping a little, you first.
class AvatarRow extends StatelessWidget {
  const AvatarRow({
    super.key,
    required this.people,
    this.size = 32,
    this.max = 4,
  });

  final List<({String profileId, String name})> people;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(max).toList();
    final step = size * 0.7;
    final ring = Theme.of(context).colorScheme.surface;
    return SizedBox(
      width: shown.isEmpty ? 0 : size + step * (shown.length - 1),
      height: size,
      child: Stack(
        children: [
          // The first on top: drawn last.
          for (final (i, p) in shown.indexed.toList().reversed)
            Positioned(
              left: step * i,
              child: PersonAvatar(
                profileId: p.profileId,
                name: p.name,
                size: size,
                ring: ring,
              ),
            ),
        ],
      ),
    );
  }
}
