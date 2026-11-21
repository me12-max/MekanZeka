import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mekanzeka_app/application/application.dart';
import 'package:mekanzeka_app/application/application_lsp.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/lsp_models.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/state/problems_state.dart';
import 'package:mekanzeka_app/ui/design/mekan_theme.dart';
import 'package:mekanzeka_app/ui/overlays/lsp_start_dialog.dart';

class _LspWs extends StubWorkspaceService {
  List<LspConfigEntry> config = const [];
  List<LspStartResult> startResult = const [];
  List<ProblemItem> next = const [];
  int starts = 0;
  int stops = 0;
  int problemCalls = 0;
  String? hover;
  List<LspLocation> defs = const [];
  final requests = <String>[];

  @override
  Future<String?> lspHover(
      String path, String content, int line, int column) async {
    requests.add('hover $path $line:$column [$content]');
    return hover;
  }

  @override
  Future<List<LspLocation>> lspDefinition(
      String path, String content, int line, int column) async {
    requests.add('def $path $line:$column');
    return defs;
  }

  @override
  Future<List<LspConfigEntry>> lspConfigPreview() async => config;

  @override
  Future<List<LspStartResult>> lspStart() async {
    starts++;
    return startResult;
  }

  @override
  Future<void> lspStop() async => stops++;

  @override
  Future<List<ProblemItem>> problems(String path) async {
    problemCalls++;
    return next;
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
  group('Application dil sunucuları', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('yapılandırma önizlemesi sunucuyu başlatmaz', () async {
      final ws = _LspWs()
        ..config = const [
          LspConfigEntry(
            name: 'ra',
            commandLine: 'rust-analyzer',
            languages: ['rust'],
          ),
        ];
      final app = _app(ws);
      addTearDown(app.dispose);
      final cfg = await app.pendingLspConfig();
      expect(cfg.single.commandLine, 'rust-analyzer');
      expect(ws.starts, 0);
      expect(app.lspActive, isFalse);
    });

    test('başarılı başlatma lspActive yapar; hepsi başarısızsa yapmaz',
        () async {
      final ws = _LspWs()
        ..startResult = const [
          LspStartResult(name: 'ra', ok: true, detail: 'rust'),
        ];
      final app = _app(ws);
      addTearDown(app.dispose);
      await app.startLanguageServers();
      expect(app.lspActive, isTrue);

      ws.startResult = const [
        LspStartResult(name: 'ra', ok: false, detail: 'spawn hatası'),
      ];
      final r = await app.startLanguageServers();
      expect(app.lspActive, isFalse);
      expect(r.single.detail, contains('spawn'));

      await app.stopLanguageServers();
      expect(ws.stops, 1);
    });

    test('sunucu etkinken sorunlar gecikmeli yeniden okunur (asenkron tanılar)',
        () async {
      final ws = _LspWs()
        ..startResult = const [
          LspStartResult(name: 'ra', ok: true, detail: 'rust'),
        ];
      final app = _app(ws);
      addTearDown(app.dispose);
      await app.openFile('lib/main.dart');
      await app.startLanguageServers();
      ws.next = [
        const ProblemItem(
          id: 'a',
          message: 'sunucudan geldi',
          severity: ProblemSeverity.warning,
          path: 'lib/main.dart',
          line: 1,
        ),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(app.state.problems.warningCount, 1);
    });

    test('yapılandırma okunamazsa pendingLspConfig boş döner', () async {
      final app = _app(_ThrowingWs());
      addTearDown(app.dispose);
      expect(await app.pendingLspConfig(), isEmpty);
      expect(app.lspConfigError, contains('boom'));
    });
  });

  group('imleç sorguları', () {
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
    });

    test('editör bağlı değilse sorgu yapılmaz', () async {
      final ws = _LspWs()..hover = 'bilgi';
      final app = _app(ws);
      addTearDown(app.dispose);
      await app.openFile('lib/main.dart');
      expect(await app.lspHoverAtCursor('lib/main.dart'), isNull);
      expect(await app.lspDefinitionAtCursor('lib/main.dart'), isEmpty);
      expect(ws.requests, isEmpty);
    });

    test('imleç 1 tabanlıya çevrilir, kaydedilmemiş metin gönderilir',
        () async {
      final ws = _LspWs()
        ..hover = '  fn main()  '
        ..defs = const [LspLocation(path: 'b.rs', line: 3, column: 4)];
      final app = _app(ws);
      addTearDown(app.dispose);
      await app.openFile('lib/main.dart');
      final c = app.editorSession.controllerFor('lib/main.dart')!;
      c.setContent('let x = 1;');
      c.cursorHook = () => (line: 2, column: 5);
      expect(await app.lspHoverAtCursor('lib/main.dart'), 'fn main()');
      expect(ws.requests.single, 'hover lib/main.dart 3:6 [let x = 1;]');
      final defs = await app.lspDefinitionAtCursor('lib/main.dart');
      expect(defs.single.path, 'b.rs');
      expect(ws.requests.last, 'def lib/main.dart 3:6');
    });

    test('boş bilgi null sayılır', () async {
      final ws = _LspWs()..hover = '   ';
      final app = _app(ws);
      addTearDown(app.dispose);
      await app.openFile('lib/main.dart');
      app.editorSession.controllerFor('lib/main.dart')!.cursorHook =
          () => (line: 0, column: 0);
      expect(await app.lspHoverAtCursor('lib/main.dart'), isNull);
    });
  });

  group('LspStartDialog', () {
    Future<void> pump(WidgetTester tester, void Function(bool?) onResult) {
      return tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildMekanTheme(brightness: Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => onResult(await LspStartDialog.show(
                context,
                entries: const [
                  LspConfigEntry(
                    name: 'ra',
                    commandLine: 'rust-analyzer --flag',
                    languages: ['rust'],
                  ),
                ],
              )),
              child: const Text('aç'),
            ),
          ),
        ),
      ));
    }

    testWidgets('komutu gösterir ve Başlat true döner', (tester) async {
      bool? result;
      await pump(tester, (r) => result = r);
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      expect(find.text('rust-analyzer --flag'), findsOneWidget);
      await tester.tap(find.text('Başlat'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('Şimdi değil false döner', (tester) async {
      bool? result;
      await pump(tester, (r) => result = r);
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Şimdi değil'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });
}

class _ThrowingWs extends StubWorkspaceService {
  @override
  Future<List<LspConfigEntry>> lspConfigPreview() async =>
      throw StateError('boom');
}
