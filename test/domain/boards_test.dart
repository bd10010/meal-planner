import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/boards/boards.dart';
import 'package:meal_planner/domain/boards/post_text.dart';
import 'package:meal_planner/domain/boards/reply_tree.dart';

BoardReply reply(
  String id, {
  String? to,
  int score = 0,
  int at = 0,
  bool mine = false,
  bool deleted = false,
}) => BoardReply(
  id: id,
  parentId: to,
  createdAt: DateTime.utc(2027, 1, 5, 12, at),
  author: deleted ? null : BoardAuthor(id: 'p$id', username: 'user$id'),
  votes: BoardVotes(score: score),
  mine: mine,
  deleted: deleted,
);

List<String> shown(List<ReplyRow> rows) => [
  for (final r in rows)
    '${'>' * r.depth}${r.reply.id}${r.folded ? '(${r.under})' : ''}',
];

void main() {
  group('findBoards', () {
    const boards = [
      Board(id: 'q', name: 'Questions', about: 'Ask about any fryer or pan'),
      Board(id: 'g', name: 'General'),
      Board(id: 'd', name: 'Deepfryer club'),
      Board(id: 'a', name: 'My air fryer'),
      Board(id: 'f', name: 'Fryer tips'),
      Board(id: 'c', name: 'Crêpes'),
    ];
    String found(String query) =>
        findBoards(boards, query).map((b) => b.id).join();

    test('the name\'s start, a word, inside it, then the line', () {
      expect(found('fryer'), 'fadq');
      expect(found(' FRY  tip '), 'f');
      expect(found('fryer air'), 'a');
      expect(found('fryer soup'), '');
    });

    test('accents don\'t count; no words: all, as they were', () {
      expect(found('crepes'), 'c');
      expect(found('  '), 'qgdafc');
    });
  });

  group('chipBoards', () {
    final boards = [
      for (var i = 0; i < 10; i++)
        Board(id: 'b$i', name: 'B$i', hidden: i == 1),
    ];
    String chips({List<String> opened = const [], String? shown}) => chipBoards(
      boards,
      opened: opened,
      shown: shown,
    ).map((b) => b.id.substring(1)).join();

    test('the first ones, without the hidden', () {
      expect(chips(), '023456');
      expect(chipBoards(boards.take(4).toList()), hasLength(3));
    });

    test('those opened last stay, in the list\'s own order', () {
      expect(chips(opened: ['b9', 'b2', 'gone', 'b1']), '023459');
      // Tapping one that has a chip moves nothing.
      expect(chips(opened: ['b2', 'b9'], shown: 'b2'), '023459');
      // The one opened longest ago makes room.
      expect(
        chips(opened: ['b9', 'b8', 'b7', 'b6', 'b5', 'b4', 'b3']),
        '456789',
      );
    });

    test('the one shown has a chip, also when it\'s hidden', () {
      expect(chips(shown: 'b1'), '012345');
      expect(chips(shown: 'b9'), '023459');
    });
  });

  group('replyTree', () {
    test('answers go under what they answer; best first, then oldest', () {
      final rows = replyTree([
        reply('a', at: 1),
        reply('b', at: 2, score: 3),
        reply('c', to: 'a', at: 5),
        reply('d', to: 'a', at: 4),
        reply('e', to: 'c', at: 6),
        reply('f', at: 3),
      ]);
      expect(shown(rows), ['b', 'a', '>d', '>c', '>>e', 'f']);
    });

    test('-4 starts folded with all that is under it; a tap opens it', () {
      final replies = [
        reply('bad', score: -4),
        reply('x', to: 'bad'),
        reply('y', to: 'x'),
        reply('gone', to: 'x', deleted: true),
        reply('z', to: 'gone'),
        reply('low', score: -3),
      ];
      expect(shown(replyTree(replies)), ['low', 'bad(3)']);
      expect(shown(replyTree(replies, tapped: {'bad', 'low'})), [
        'low(0)',
        'bad',
        '>x',
        '>>gone',
        '>>>z',
        '>>y',
      ]);
    });

    test('your own never starts folded', () {
      expect(startsFolded(reply('a', score: -9, mine: true)), isFalse);
      expect(startsFolded(reply('a', score: -9)), isTrue);
    });

    test('deeper than four steps: no further right, and says who it '
        'answers', () {
      final rows = replyTree([
        reply('0'),
        for (var i = 1; i < 7; i++) reply('$i', to: '${i - 1}'),
      ]);
      expect([for (final r in rows) r.indent], [0, 1, 2, 3, 4, 4, 4]);
      expect(
        [for (final r in rows) r.answers?.label],
        [null, null, null, null, null, '@user4', '@user5'],
      );
    });

    test('one whose parent is missing still shows', () {
      expect(shown(replyTree([reply('a', to: 'nowhere')])), ['a']);
    });
  });

  test('votes: up, the same again takes it back, down turns it round', () {
    const none = BoardVotes(score: 4);
    final up = none.tapped(1);
    expect(up, const BoardVotes(score: 5, mine: 1));
    expect(up.tapped(1), none);
    expect(up.tapped(-1), const BoardVotes(score: 3, mine: -1));
    expect(up.tapped(-1).tapped(-1), none);
  });

  group('textParts', () {
    TextPart link(String text, [String? to]) =>
        TextPart(text, link: Uri.parse(to ?? text));

    test('links end where the sentence goes on', () {
      expect(textParts('See https://a.com/b?c=1, or (www.d.org/e).'), [
        const TextPart('See '),
        link('https://a.com/b?c=1'),
        const TextPart(', or ('),
        link('www.d.org/e', 'https://www.d.org/e'),
        const TextPart(').'),
      ]);
      expect(textParts('https://en.wikipedia.org/wiki/Rice_(food)'), [
        link('https://en.wikipedia.org/wiki/Rice_(food)'),
      ]);
    });

    test('only web links: nothing else a tap could open', () {
      for (final text in [
        'javascript:alert(1)',
        'file:///data/x',
        'intent://x.com#Intent;end',
        'tel:123',
        'https://',
        'http://localhost/x',
        'awww.wow',
      ]) {
        expect(textParts(text), [TextPart(text)], reason: text);
      }
    });

    test('@names, not email addresses or bits of links', () {
      expect(textParts('Thanks @Sam_Lee2! @ben'), [
        const TextPart('Thanks '),
        const TextPart('@Sam_Lee2', username: 'sam_lee2'),
        const TextPart('! '),
        const TextPart('@ben', username: 'ben'),
      ]);
      for (final text in ['me@home.com', '@ab', '@2sam', 'a @ b']) {
        expect(textParts(text), [TextPart(text)], reason: text);
      }
      expect(textParts('https://x.com/@sam'), [link('https://x.com/@sam')]);
    });

    test('nothing gets lost', () {
      const text = 'a https://a.com. b\n@sam, www.b.com) c';
      expect(textParts(text).map((p) => p.text).join(), text);
      expect(textParts(''), isEmpty);
    });
  });

  test('boardAgoText', () {
    final now = DateTime(2027, 1, 12, 12);
    String ago(Duration d) => boardAgoText(now.subtract(d), now);
    expect(ago(const Duration(seconds: 40)), 'now');
    expect(ago(const Duration(minutes: -3)), 'now');
    expect(ago(const Duration(minutes: 59)), '59 min');
    expect(ago(const Duration(hours: 23)), '23 h');
    expect(ago(const Duration(hours: 24)), '1 day');
    expect(ago(const Duration(days: 6)), '6 days');
    expect(ago(const Duration(days: 7)), '5 Jan');
    expect(ago(const Duration(days: 20)), '23 Dec 2026');
  });

  test('board names', () {
    expect(boardNameProblem(' a '), isNotNull);
    expect(boardNameProblem('BBQ'), isNull);
    expect(boardNameProblem('x' * 31), isNotNull);
    // Spaces are tidied before they count, as on the server.
    expect(boardNameProblem('${'x' * 15}     ${'y' * 14}'), isNull);
  });

  test('a page after another: a post that moved comes once', () {
    BoardPost post(String id) => BoardPost(
      id: id,
      boardId: 'b',
      boardName: 'B',
      title: id,
      createdAt: DateTime.utc(2027),
    );
    final both = BoardPage(
      posts: [post('a'), post('b')],
      more: true,
    ).followedBy(BoardPage(posts: [post('b'), post('c')]));
    expect([for (final p in both.posts) p.id], ['a', 'b', 'c']);
    expect(both.more, isFalse);
  });

  test("reading the server's answers, odd ones too", () {
    final post = BoardPost.fromJson({
      'id': 'p',
      'author': null,
      'recipe': {'hidden': true},
      'score': -2,
      'my_vote': -1,
    });
    expect(authorLabel(post.author), 'Someone who left');
    expect(post.recipe, isNotNull);
    expect(post.recipe!.recipe, isNull);
    expect(post.votes, const BoardVotes(score: -2, mine: -1));
    expect(BoardPost.fromJson({'id': 'p'}).recipe, isNull);
    expect(BoardPage.fromJson({'posts': 'x'}).posts, isEmpty);
  });
}
