import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/application/application.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';
import 'package:mekanzeka_app/editor/editor_document.dart';

/// Kaydetme, kapı açılana kadar bekler (izleyici olayı kayıt sürerken gelir).
class _GatedSaveWorkspace extends StubWorkspaceService {
  final gate = Completer<void>();

  @override
  Future<SaveResult> save(EditorDocument document, {bool force = false}) async {
    await gate.future;
    return super.save(document, force: force);
  }
}

MekanApplication _app(StubWorkspaceService ws) => MekanApplication(
      workspace: ws,
      git: StubGitService(),
      agent: StubAgentService(),
      terminal: StubTerminalService(),
      useFrbWorkspace: false,
    );

void main() {
  test('kaydetme sürerken izleyici olayı dış değişiklik sayılmaz', () async {
    final ws = _GatedSaveWorkspace();
    final app = _app(ws);
    addTearDown(app.dispose);
    app.editorSession.open(EditorDocument(path: 'a.txt', content: 'x'));

    final saving = app.saveFile('a.txt');
    await Future<void>.delayed(Duration.zero);
    expect(await app.hasExternalChange('a.txt'), isFalse);

    ws.gate.complete();
    await saving;
  });

  test('açık olmayan dosya için false', () async {
    final app = _app(StubWorkspaceService());
    addTearDown(app.dispose);
    expect(await app.hasExternalChange('yok.txt'), isFalse);
  });

  test('doğrulanamayan servislerde temkinli olarak true', () async {
    final app = _app(StubWorkspaceService());
    addTearDown(app.dispose);
    app.editorSession.open(EditorDocument(path: 'a.txt', content: 'x'));
    expect(await app.hasExternalChange('a.txt'), isTrue);
  });
}
