import 'package:mekanzeka_app/features/agent/presentation/ai_chat_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty prior returns latest only', () {
    final p = buildChatPromptWithHistory(
      prior: const [],
      latestUserText: 'hello',
    );
    expect(p, 'hello');
  });

  test('window keeps last maxMessages', () {
    final prior = [
      for (var i = 0; i < 12; i++)
        ChatMessage(
          role: i.isEven ? MessageRole.user : MessageRole.model,
          text: 'm$i',
          timestamp: DateTime(2026, 1, 1),
        ),
    ];
    final p = buildChatPromptWithHistory(
      prior: prior,
      latestUserText: 'now',
      maxMessages: 8,
    );
    expect(p.contains('m0'), isFalse);
    expect(p.contains('m4'), isTrue);
    expect(p.contains('user: now'), isTrue);
  });
}
