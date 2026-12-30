import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/boards/boards.dart';
import '../common/sheets.dart';
import '../library/social_parts.dart';
import '../plan/plan_format.dart' show plural;
import 'board_providers.dart';
import 'board_sheets.dart';

/// Every board, the hidden ones too, with a search box that starts with
/// [search]: a tap opens one, the eye hides it (D-323).
Future<void> showAllBoards(BuildContext context, {String search = ''}) async {
  final app = ProviderScope.containerOf(context, listen: false);
  final board = await showAppSheet<Board>(
    context,
    scrollControlled: true,
    builder: (_) => _BoardsSheet(title: 'All boards', search: search),
  );
  if (board == null) return;
  app.read(pickedBoardProvider.notifier).pick(board.id);
  app.read(boardSearchProvider.notifier).set(false);
}

/// Which board to post in, from the same list; null when closed.
Future<Board?> pickBoard(BuildContext context, {String? selected}) =>
    showAppSheet<Board>(
      context,
      scrollControlled: true,
      builder: (_) =>
          _BoardsSheet(title: 'Post in', posting: true, selected: selected),
    );

class _BoardsSheet extends ConsumerStatefulWidget {
  const _BoardsSheet({
    required this.title,
    this.search = '',
    this.posting = false,
    this.selected,
  });

  final String title;
  final String search;

  /// Only picking: nothing to hide or make.
  final bool posting;
  final String? selected;

  @override
  ConsumerState<_BoardsSheet> createState() => _BoardsSheetState();
}

class _BoardsSheetState extends ConsumerState<_BoardsSheet> {
  late final _search = TextEditingController(text: widget.search);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _make(String name) {
    final outer = Navigator.of(context, rootNavigator: true).context;
    Navigator.pop(context);
    showBoardEditor(outer, name: name);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(boardListProvider);
    final boards = async.value?.boards;
    final media = MediaQuery.of(context);
    return Padding(
      // Above the keyboard while searching; as high as before, so the box
      // stays where it is while the list gets shorter.
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.75 - media.viewInsets.bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(widget.title, style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SocialSearchField(
                controller: _search,
                hint: 'Find a board',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: boards != null
                  ? _list(boards)
                  : Center(
                      child: async.isLoading
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                              onPressed: () =>
                                  ref.invalidate(boardListProvider),
                              child: const Text(
                                "Couldn't load them. Try again",
                              ),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Board> boards) {
    final typed = _search.text.trim();
    final found = findBoards(boards, typed);
    final make = widget.posting
        ? null
        : ListTile(
            leading: const Icon(Icons.add),
            title: Text(typed.isEmpty ? 'Make a board' : 'Make “$typed”'),
            onTap: () => _make(typed),
          );
    // Before all of them; after what was found, as you may not need it.
    final makeFirst = make != null && typed.isEmpty;
    final top = [
      if (makeFirst) make,
      if (found.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('No board found', textAlign: TextAlign.center),
        ),
    ];
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount:
          top.length + found.length + (make != null && !makeFirst ? 1 : 0),
      itemBuilder: (context, i) {
        if (i < top.length) return top[i];
        if (i - top.length >= found.length) return make;
        final b = found[i - top.length];
        return BoardRow(
          board: b,
          selected: b.id == widget.selected,
          onTap: () => Navigator.pop(context, b),
          trailing: widget.posting
              ? null
              : IconButton(
                  tooltip: b.hidden ? 'Show in All' : 'Hide from All',
                  icon: Icon(
                    b.hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => hideBoard(context, b, hide: !b.hidden),
                ),
        );
      },
    );
  }
}

/// A board in a list: its name, its line and how many posts it has.
class BoardRow extends StatelessWidget {
  const BoardRow({
    super.key,
    required this.board,
    required this.onTap,
    this.trailing,
    this.selected = false,
  });

  final Board board;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: selected,
    title: Text(board.name),
    subtitle: Text(
      [
        if (board.about.isNotEmpty) board.about,
        plural(board.posts, 'post'),
        if (board.hidden) 'hidden',
      ].join(' · '),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: trailing,
    onTap: onTap,
  );
}
