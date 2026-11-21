import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/application/application.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/state/git_state.dart';
import 'package:mekanzeka_app/state/terminal_state.dart';
import 'package:mekanzeka_app/state/editor_state.dart';
import 'package:mekanzeka_app/ui/shell/app_state_selector.dart';

/// AppStateSelector: yalnızca seçilen dilim (veya revision) değişince rebuild.
void main() {
  late MekanApplication app;

  setUp(() {
    app = MekanApplication(
      workspace: StubWorkspaceService(),
      git: StubGitService(),
      agent: StubAgentService(),
      terminal: StubTerminalService(),
      useFrbWorkspace: false,
    );
  });

  tearDown(() => app.dispose());

  testWidgets('yalnızca seçilen dilim değişince yeniden çizer', (tester) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: AppStateSelector<TerminalState>(
          app: app,
          selector: (s) => s.terminal,
          builder: (_, __) {
            builds++;
            return const SizedBox();
          },
        ),
      ),
    );
    final initial = builds;

    // İlgisiz dilim: rebuild yok.
    app.updateState((s) => s.copyWith(git: const GitState(branch: 'main')));
    await tester.pump();
    expect(builds, initial);

    // Seçilen dilim: rebuild var.
    app.updateState(
      (s) => s.copyWith(terminal: const TerminalState(activeSessionId: 'x')),
    );
    await tester.pump();
    expect(builds, initial + 1);
  });

  testWidgets('touch() yalnızca watchRevision: true olanı yeniler',
      (tester) async {
    var plain = 0;
    var watching = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Column(
          children: [
            AppStateSelector<EditorState>(
              app: app,
              selector: (s) => s.editor,
              builder: (_, __) {
                plain++;
                return const SizedBox();
              },
            ),
            AppStateSelector<EditorState>(
              app: app,
              selector: (s) => s.editor,
              watchRevision: true,
              builder: (_, __) {
                watching++;
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    final p0 = plain;
    final w0 = watching;

    app.touch();
    await tester.pump();

    expect(plain, p0);
    expect(watching, w0 + 1);
  });

  testWidgets(
      'updateState((s) => s) (editör dirty noktası) watchRevision olanı yeniler',
      (tester) async {
    var watching = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: AppStateSelector<EditorState>(
          app: app,
          selector: (s) => s.editor,
          watchRevision: true,
          builder: (_, __) {
            watching++;
            return const SizedBox();
          },
        ),
      ),
    );
    final w0 = watching;

    // _EditorSurface.onDirtyChanged tam olarak bunu çağırır.
    app.updateState((s) => s);
    await tester.pump();

    expect(watching, w0 + 1);
  });
}
