import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/application/service_scope.dart';
import 'package:mekanzeka_app/application/services/agent_service.dart';
import 'package:mekanzeka_app/application/services/audit_service.dart';
import 'package:mekanzeka_app/application/services/git_service.dart';
import 'package:mekanzeka_app/application/services/remote_service.dart';
import 'package:mekanzeka_app/application/services/service_locator.dart';
import 'package:mekanzeka_app/application/services/stub_workspace_service.dart';
import 'package:mekanzeka_app/application/services/task_service.dart';
import 'package:mekanzeka_app/application/services/terminal_service.dart';
import 'package:mekanzeka_app/application/services/wasm_service.dart';
import 'package:mekanzeka_app/application/services/workflow_service.dart';
import 'package:mekanzeka_app/features/terminal/presentation/terminal_screen.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/l10n/app_localizations_tr.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;

/// Politika kararlarını, çalıştırmaları ve shell çağrılarını kaydeden sahte servis.
class _FakeTerminal extends StubTerminalService {
  rust.EnvironmentCapabilities? env;
  rust.TerminalCheck defaultCheck =
      const rust.TerminalCheck(verdict: 'allow', reason: '', argv: []);
  final checks = <String, rust.TerminalCheck>{};
  rust.TerminalRunResult runResult =
      const rust.TerminalRunResult(success: true, output: '', truncated: false);
  Completer<rust.TerminalRunResult>? runGate;
  Object? checkError;
  Object? shellOpenError;
  final int nextShellId = 7;

  final checked = <String>[];
  final runs = <({String line, bool confirmed})>[];
  final shellOpened = <bool>[];
  final shellRuns = <({int id, String line})>[];
  final shellClosed = <int>[];

  @override
  Future<rust.EnvironmentCapabilities> environmentCapabilities() async {
    final e = env;
    if (e == null) throw Exception('yetenek bilgisi yok');
    return e;
  }

  @override
  Future<rust.TerminalCheck> check(String commandLine) async {
    checked.add(commandLine);
    final err = checkError;
    if (err != null) throw err;
    return checks[commandLine] ?? defaultCheck;
  }

  @override
  Future<rust.TerminalRunResult> run(
    String commandLine, {
    required bool confirmed,
  }) async {
    runs.add((line: commandLine, confirmed: confirmed));
    final gate = runGate;
    if (gate != null) return gate.future;
    return runResult;
  }

  @override
  Future<int> shellOpen({required bool confirmed}) async {
    shellOpened.add(confirmed);
    final err = shellOpenError;
    if (err != null) throw err;
    return nextShellId;
  }

  @override
  Future<rust.TerminalRunResult> shellRun(
    int shellId,
    String commandLine, {
    required bool confirmed,
  }) async {
    shellRuns.add((id: shellId, line: commandLine));
    return runResult;
  }

  @override
  Future<void> shellClose(int shellId) async {
    shellClosed.add(shellId);
  }
}

const _embeddedEnv = rust.EnvironmentCapabilities(
  terminalMode: 'embedded',
  spawnsProcess: false,
  pty: false,
  builtinCommands: ['ls', 'pwd'],
  gitBackend: 'builtin',
  gitWorktrees: false,
);

const _desktopEnv = rust.EnvironmentCapabilities(
  terminalMode: 'native',
  spawnsProcess: true,
  pty: true,
  builtinCommands: [],
  gitBackend: 'cli',
  gitWorktrees: true,
);

ServiceLocator _services(_FakeTerminal terminal) => ServiceLocator(
      workspace: StubWorkspaceService(),
      git: StubGitService(),
      agent: StubAgentService(),
      terminal: terminal,
      task: StubTaskService(),
      workflow: StubWorkflowService(),
      audit: StubAuditService(),
      remote: StubRemoteService(),
      wasm: StubWasmService(),
    );

Future<void> _pumpTerminal(WidgetTester tester, _FakeTerminal terminal) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ServiceScope(
      services: _services(terminal),
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const TerminalScreen(),
      ),
    ),
  );
  // Yetenekler initState'te asenkron yüklenir.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Komut çalışırken gönder düğmesinde sonsuz dönen bir ilerleme göstergesi
/// vardır; onay penceresi açıkken `pumpAndSettle` hiç yerleşmez (zaman aşımı).
/// Pencerenin açılması için sabit süreli pump kullanılır.
Future<void> _pumpDialog(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _submitLine(WidgetTester tester, String line) async {
  await tester.enterText(find.byType(TextField), line);
  await tester.tap(find.byTooltip(AppLocalizationsTr().runAction));
  await tester.pumpAndSettle();
}

void main() {
  final tr = AppLocalizationsTr();

  group('TerminalScreen — açılış', () {
    testWidgets('boşken ipucu gösterir; temizle düğmesi pasiftir',
        (tester) async {
      await _pumpTerminal(tester, _FakeTerminal());

      expect(find.text(tr.singleLineCommand), findsOneWidget);
      expect(find.text(tr.builtinMode), findsNothing);
      final clear = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.delete_sweep_outlined),
      );
      expect(clear.onPressed, isNull);
    });

    testWidgets('yerleşik (embedded) kipte rozet ve komut listesi görünür',
        (tester) async {
      await _pumpTerminal(tester, _FakeTerminal()..env = _embeddedEnv);

      expect(find.text(tr.builtinMode), findsOneWidget);
      expect(find.textContaining('ls, pwd'), findsOneWidget);
    });
  });

  group('TerminalScreen — komut çalıştırma', () {
    testWidgets('izinli komut doğrudan çalışır ve çıktısı görünür',
        (tester) async {
      final term = _FakeTerminal()
        ..runResult = const rust.TerminalRunResult(
            success: true, output: 'a.txt\nb.txt', truncated: false);
      await _pumpTerminal(tester, term);

      await _submitLine(tester, 'ls');

      expect(term.checked, ['ls']);
      expect(term.runs, [(line: 'ls', confirmed: false)]);
      expect(find.text(r'$ ls'), findsOneWidget);
      expect(find.text(tr.terminalStatusDone), findsOneWidget);
      expect(find.text('a.txt\nb.txt'), findsOneWidget);
    });

    testWidgets('başarısız komut "başarısız" rozeti alır', (tester) async {
      final term = _FakeTerminal()
        ..runResult = const rust.TerminalRunResult(
            success: false, output: 'çıkış kodu 1', truncated: false);
      await _pumpTerminal(tester, term);

      await _submitLine(tester, 'cat yok.txt');

      expect(find.text(tr.terminalStatusFailed), findsOneWidget);
      expect(find.text('çıkış kodu 1'), findsOneWidget);
    });

    testWidgets('çıktı yoksa ve kısaltıldıysa bilgi notları gösterilir',
        (tester) async {
      final term = _FakeTerminal();
      await _pumpTerminal(tester, term);
      await _submitLine(tester, 'touch-sessiz');
      expect(find.text(tr.terminalNoOutput), findsOneWidget);

      term.runResult = const rust.TerminalRunResult(
          success: true, output: 'x', truncated: true);
      await _submitLine(tester, 'ls');
      expect(find.text(tr.outputTruncated), findsOneWidget);
    });

    testWidgets('yasaklı komut çalışmaz, gerekçe gösterilir', (tester) async {
      final term = _FakeTerminal()
        ..checks['sh -c ls'] = const rust.TerminalCheck(
            verdict: 'deny', reason: 'Shell çağrıları yasak', argv: []);
      await _pumpTerminal(tester, term);

      await _submitLine(tester, 'sh -c ls');

      expect(term.runs, isEmpty);
      expect(find.text(tr.terminalStatusDenied), findsOneWidget);
      expect(find.text('Shell çağrıları yasak'), findsOneWidget);
    });

    testWidgets('bilinmeyen karar güvenli tarafa düşer (yasak)',
        (tester) async {
      final term = _FakeTerminal()
        ..checks['x'] = const rust.TerminalCheck(
            verdict: 'belki', reason: 'anlaşılmadı', argv: []);
      await _pumpTerminal(tester, term);

      await _submitLine(tester, 'x');

      expect(term.runs, isEmpty);
      expect(find.text(tr.terminalStatusDenied), findsOneWidget);
    });

    testWidgets('onay gerekirse pencere açılır; onaylanınca çalışır',
        (tester) async {
      final term = _FakeTerminal()
        ..checks['touch a.txt'] = const rust.TerminalCheck(
            verdict: 'ask',
            reason: 'Dosya oluşturur',
            argv: ['touch', 'a.txt']);
      await _pumpTerminal(tester, term);

      await tester.enterText(find.byType(TextField), 'touch a.txt');
      await tester.tap(find.byTooltip(tr.runAction));
      await _pumpDialog(tester);

      expect(find.text(tr.confirmCommandTitle), findsOneWidget);
      expect(find.text('Dosya oluşturur'), findsOneWidget);
      expect(find.text('touch a.txt'), findsOneWidget);
      expect(term.runs, isEmpty);

      await tester.tap(find.text(tr.runAction));
      await tester.pumpAndSettle();

      expect(term.runs, [(line: 'touch a.txt', confirmed: true)]);
      expect(find.text(tr.terminalStatusDone), findsOneWidget);
    });

    testWidgets('onay verilmezse komut çalışmaz ve iptal rozeti görünür',
        (tester) async {
      final term = _FakeTerminal()
        ..checks['rm a'] = const rust.TerminalCheck(
            verdict: 'ask', reason: 'Siler', argv: ['rm', 'a']);
      await _pumpTerminal(tester, term);

      await tester.enterText(find.byType(TextField), 'rm a');
      await tester.tap(find.byTooltip(tr.runAction));
      await _pumpDialog(tester);
      await tester.tap(find.text(tr.dialogDismiss));
      await tester.pumpAndSettle();

      expect(term.runs, isEmpty);
      expect(find.text(tr.terminalStatusCancelled), findsOneWidget);
      expect(find.text(tr.terminalNotApproved), findsOneWidget);
    });

    testWidgets('servis hatası "hata" rozetiyle gösterilir', (tester) async {
      final term = _FakeTerminal()..checkError = Exception('politika motoru yok');
      await _pumpTerminal(tester, term);

      await _submitLine(tester, 'ls');

      expect(find.text(tr.terminalStatusError), findsOneWidget);
      expect(find.text('politika motoru yok'), findsOneWidget);
    });

    testWidgets('çalışırken alan ve düğme kilitlenir, bitince açılır',
        (tester) async {
      final gate = Completer<rust.TerminalRunResult>();
      final term = _FakeTerminal()..runGate = gate;
      await _pumpTerminal(tester, term);

      await tester.enterText(find.byType(TextField), 'ls');
      await tester.tap(find.byTooltip(tr.runAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.text(tr.terminalStatusRunning), findsOneWidget);

      gate.complete(const rust.TerminalRunResult(
          success: true, output: 'bitti', truncated: false));
      await tester.pumpAndSettle();

      expect(find.text(tr.terminalStatusDone), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
    });

    testWidgets('hızlı komut çipi komutu hemen çalıştırır', (tester) async {
      final term = _FakeTerminal();
      await _pumpTerminal(tester, term);

      await tester.tap(find.text('pwd'));
      await tester.pumpAndSettle();

      expect(term.checked, ['pwd']);
      expect(find.text(r'$ pwd'), findsOneWidget);
    });
  });

  group('TerminalScreen — geçmiş', () {
    testWidgets('komuta dokununca girişe geri yazılır', (tester) async {
      await _pumpTerminal(tester, _FakeTerminal());
      await _submitLine(tester, 'ls');

      await tester.tap(find.text(r'$ ls'));
      await tester.pump();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'ls');
    });

    testWidgets('Kopyala çıktıyı kopyalar ve bilgi verir', (tester) async {
      final term = _FakeTerminal()
        ..runResult = const rust.TerminalRunResult(
            success: true, output: 'merhaba', truncated: false);
      await _pumpTerminal(tester, term);
      await _submitLine(tester, 'echo');

      // Pano kanalını sahtele: kopyalanan metni yakala (kanal tanımsızsa
      // MissingPluginException riski de ortadan kalkar).
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await tester.tap(find.text(tr.copy));
      await tester.pump();

      expect(copied, ['merhaba']);
      expect(find.text(tr.outputCopied), findsOneWidget);
    });

    testWidgets('ekranı temizle girişleri siler ve ipucu döner',
        (tester) async {
      await _pumpTerminal(tester, _FakeTerminal());
      await _submitLine(tester, 'ls');
      expect(find.text(r'$ ls'), findsOneWidget);

      await tester.tap(find.byTooltip(tr.clearScreen));
      await tester.pumpAndSettle();

      expect(find.text(r'$ ls'), findsNothing);
      expect(find.text(tr.singleLineCommand), findsOneWidget);
    });
  });

  group('TerminalScreen — etkileşimli shell (masaüstü)', () {
    testWidgets('yalnızca masaüstü + PTY varken sunulur; onayla açılır',
        (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);

      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      expect(find.text(tr.openInteractiveShell), findsOneWidget);
      expect(find.text(tr.terminalShellReason), findsOneWidget);
      expect(term.shellOpened, isEmpty);

      await tester.tap(find.text(tr.openShell));
      await tester.pumpAndSettle();

      expect(term.shellOpened, [true]);
      expect(find.text(tr.shellOpen), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('açık shell varken komutlar shellRun ile gider',
        (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);
      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.openShell));
      await tester.pumpAndSettle();

      await _submitLine(tester, 'ls');

      expect(term.shellRuns, [(id: 7, line: 'ls')]);
      expect(term.runs, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('onay verilmezse shell açılmaz', (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);

      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.dialogDismiss));
      await tester.pumpAndSettle();

      expect(term.shellOpened, isEmpty);
      expect(find.text(tr.shellOpen), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('shell açma hatası listeye "hata" girişi olarak düşer',
        (tester) async {
      final term = _FakeTerminal()
        ..env = _desktopEnv
        ..shellOpenError = Exception('oturum açılamadı');
      await _pumpTerminal(tester, term);

      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.openShell));
      await tester.pumpAndSettle();

      expect(find.text('\$ ${tr.terminalShellOpenEntry}'), findsOneWidget);
      expect(find.text('oturum açılamadı'), findsOneWidget);
      expect(find.text(tr.terminalStatusError), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('rozetteki kapat düğmesi shell oturumunu kapatır',
        (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);
      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.openShell));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip(tr.terminalShellCloseTooltip));
      await tester.pumpAndSettle();

      expect(term.shellClosed, [7]);
      expect(find.text(tr.shellOpen), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('ekran kapanırken açık shell sızdırılmaz', (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);
      await tester.tap(find.byTooltip(tr.openShellAsksApproval));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr.openShell));
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      expect(term.shellClosed, [7]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('mobilde (Android) shell hiç sunulmaz', (tester) async {
      final term = _FakeTerminal()..env = _desktopEnv;
      await _pumpTerminal(tester, term);

      expect(find.byTooltip(tr.openShellAsksApproval), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
