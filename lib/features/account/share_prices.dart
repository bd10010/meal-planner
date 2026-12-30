import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// "Share my food prices" on the Account page (D-410): on until it's
/// turned off. Off takes back what was sent (`app.dart` tells the server).
class SharePricesSwitch extends ConsumerWidget {
  const SharePricesSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(sharePricesProvider).value;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Share my food prices'),
      subtitle: const Text(
        'What you pay makes the app’s prices better for everyone. Only the '
        'food, price, store and month are sent. Nobody sees they’re yours.',
      ),
      value: on ?? true,
      onChanged: on == null
          ? null
          : (v) => ref.read(priceRepositoryProvider).setSharing(v),
    );
  }
}

/// On a receipt's review: its prices are shared, and where to stop that.
/// Nothing while signed out or with sharing off.
class SharedPricesNote extends ConsumerWidget {
  const SharedPricesNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared =
        ref.watch(syncServiceProvider) != null &&
        (ref.watch(sharePricesProvider).value ?? false);
    if (!shared) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Text(
        'Food prices are shared without your name. The receipt isn’t. Turn '
        'it off in More → Account.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
