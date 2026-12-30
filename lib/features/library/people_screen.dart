import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../plan/shared/shared_parts.dart' show PersonAvatar;
import 'feed_parts.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// "People you may know" in full (5e, D-313).
class PeopleScreen extends ConsumerWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hiddenPeopleProvider).value ?? const {};
    final async = ref.watch(peopleYouMayKnowProvider);
    final people = async.value
        ?.where((p) => !hidden.contains(p.person.id))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('People you may know')),
      body: RefreshIndicator(
        onRefresh: () => pullAgain(ref, peopleYouMayKnowProvider.future),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            switch (people) {
              null when async.hasError => SocialMessage.failed(
                async.error!,
                onRetry: () => ref.invalidate(peopleYouMayKnowProvider),
              ),
              null => socialLoading,
              [] => const SocialMessage(
                icon: Icons.group_outlined,
                title: 'Nobody new right now',
                text: 'Friends of your friends show up here.',
              ),
              final people => SliverPadding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 16,
                ),
                sliver: SliverList.builder(
                  itemCount: people.length,
                  itemBuilder: (context, i) {
                    final p = people[i].person;
                    return ListTile(
                      key: ValueKey(p.id),
                      contentPadding: const EdgeInsets.only(left: 16, right: 4),
                      leading: PersonAvatar(
                        profileId: p.id,
                        name: p.name,
                        size: 40,
                      ),
                      title: Text(p.name),
                      subtitle: Text(maybeFriendText(people[i])),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AskButton(person: p),
                          HidePersonButton(person: p),
                        ],
                      ),
                      onTap: () => context.push(Paths.person(p.id)),
                    );
                  },
                ),
              ),
            },
          ],
        ),
      ),
    );
  }
}
