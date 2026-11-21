import 'package:flutter/material.dart';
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
import 'package:mekanzeka_app/features/agent/presentation/approvals_screen.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;

/// Onay listesini ve onay/ret çağrılarını kaydeden sahte agent servisi.
class _FakeAgent extends StubAgentService {
  _FakeAgent(this.pending);

  List<rust.PendingApproval> pending;
  Object? listError;
  Object? respondError;
  final approved = <String>[];
  final rejected = <String>[];

  @override
  Future<List<rust.PendingApproval>> listPendingApprovals() async {
    final err = listError;
    if (err != null) throw err;
    // Ekran listeyi yerinde sıraladığı için değiştirilebilir kopya döner.
    return List.of(pending);
  }

  @override
  Future<void> approve(String approvalId) async {
    final err = respondError;
    if (err != null) throw err;
    approved.add(approvalId);
    pending = pending.where((e) => e.id != approvalId).toList();
  }

  @override
  Future<void> reject(String approvalId) async {
    final err = respondError;
    if (err != null) throw err;
    rejected.add(approvalId);
    pending = pending.where((e) => e.id != approvalId).toList();
  }
}

rust.PendingApproval _approval(
  String id,
  String objective, {
  required Duration age,
  String tool = 'terminal',
  List<String> args = const ['git', 'commit', '-m', 'a b'],
}) =>
    rust.PendingApproval(
      id: id,
      executionId: 'exec-$id',
      agentId: 'agent',
      objective: objective,
      toolName: tool,
      arguments: args,
      reason: 'Politika onay istiyor ($id)',
      createdAt: DateTime.now().millisecondsSinceEpoch - age.inMilliseconds,
    );

ServiceLocator _services(_FakeAgent agent) => ServiceLocator(
      workspace: StubWorkspaceService(),
      git: StubGitService(),
      agent: agent,
      terminal: StubTerminalService(),
      task: StubTaskService(),
      workflow: StubWorkflowService(),
      audit: StubAuditService(),
      remote: StubRemoteService(),
      wasm: StubWasmService(),
    );

Future<void> _pumpScreen(WidgetTester tester, _FakeAgent agent) async {
  // İki kart birden görünsün diye geniş yüzey.
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ServiceScope(
      services: _services(agent),
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ApprovalsScreen(),
      ),
    ),
  );
  await _settle(tester);
}

/// İlk yoklama çerçeve sonrası başlar; sonucu çizdirmek için iki kare.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Finder _commandBox(String text) => find.byWidgetPredicate(
      (w) => w is SelectableText && w.data == text,
    );

void main() {
  testWidgets('bekleyen onay yoksa boş durum gösterilir', (tester) async {
    await _pumpScreen(tester, _FakeAgent([]));

    expect(find.text('Bekleyen onay yok'), findsOneWidget);
    expect(
      find.text('Riskli bir komut çalıştırılmak istendiğinde burada görünür.'),
      findsOneWidget,
    );
    expect(find.text('Onayla'), findsNothing);
  });

  testWidgets('kartlar en eski önce sıralanır ve komutun tamamı gösterilir',
      (tester) async {
    final agent = _FakeAgent([
      _approval('b', 'Yeni hedef', age: const Duration(minutes: 5)),
      _approval('a', 'Eski hedef', age: const Duration(minutes: 30)),
    ]);
    await _pumpScreen(tester, agent);

    expect(find.text('Eski hedef'), findsOneWidget);
    expect(find.text('Yeni hedef'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Eski hedef')).dy,
      lessThan(tester.getTopLeft(find.text('Yeni hedef')).dy),
      reason: 'ilk bekleyen en üstte olmalı',
    );
    // Boşluklu argüman tırnaklanarak gösterilir.
    expect(_commandBox("git commit -m 'a b'"), findsNWidgets(2));
  });

  testWidgets('hedef boşsa yer tutucu metin gösterilir', (tester) async {
    await _pumpScreen(
      tester,
      _FakeAgent([_approval('a', '', age: const Duration(minutes: 1))]),
    );

    expect(find.text('(hedef belirtilmemiş)'), findsOneWidget);
  });

  testWidgets('Reddet onay penceresi açmaz; çağrıyı yapar ve kartı kaldırır',
      (tester) async {
    final agent = _FakeAgent([
      _approval('a', 'Tek hedef', age: const Duration(minutes: 2)),
    ]);
    await _pumpScreen(tester, agent);

    await tester.tap(find.text('Reddet'));
    await tester.pump();
    expect(find.text('Bu komut çalıştırılsın mı?'), findsNothing);
    await tester.pump(const Duration(milliseconds: 50));

    expect(agent.rejected, ['a']);
    expect(agent.approved, isEmpty);
    expect(find.text('Tek hedef'), findsNothing);
    expect(
      find.text('Reddedildi — hiçbir şey çalıştırılmadı.'),
      findsOneWidget,
    );

    // Gecikmeli yenileme (400 ms) bitsin; bekleyen zamanlayıcı kalmasın.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Onayla önce onay ister; Vazgeç hiçbir şey çalıştırmaz',
      (tester) async {
    final agent = _FakeAgent([
      _approval('a', 'Tek hedef', age: const Duration(minutes: 2)),
    ]);
    await _pumpScreen(tester, agent);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    expect(find.text('Bu komut çalıştırılsın mı?'), findsOneWidget);
    expect(
      find.text(
          'Onayladığında bu komut cihazında çalışır ve geri alınamayabilir.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();

    expect(agent.approved, isEmpty);
    expect(find.text('Tek hedef'), findsOneWidget);
  });

  testWidgets('Çalıştır onaylandıktan sonra çağrı yapılır ve kart kalkar',
      (tester) async {
    final agent = _FakeAgent([
      _approval('a', 'Tek hedef', age: const Duration(minutes: 2)),
    ]);
    await _pumpScreen(tester, agent);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çalıştır'));
    await tester.pumpAndSettle();

    expect(agent.approved, ['a']);
    expect(find.text('Onaylandı — agent devam ediyor.'), findsOneWidget);
    expect(find.text('Tek hedef'), findsNothing);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Bekleyen onay yok'), findsOneWidget);
  });

  testWidgets('liste yüklenemezse hata görünümü gösterilir', (tester) async {
    final agent = _FakeAgent([])..listError = Exception('bağlantı koptu');
    await _pumpScreen(tester, agent);

    expect(find.text('Beklenmeyen bir hata oluştu.'), findsOneWidget);
    expect(find.text('bağlantı koptu'), findsOneWidget);
  });

  testWidgets('onay çağrısı başarısız olursa kart geri gelir ve hata gösterilir',
      (tester) async {
    final agent = _FakeAgent([
      _approval('a', 'Tek hedef', age: const Duration(minutes: 2)),
    ])
      ..respondError = Exception('sunucu reddetti');
    await _pumpScreen(tester, agent);

    await tester.tap(find.text('Reddet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('sunucu reddetti'), findsOneWidget);
    expect(agent.rejected, isEmpty);
    // Sunucudan yeniden yüklenince kart listeye döner.
    expect(find.text('Tek hedef'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
  });
}
