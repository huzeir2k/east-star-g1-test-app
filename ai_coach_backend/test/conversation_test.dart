import 'package:ai_coach_backend/conversation.dart';
import 'package:ai_coach_backend/gemini_client.dart';
import 'package:test/test.dart';

void main() {
  /// Alternating turns, starting with the user: '0', '1', '2', ...
  List<ChatTurn> turns(int count) => [
    for (var i = 0; i < count; i++)
      ChatTurn(role: i.isEven ? 'user' : 'model', text: '$i'),
  ];

  test('short history is kept whole', () {
    expect(trimHistory(turns(4)).length, 4);
    expect(trimHistory([]), isEmpty);
  });

  test('long history keeps recent turns and starts with the user', () {
    final trimmed = trimHistory(turns(20), maxTurns: 5);
    expect(trimmed.map((t) => t.text), ['16', '17', '18', '19']);
    expect(trimmed.first.role, 'user');
  });

  test('an oversized turn is cut', () {
    final trimmed = trimHistory([ChatTurn(role: 'user', text: 'x' * 100000)]);
    expect(trimmed.single.text.length, maxTurnLength);
  });

  test('the first question is searched as it is', () {
    expect(
      buildSearchQuery('What is a yield sign?', []),
      'What is a yield sign?',
    );
  });

  test('a follow-up is searched with the previous exchange', () {
    final query = buildSearchQuery('why?', [
      ChatTurn(role: 'user', text: 'old question'),
      ChatTurn(role: 'model', text: 'old answer'),
      ChatTurn(role: 'user', text: 'Can I park near a hydrant?'),
      ChatTurn(role: 'model', text: 'Not within three metres.'),
    ]);
    expect(query, 'Can I park near a hydrant?\nNot within three metres.\nwhy?');
  });
}
