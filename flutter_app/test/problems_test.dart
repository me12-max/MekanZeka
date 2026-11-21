import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mekanzeka_app/agent/fix_prompt.dart';
import 'package:mekanzeka_app/application/application.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';
import 'package:mekanzeka_app/editor/editor_controller.dart';
import 'package:mekanzeka_app/editor/editor_document.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/state/problems_state.dart';
import 'package:mekanzeka_app/ui/shell/editor_area.dart';
import 'package:mekanzeka_app/ui/shell/problems_list.dart';
import 'package:mekanzeka_app/ui/widgets/mekan_code_editor.dart';

class _Ws extends StubWorkspaceService {
  List<ProblemItem> next = [];

  List<ProblemItem> text = [];
  final textCalls = <String>[];

  @override
  Future<List<ProblemItem>> problems(String path) async => next;

  @override
  Future<List<ProblemItem>> problemsForText(String path, String content) async {
    textCalls.add(content);
    return text;
  }
}

ProblemItem _p(String path, ProblemSeverity s, String msg, {int line = 1}) =>
    ProblemItem(
      id: '$path:$line:$msg',
      message: msg,
      severity: s,
      path: path,
      line: line,
      column: 1,
      source: 'mekan-lint',
    );

void main() {
  group('Application.refreshProblems', () {
    late _Ws ws;
    late MekanApplication app;

    setUp(() {
      ws = _Ws();
      app = MekanApplication(
        workspace: ws,
        git: StubGitService(),
        agent: StubAgentService(),
        terminal: StubTerminalService(),
        useFrbWorkspace: false,
      );
    });

    tearDown(() => app.dispose());

    int badge() =>
        app.state.panel.panels.firstWhere((p) => p.id == 'problems').badgeCount;

    test('açık dosyanın sorunları duruma ve rozete yazılır, düzelince temizlenir',
        () async {
      await app.openFile('lib/main.dart');
      ws.next = [_p('lib/main.dart', ProblemSeverity.error, 'kapanmamış')];
      await app.refreshProblems('lib/main.dart');
      expect(app.state.problems.errorCount, 1);
      expect(badge(), 1);

      ws.next = [];
      await app.refreshProblems('lib/main.dart');
      expect(app.state.problems.items, isEmpty);
      expect(badge(), 0);
    });

    test('bir dosyanın yenilenmesi diğer dosyaların satırlarını silmez',
        () async {
      await app.openFile('lib/main.dart');
      await app.openFile('README.md');
      ws.next = [_p('lib/main.dart', ProblemSeverity.warning, 'a')];
      await app.refreshProblems('lib/main.dart');
      ws.next = [_p('README.md', ProblemSeverity.error, 'b')];
      await app.refreshProblems('README.md');
      expect(app.state.problems.items.length, 2);
      expect(badge(), 2);
    });

    test('kapatılan dosyanın sorunları sonraki yenilemede atılır', () async {
      await app.openFile('lib/main.dart');
      ws.next = [_p('lib/main.dart', ProblemSeverity.error, 'x')];
      await app.refreshProblems('lib/main.dart');
      app.editorSession.close('lib/main.dart');
      ws.next = [];
      await app.refreshProblems('README.md');
      expect(app.state.problems.items, isEmpty);
    });

    test('servis hata verirse durum bozulmaz', () async {
      await app.openFile('lib/main.dart');
      ws.next = [_p('lib/main.dart', ProblemSeverity.error, 'x')];
      await app.refreshProblems('lib/main.dart');
      final failing = _FailingWs();
      final app2 = MekanApplication(
        workspace: failing,
        git: StubGitService(),
        agent: StubAgentService(),
        terminal: StubTerminalService(),
        useFrbWorkspace: false,
      );
      addTearDown(app2.dispose);
      await app2.refreshProblems('lib/main.dart');
      expect(app2.state.problems.items, isEmpty);
      expect(app.state.problems.errorCount, 1);
    });
  });

  group('MekanProblemsList', () {
    Widget host(Widget child) =>
        MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SizedBox(height: 400, child: child)));

    testWidgets('boşken açıklayıcı metin gösterir', (tester) async {
      await tester.pumpWidget(host(MekanProblemsList(
        problems: const ProblemsState(),
        onOpen: (_) {},
      )));
      expect(find.textContaining('sorun bulunmadı'), findsOneWidget);
    });

    testWidgets('hatalar uyarılardan önce sıralanır ve dokununca açılır',
        (tester) async {
      ProblemItem? opened;
      await tester.pumpWidget(host(MekanProblemsList(
        problems: ProblemsState(items: [
          _p('b.rs', ProblemSeverity.warning, 'uyarı', line: 2),
          _p('a.rs', ProblemSeverity.error, 'hata', line: 7),
        ]),
        onOpen: (p) => opened = p,
      )));
      final errorY = tester.getTopLeft(find.text('hata')).dy;
      final warnY = tester.getTopLeft(find.text('uyarı')).dy;
      expect(errorY, lessThan(warnY));
      expect(find.textContaining('a.rs:7:1'), findsOneWidget);
      await tester.tap(find.text('hata'));
      expect(opened?.path, 'a.rs');
      expect(opened?.line, 7);
    });
  });

  group('MekanProblemsBar', () {
    Widget host(Widget child) => MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child));

    testWidgets('sorun yoksa görünmez', (tester) async {
      await tester.pumpWidget(host(
        MekanProblemsBar(problems: const ProblemsState(), onTap: () {}),
      ));
      expect(find.text('Sorunları göster'), findsNothing);
    });

    testWidgets('hata ve uyarı sayısını gösterir, dokununca çağırır',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(
        MekanProblemsBar(
          problems: ProblemsState(items: [
            _p('a.rs', ProblemSeverity.error, 'e1'),
            _p('a.rs', ProblemSeverity.error, 'e2', line: 3),
            _p('b.rs', ProblemSeverity.warning, 'w'),
          ]),
          onTap: () => taps++,
        ),
      ));
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      await tester.tap(find.text('Sorunları göster'));
      expect(taps, 1);
    });
  });

  group('yazarken sorunlar', () {
    test('içerik değişince 600 ms sonra metin denetlenir (art arda tek çağrı)',
        () async {
      // Bekleme sırasında durum kalıcılığı SharedPreferences'a yazar.
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final ws = _Ws();
      final app = MekanApplication(
        workspace: ws,
        git: StubGitService(),
        agent: StubAgentService(),
        terminal: StubTerminalService(),
        useFrbWorkspace: false,
      );
      addTearDown(app.dispose);
      await app.openFile('lib/main.dart');
      final c = app.editorSession.controllerFor('lib/main.dart')!;
      ws.text = [_p('lib/main.dart', ProblemSeverity.error, 'yazarken')];
      c.setContent('fn a() {');
      c.setContent('fn a() {{');
      expect(ws.textCalls, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(ws.textCalls, ['fn a() {{']);
      expect(app.state.problems.errorCount, 1);
    });
  });

  group('Agent\'a düzelttir', () {
    test('hedef metni dosya, konum ve mesajı içerir ve kapsamı sınırlar', () {
      final t = fixPromptFor(_p('lib/a.rs', ProblemSeverity.error, 'kapanmamış {',
          line: 4));
      expect(t, contains('lib/a.rs:4:1'));
      expect(t, contains('kapanmamış {'));
      expect(t, contains('hatayı'));
      expect(t, contains('başka yerleri değiştirme'));
    });

    testWidgets('düğme yalnızca hata/uyarıda ve callback verilince çıkar',
        (tester) async {
      final tapped = <String>[];
      Future<void> pump(void Function(ProblemItem)? cb) =>
          tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
            home: Scaffold(
              body: MekanProblemsList(
                problems: ProblemsState(items: [
                  _p('a.rs', ProblemSeverity.error, 'e'),
                  _p('a.rs', ProblemSeverity.info, 'i', line: 2),
                ]),
                onOpen: (_) {},
                onFixWithAgent: cb,
              ),
            ),
          ));
      await pump(null);
      expect(find.byIcon(Icons.auto_fix_high), findsNothing);
      await pump((p) => tapped.add(p.message));
      expect(find.byIcon(Icons.auto_fix_high), findsOneWidget);
      await tester.tap(find.byIcon(Icons.auto_fix_high));
      expect(tapped, ['e']);
    });
  });

  group('problemLinesFor', () {
    test('satırı 0 tabanlıya çevirir, hata uyarıya baskındır, info yok sayılır',
        () {
      final m = problemLinesFor([
        _p('a.rs', ProblemSeverity.warning, 'w', line: 3),
        _p('a.rs', ProblemSeverity.error, 'e', line: 3),
        _p('a.rs', ProblemSeverity.warning, 'w2', line: 5),
        _p('a.rs', ProblemSeverity.info, 'i', line: 7),
        _p('b.rs', ProblemSeverity.error, 'x', line: 1),
      ], 'a.rs');
      expect(m, {2: ProblemLineKind.error, 4: ProblemLineKind.warning});
    });

    test('sorun yoksa null', () {
      expect(problemLinesFor(const [], 'a.rs'), isNull);
    });
  });

  test('EditorController.reveal bağlı editör yoksa sessizdir, varsa çağırır', () {
    final c = EditorController(EditorDocument(path: 'a.rs', content: 'x'));
    c.reveal(3, 2); // hook yok → hata yok
    int? gotLine;
    int? gotCol;
    c.revealHook = (l, col) {
      gotLine = l;
      gotCol = col;
    };
    c.reveal(3, 2);
    expect([gotLine, gotCol], [3, 2]);
  });
}

class _FailingWs extends StubWorkspaceService {
  @override
  Future<List<ProblemItem>> problems(String path) async =>
      throw StateError('boom');
}
