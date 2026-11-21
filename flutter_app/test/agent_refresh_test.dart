import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/application/application.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';

/// Yenileme çağrılarını sayar.
class _CountingWorkspace extends StubWorkspaceService {
  int refreshes = 0;

  @override
  Future<void> refresh() async {
    refreshes++;
    return super.refresh();
  }
}

const _debounce = Duration(milliseconds: 450);

void main() {
  late _CountingWorkspace ws;
  late StubAgentService agent;
  late MekanApplication app;

  setUp(() {
    ws = _CountingWorkspace();
    agent = StubAgentService();
    app = MekanApplication(
      workspace: ws,
      git: StubGitService(),
      agent: agent,
      terminal: StubTerminalService(),
      useFrbWorkspace: false,
    );
  });

  tearDown(() => app.dispose());

  test('agent oturumu sonlanınca çalışma alanı yenilenir', () async {
    final s = await agent.newSession(title: 'görev');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final before = ws.refreshes;

    await agent.stop(s.id); // idle → cancelled (sonlanma durumu)
    await Future<void>.delayed(_debounce);

    expect(ws.refreshes, before + 1);
  });

  test('art arda biten oturumlar tek yenilemede birleşir', () async {
    final a = await agent.newSession(title: 'a');
    final b = await agent.newSession(title: 'b');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final before = ws.refreshes;

    await agent.stop(a.id);
    await agent.stop(b.id);
    await Future<void>.delayed(_debounce);

    expect(ws.refreshes, before + 1);
  });

  test('sonlanmayan durum değişikliği yenileme tetiklemez', () async {
    await agent.newSession(title: 'görev');
    await Future<void>.delayed(_debounce);
    final before = ws.refreshes;

    // Yeni bir oturum eklemek (idle) sonlanma değildir.
    await agent.newSession(title: 'diğer');
    await Future<void>.delayed(_debounce);

    expect(ws.refreshes, before);
  });
}
