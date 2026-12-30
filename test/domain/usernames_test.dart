import 'package:flutter_test/flutter_test.dart';
import 'package:meal_planner/domain/sharing/social.dart';

/// Usernames (D-305): the same rules as the server's
/// (`20261229230000_usernames.sql`).
void main() {
  test('typing one keeps small letters, digits and _, at most 20', () {
    expect(typedUsername('@Sam Lee'), 'samlee');
    expect(typedUsername('sam_lee-2!'), 'sam_lee2');
    expect(typedUsername('José'), 'jos');
    expect(typedUsername('a' * 25), 'a' * 20);
  });

  test('what is wrong with one', () {
    expect(usernameProblem('sam'), isNull);
    expect(usernameProblem('a_2'), isNull);
    expect(usernameProblem('sa'), 'Use 3 letters or more.');
    expect(usernameProblem(''), 'Start with a letter.');
    expect(usernameProblem('2sam'), 'Start with a letter.');
    expect(usernameProblem('_sam'), 'Start with a letter.');
  });

  test('search matches names and usernames; "@" only usernames', () {
    const sam = Person(id: 'p', name: 'Sam Lee', username: 'cook_sam');
    for (final typed in ['sam', 'SAM L', 'cook_', '@cook', '@Sam', ' lee ']) {
      expect(sam.matches(typed), isTrue, reason: typed);
    }
    for (final typed in ['', '@', '@lee', '@sam lee', 'ben']) {
      expect(sam.matches(typed), isFalse, reason: typed);
    }
    // A server from before usernames.
    const old = Person(id: 'p', name: 'Sam Lee');
    expect(old.matches('sam'), isTrue);
    expect(old.matches('@sam'), isFalse);
  });

  test('the server says it with a person and with your friends', () {
    expect(
      Person.fromJson({'id': 'p', 'name': 'Sam', 'username': 'sam2'}).username,
      'sam2',
    );
    expect(MyFriends.fromJson({'username': 'ben'}).username, 'ben');
    expect(MyFriends.fromJson({}).username, isNull);
  });
}
