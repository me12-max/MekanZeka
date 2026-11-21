import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StubAgentService agent;

  setUp(() => agent = StubAgentService());
  tearDown(() => agent.dispose());

  test('newSession appears in state', () async {
    final s = await agent.newSession(title: 'Test');
    expect(s.title, 'Test');
    expect(agent.state.sessions, isNotEmpty);
    expect(agent.state.activeSessionId, s.id);
  });

  test('sendMessage updates session status', () async {
    final s = await agent.newSession();
    await agent.sendMessage(s.id, 'do something');
    final updated = agent.state.sessions.firstWhere((x) => x.id == s.id);
    expect(updated.messages, isNotEmpty);
    expect(updated.status, 'planning');
  });

  test('listAgents empty on stub', () async {
    expect(await agent.listAgents(), isEmpty);
  });
}
