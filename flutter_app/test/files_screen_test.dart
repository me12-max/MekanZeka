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
import 'package:mekanzeka_app/features/workspace/domain/files_format.dart';
import 'package:mekanzeka_app/features/workspace/presentation/files_screen.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;

/// Bellekte çalışan sahte çalışma alanı: dizin içerikleri `dirs` içindedir ve
/// ekranın yaptığı her değişiklik (oluştur/adlandır/sil) kaydedilir.
class _FakeWorkspace extends StubWorkspaceService {
  _FakeWorkspace(this.dirs);

  final Map<String, List<rust.WsItem>> dirs;
  Object? listError;

  final listCalls = <({String dir, bool hidden})>[];
  final created = <({String path, bool isDir})>[];
  final renamed = <({String from, String to})>[];
  final deleted = <String>[];

  @override
  Future<String> rootPath() async => '/ws';

  @override
  Future<List<rust.WsItem>> listDirectory(
    String dir, {
    bool includeHidden = false,
  }) async {
    listCalls.add((dir: dir, hidden: includeHidden));
    final err = listError;
    if (err != null) throw err;
    return [
      for (final i in dirs[dir] ?? const <rust.WsItem>[])
        if (includeHidden || !i.hidden) i,
    ];
  }

  @override
  Future<void> createEntry(String path, {required bool isDir}) async {
    created.add((path: path, isDir: isDir));
    (dirs[parentOf(path)] ??= []).add(rust.WsItem(
        path: path, name: baseName(path), isDir: isDir, size: 0, hidden: false));
  }

  @override
  Future<void> renameEntry(String from, String to) async {
    renamed.add((from: from, to: to));
    final list = dirs[parentOf(from)] ?? [];
    final i = list.indexWhere((e) => e.path == from);
    if (i >= 0) {
      final old = list[i];
      list[i] = rust.WsItem(
          path: to,
          name: baseName(to),
          isDir: old.isDir,
          size: old.size,
          hidden: old.hidden);
    }
  }

  @override
  Future<void> deleteEntry(String path) async {
    deleted.add(path);
    dirs[parentOf(path)]?.removeWhere((e) => e.path == path);
  }

  @override
  Future<rust.WsFile> readTextFile(String path) async =>
      throw Exception('okunamadı');
}

rust.WsItem _item(
  String name, {
  String parent = '',
  bool isDir = false,
  int size = 0,
  bool hidden = false,
}) =>
    rust.WsItem(
      path: joinPath(parent, name),
      name: name,
      isDir: isDir,
      size: size,
      hidden: hidden,
    );

ServiceLocator _services(_FakeWorkspace ws) => ServiceLocator(
      workspace: ws,
      git: StubGitService(),
      agent: StubAgentService(),
      terminal: StubTerminalService(),
      task: StubTaskService(),
      workflow: StubWorkflowService(),
      audit: StubAuditService(),
      remote: StubRemoteService(),
      wasm: StubWasmService(),
    );

Future<void> _pumpHome(WidgetTester tester, _FakeWorkspace ws, Widget home) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ServiceScope(
      services: _services(ws),
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );
  await _settle(tester);
}

/// İlk yükleme asenkron; sonucu çizdirmek için iki kare.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Future<void> _pumpFiles(WidgetTester tester, _FakeWorkspace ws) =>
    _pumpHome(tester, ws, const FilesScreen());

/// "Ekle" → alt sayfadan [entry] ("Yeni dosya" / "Yeni klasör").
Future<void> _openAddSheet(WidgetTester tester, String entry) async {
  await tester.tap(find.text('Ekle'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(entry));
  await tester.pumpAndSettle();
}

Future<void> _openRowMenu(WidgetTester tester, String action) async {
  await tester.tap(find.byType(PopupMenuButton<String>).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

void main() {
  group('FilesScreen — listeleme ve gezinme', () {
    testWidgets('dizin içeriğini, boyutu ve kök ekmek kırıntısını gösterir',
        (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('belgeler', isDir: true), _item('notlar.txt', size: 2048)],
      });
      await _pumpFiles(tester, ws);

      expect(find.text('Dosyalar'), findsOneWidget);
      expect(find.text('belgeler'), findsOneWidget);
      expect(find.text('notlar.txt'), findsOneWidget);
      expect(find.text('2.0 KB'), findsOneWidget);
      expect(find.text('Çalışma alanı'), findsOneWidget);
    });

    testWidgets('klasöre girer, ekmek kırıntısıyla köke döner', (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('belgeler', isDir: true)],
        'belgeler': [_item('rapor.md', parent: 'belgeler', size: 10)],
      });
      await _pumpFiles(tester, ws);

      await tester.tap(find.text('belgeler'));
      await _settle(tester);
      expect(find.text('rapor.md'), findsOneWidget);

      await tester.tap(find.text('Çalışma alanı'));
      await _settle(tester);
      expect(find.text('rapor.md'), findsNothing);
      expect(ws.listCalls.map((c) => c.dir), ['', 'belgeler', '']);
    });

    testWidgets('gizli dosyalar göz düğmesiyle gösterilir', (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('.env', hidden: true), _item('a.txt')],
      });
      await _pumpFiles(tester, ws);
      expect(find.text('.env'), findsNothing);

      await tester.tap(find.byTooltip('Gizlileri göster'));
      await _settle(tester);

      expect(find.text('.env'), findsOneWidget);
      expect(find.byTooltip('Gizlileri gizle'), findsOneWidget);
      expect(ws.listCalls.last.hidden, isTrue);
    });

    testWidgets('boş çalışma alanında boş durum ve ipucu gösterilir',
        (tester) async {
      await _pumpFiles(tester, _FakeWorkspace({'': []}));

      expect(find.text('Bu klasör boş'), findsOneWidget);
      expect(
        find.textContaining("Agent'lar ve Terminal bu klasörde çalışır."),
        findsOneWidget,
      );
    });
  });

  group('FilesScreen — oluşturma', () {
    testWidgets('yeni klasör oluşturur ve listeler', (tester) async {
      final ws = _FakeWorkspace({'': []});
      await _pumpFiles(tester, ws);

      await _openAddSheet(tester, 'Yeni klasör');
      await tester.enterText(find.byType(TextField), 'proje');
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(ws.created, [(path: 'proje', isDir: true)]);
      expect(find.text('proje'), findsOneWidget);
    });

    testWidgets('geçersiz ad hata gösterir ve oluşturmaz', (tester) async {
      final ws = _FakeWorkspace({'': []});
      await _pumpFiles(tester, ws);

      await _openAddSheet(tester, 'Yeni dosya');
      await tester.enterText(find.byType(TextField), '..');
      await tester.tap(find.text('Oluştur'));
      await tester.pump();

      expect(find.text('Geçersiz ad.'), findsOneWidget);
      expect(ws.created, isEmpty);

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(ws.created, isEmpty);
    });

    testWidgets('yeni dosya oluşturunca editör açılır (okuma hatası görünür)',
        (tester) async {
      final ws = _FakeWorkspace({'': []});
      await _pumpFiles(tester, ws);

      await _openAddSheet(tester, 'Yeni dosya');
      await tester.enterText(find.byType(TextField), 'a.txt');
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(ws.created, [(path: 'a.txt', isDir: false)]);
      expect(find.byType(FileEditorScreen), findsOneWidget);
      expect(find.text('okunamadı'), findsOneWidget);
    });
  });

  group('FilesScreen — yeniden adlandırma ve silme', () {
    testWidgets('yeniden adlandırır', (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('notlar.txt')],
      });
      await _pumpFiles(tester, ws);

      await _openRowMenu(tester, 'Yeniden adlandır');
      await tester.enterText(find.byType(TextField), 'yeni.txt');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      expect(ws.renamed, [(from: 'notlar.txt', to: 'yeni.txt')]);
      expect(find.text('yeni.txt'), findsOneWidget);
    });

    testWidgets('silmeden önce onay ister; Vazgeç silmez', (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('notlar.txt')],
      });
      await _pumpFiles(tester, ws);

      await _openRowMenu(tester, 'Sil');
      expect(find.text('Dosya silinsin mi?'), findsOneWidget);
      expect(find.text("'notlar.txt' silinecek. Bu geri alınamaz."),
          findsOneWidget);

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();

      expect(ws.deleted, isEmpty);
      expect(find.text('notlar.txt'), findsOneWidget);
    });

    testWidgets('onaylanınca siler', (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('notlar.txt')],
      });
      await _pumpFiles(tester, ws);

      await _openRowMenu(tester, 'Sil');
      await tester.tap(find.widgetWithText(FilledButton, 'Sil'));
      await tester.pumpAndSettle();

      expect(ws.deleted, ['notlar.txt']);
      expect(find.text('notlar.txt'), findsNothing);
    });

    testWidgets('klasör silme uyarısı içindekilerin de gideceğini söyler',
        (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('belgeler', isDir: true)],
      });
      await _pumpFiles(tester, ws);

      await _openRowMenu(tester, 'Sil');
      expect(find.text('Klasör silinsin mi?'), findsOneWidget);
      expect(
        find.text("'belgeler' ve içindeki her şey silinecek. Bu geri alınamaz."),
        findsOneWidget,
      );
    });
  });

  group('FilesScreen — yükleme hatası', () {
    testWidgets('liste yüklenemezse hata bandı görünür; Yeniden dene toparlar',
        (tester) async {
      final ws = _FakeWorkspace({
        '': [_item('notlar.txt')],
      })..listError = Exception('disk okunamadı');
      await _pumpFiles(tester, ws);

      // Regresyon: hata daha önce LoadErrorBanner'a yazılıyor ama hiç
      // çizilmiyordu; kullanıcı yalnızca boş liste görüyordu.
      expect(find.text('disk okunamadı'), findsOneWidget);
      expect(find.text('Yeniden dene'), findsOneWidget);

      ws.listError = null;
      await tester.tap(find.text('Yeniden dene'));
      await _settle(tester);

      expect(find.text('disk okunamadı'), findsNothing);
      expect(find.text('notlar.txt'), findsOneWidget);
    });
  });

  group('FileEditorScreen', () {
    testWidgets('dosya okunamazsa hatayı gösterir, kaydet/kopyala sunmaz',
        (tester) async {
      await _pumpHome(
        tester,
        _FakeWorkspace({'': []}),
        const FileEditorScreen(path: 'belgeler/a.txt'),
      );

      expect(find.text('a.txt'), findsOneWidget);
      expect(find.text('okunamadı'), findsOneWidget);
      expect(find.byTooltip('Kaydet'), findsNothing);
      expect(find.byTooltip('Kopyala'), findsNothing);
    });
  });
}
