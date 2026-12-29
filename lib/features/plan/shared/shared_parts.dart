import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/providers.dart';
import '../../common/snack.dart';
import 'shared_format.dart';

/// Continue with Google, right where signing in is needed (Plan → Shared,
/// sharing a pantry, Library → Home). Says why when it can't, and what
/// signing in shows to other people (D-301).
class ContinueWithGoogle extends ConsumerStatefulWidget {
  const ContinueWithGoogle({super.key});

  @override
  ConsumerState<ContinueWithGoogle> createState() => _ContinueWithGoogleState();
}

class _ContinueWithGoogleState extends ConsumerState<ContinueWithGoogle> {
  bool _busy = false;

  Future<void> _signIn() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(accountRepositoryProvider).signIn();
    } on AccountException catch (e) {
      showSnackOn(messenger, e.message);
    } catch (e) {
      showSnackOn(messenger, 'Something went wrong ($e). Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = ref.watch(accountRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FilledButton.icon(
          icon: const Icon(Icons.login),
          label: const Text('Continue with Google'),
          onPressed: _busy || !account.available ? null : _signIn,
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 8),
        const SignInNote(),
        if (!account.available) ...[
          const SizedBox(height: 8),
          Text(
            "Accounts aren't available right now.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// What signing in shows to other people: accounts start public (D-301).
class SignInNote extends StatelessWidget {
  const SignInNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      'Once you sign in, everyone who uses the app can see your recipes. '
      'You can hide any of them, or make your account private.',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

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
