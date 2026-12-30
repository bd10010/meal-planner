import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'social_parts.dart';
import 'social_providers.dart';

/// Home's "For you" in full (5e, D-311): every recipe picked for you, the
/// likeliest to please first.
class ForYouScreen extends ConsumerWidget {
  const ForYouScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('For you')),
    body: RefreshIndicator(
      onRefresh: () => pullAgain(ref, browsedProvider.future),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          switch (ref.watch(browsedProvider)) {
            AsyncValue(value: final page?) when page.forYou.isEmpty =>
              const SocialMessage(
                icon: Icons.restaurant_menu,
                title: 'Nothing new here yet',
                text: 'Recipes show up as friends and other people add them.',
              ),
            AsyncValue(value: final page?) => OtherRecipeGrid(
              recipes: page.forYou,
            ),
            AsyncValue(:final error?) => SocialMessage.failed(
              error,
              onRetry: () => ref.invalidate(browsedProvider),
            ),
            _ => socialLoading,
          },
        ],
      ),
    ),
  );
}
