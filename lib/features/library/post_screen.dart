import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/sharing/social.dart';
import 'comments_sheet.dart';
import 'feed_parts.dart';
import 'social_parts.dart';
import 'social_providers.dart';

/// One "I made this" post with its comments, from the bell (5e, D-312).
class PostScreen extends ConsumerWidget {
  const PostScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SocialPlace place = (id: id, isPost: true);
    return Scaffold(
      appBar: AppBar(title: const Text('Post')),
      body: RefreshIndicator(
        onRefresh: () {
          ref.invalidate(commentsProvider(place));
          return pullAgain(ref, postProvider(id).future);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            switch (ref.watch(postProvider(id))) {
              AsyncValue(value: final post?) => SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MadePostCard(
                        post: post,
                        onComment: () =>
                            showComments(context, place: place, write: true),
                        onRemoved: () {
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                      SocialCommentsSection(place: place),
                    ],
                  ),
                ),
              ),
              AsyncValue(:final error?) => SocialMessage.failed(
                error,
                onRetry: () => ref.invalidate(postProvider(id)),
              ),
              _ => socialLoading,
            },
          ],
        ),
      ),
    );
  }
}
