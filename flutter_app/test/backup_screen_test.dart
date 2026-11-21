import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import 'package:mekanzeka_app/features/settings/presentation/backup_screen.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';

const _exportLabel = 'Yedek oluştur (.mekanzeka)';
const _importLabel = 'Yedekten geri yükle';

/// Dosya seçici / dizin sınırının sahtesi. Gerçek disk G/Ç'si yapmaz
/// (modülsüz yedeklerde WASM dizinine hiç dokunulmaz).
class _FakeIo extends BackupIo {
  _FakeIo({this.picked, this.saveResult = '/sdcard/yedek.mekanzeka'});

  PickedBackup? picked;
  String? saveResult;
  Object? saveError;

  String? savedName;
  String? savedTitle;
  Uint8List? savedBytes;

  @override
  Future<Directory> wasmDir() async => Directory.systemTemp;

  @override
  Future<PickedBackup?> pickBackup() async => picked;

  @override
  Future<String?> saveBackup({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final err = saveError;
    if (err != null) throw err;
    savedTitle = dialogTitle;
    savedName = fileName;
    savedBytes = bytes;
    return saveResult;
  }
}

ServiceLocator _services() => ServiceLocator(
      workspace: StubWorkspaceService(),
      git: StubGitService(),
      agent: StubAgentService(),
      terminal: StubTerminalService(),
      task: StubTaskService(),
      workflow: StubWorkflowService(),
      audit: StubAuditService(),
      remote: StubRemoteService(),
      wasm: StubWasmService(),
    );

Widget _host([BackupIo? io]) => ServiceScope(
      services: _services(),
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BackupScreen(io: io ?? const PlatformBackupIo()),
      ),
    );

bool _enabled(WidgetTester tester, String label) {
  final button = tester.widget<ButtonStyleButton>(
    find
        .ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        )
        .first,
  );
  return button.onPressed != null;
}

Future<void> _tapLabel(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

PickedBackup _jsonBackup(Object manifest, {String name = 'yedek.json'}) =>
    PickedBackup(name, Uint8List.fromList(utf8.encode(jsonEncode(manifest))));

Map<String, dynamic> _readManifest(Uint8List zipBytes) {
  final archive = ZipDecoder().decodeBytes(zipBytes);
  final file = archive.files.firstWhere((f) => f.name == 'manifest.json');
  return jsonDecode(utf8.decode(file.content)) as Map<String, dynamic>;
}

void main() {
  group('BackupScreen — görünüm', () {
    testWidgets('başlık, güvenlik notu ve iki eylem düğmesi görünür',
        (tester) async {
      await tester.pumpWidget(_host());

      expect(find.text('Yedekleme'), findsOneWidget);
      expect(find.text('Güvenli ve taşınabilir yedek'), findsOneWidget);
      // API anahtarlarının yedeğe girmediği kullanıcıya açıkça söylenir.
      expect(
        find.textContaining('API anahtarları hiçbir zaman yedeğe girmez.'),
        findsOneWidget,
      );
      expect(find.text(_exportLabel), findsOneWidget);
      expect(find.text(_importLabel), findsOneWidget);
    });

    testWidgets('başlangıçta düğmeler etkin ve durum mesajı yoktur',
        (tester) async {
      await tester.pumpWidget(_host());

      expect(_enabled(tester, _exportLabel), isTrue);
      expect(_enabled(tester, _importLabel), isTrue);
      expect(find.byType(SelectableText), findsNothing);
    });
  });

  group('BackupScreen — dışa aktarma', () {
    testWidgets('manifest, sürüm ve editör verisi arşive girer; sır girmez',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'script_editor_wat': '(module)',
        'script_editor_json': '{"a":1}',
        // Yedeğe ASLA girmemesi gereken sır benzeri anahtar.
        'api_key_openai': 'sk-SIR-DEGER',
      });
      final io = _FakeIo();
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _exportLabel);

      expect(
        io.savedName,
        matches(RegExp(r'^mekanzeka_backup_\d{8}_\d{4}\.mekanzeka$')),
      );
      expect(io.savedTitle, 'MekanZeka Yedeğini Kaydet');
      expect(
        find.text('Yedek kaydedildi: ${io.savedName}'),
        findsOneWidget,
      );

      final manifest = _readManifest(io.savedBytes!);
      expect(manifest['mekanzeka_backup_version'], 2);
      expect(manifest['format'], 'mekanzeka-zip');
      expect(manifest['wasm_modules'], isEmpty);
      expect(manifest['script_editor'], {
        'wat': '(module)',
        'json': '{"a":1}',
      });
      expect(jsonEncode(manifest), isNot(contains('SIR-DEGER')));

      // İş bitince düğmeler yeniden etkin.
      expect(_enabled(tester, _exportLabel), isTrue);
    });

    testWidgets('geçersiz hash\'li modül yedeğe alınmaz (yol kaçışı)',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'mekanzeka_wasm_modules': [
          jsonEncode({'hash': '../../etc/passwd', 'name': 'kotu'}),
        ],
      });
      final io = _FakeIo();
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _exportLabel);

      final manifest = _readManifest(io.savedBytes!);
      expect(manifest['wasm_modules'], isEmpty);
      final archive = ZipDecoder().decodeBytes(io.savedBytes!);
      expect(archive.files.map((f) => f.name), ['manifest.json']);
    });

    testWidgets('kaydetme iptal edilirse bilgi mesajı gösterilir',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final io = _FakeIo(saveResult: null);
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _exportLabel);

      expect(
        find.text('Yedek oluşturuldu ancak kaydetme iptal edildi.'),
        findsOneWidget,
      );
      expect(_enabled(tester, _exportLabel), isTrue);
    });

    testWidgets('kaydetme hatası kullanıcıya gösterilir', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final io = _FakeIo()..saveError = StateError('disk dolu');
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _exportLabel);

      expect(find.textContaining('disk dolu'), findsOneWidget);
      expect(_enabled(tester, _exportLabel), isTrue);
      expect(_enabled(tester, _importLabel), isTrue);
    });
  });

  group('BackupScreen — içe aktarma', () {
    testWidgets('dosya seçimi iptal edilirse hiçbir şey olmaz', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(_host(_FakeIo(picked: null)));

      await _tapLabel(tester, _importLabel);

      expect(find.byType(SelectableText), findsNothing);
      expect(find.text('Geri Yükleme Onayı'), findsNothing);
      expect(_enabled(tester, _importLabel), isTrue);
    });

    testWidgets('kökü nesne olmayan JSON reddedilir', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(_host(_FakeIo(picked: _jsonBackup([1, 2]))));

      await _tapLabel(tester, _importLabel);

      expect(find.text('Yedek kökü object olmalı.'), findsOneWidget);
      expect(find.text('Geri Yükleme Onayı'), findsNothing);
    });

    testWidgets('desteklenmeyen sürüm reddedilir', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final io = _FakeIo(picked: _jsonBackup({'mekanzeka_backup_version': 99}));
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _importLabel);

      expect(find.text('Desteklenmeyen yedek sürümü: 99'), findsOneWidget);
      expect(find.text('Geri Yükleme Onayı'), findsNothing);
    });

    testWidgets('manifest.json olmayan arşiv reddedilir', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final archive = Archive()..addFile(ArchiveFile('baska.txt', 1, [1]));
      final zip = Uint8List.fromList(ZipEncoder().encode(archive));
      final io = _FakeIo(picked: PickedBackup('yedek.mekanzeka', zip));
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _importLabel);

      expect(find.text('manifest.json bulunamadı.'), findsOneWidget);
    });

    testWidgets('bozuk arşiv hata mesajı gösterir, veriye dokunmaz',
        (tester) async {
      SharedPreferences.setMockInitialValues({'script_editor_wat': 'eski'});
      final io = _FakeIo(
        picked: PickedBackup('yedek.mekanzeka', Uint8List.fromList([1, 2, 3])),
      );
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _importLabel);

      expect(find.byType(SelectableText), findsOneWidget);
      expect(find.text('Geri Yükleme Onayı'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('script_editor_wat'), 'eski');
      expect(_enabled(tester, _importLabel), isTrue);
    });

    testWidgets('onay penceresinde İptal mevcut veriyi korur', (tester) async {
      SharedPreferences.setMockInitialValues({'script_editor_wat': 'eski'});
      final io = _FakeIo(
        picked: _jsonBackup({
          'mekanzeka_backup_version': 1,
          'wasm_modules': <Object>[],
          'script_editor': {'wat': '(yeni)', 'json': '{}'},
        }),
      );
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _importLabel);
      expect(find.text('Geri Yükleme Onayı'), findsOneWidget);

      await _tapLabel(tester, 'İptal');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('script_editor_wat'), 'eski');
      expect(find.byType(SelectableText), findsNothing);
      expect(_enabled(tester, _importLabel), isTrue);
    });

    testWidgets(
        'onaylanınca veriler yazılır; geçersiz hash\'li kayıt atlanır',
        (tester) async {
      SharedPreferences.setMockInitialValues({'script_editor_wat': 'eski'});
      final io = _FakeIo(
        picked: _jsonBackup({
          'mekanzeka_backup_version': 1,
          'wasm_modules': [
            {
              'hash': 'a' * 64,
              'name': 'iyi',
              'binary_path': null,
              'binary_available': false,
            },
            {'hash': '../evil', 'name': 'kotu'},
          ],
          'script_editor': {'wat': '(module)', 'json': '{"k":1}'},
        }),
      );
      await tester.pumpWidget(_host(io));

      await _tapLabel(tester, _importLabel);
      expect(find.textContaining('2 WASM kaydı'), findsOneWidget);

      await _tapLabel(tester, 'Geri Yükle');

      expect(
        find.textContaining(
            'Geri yükleme tamamlandı. 1 modül kaydı, 0 WASM binary'),
        findsOneWidget,
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('script_editor_wat'), '(module)');
      expect(prefs.getString('script_editor_json'), '{"k":1}');

      final saved = prefs.getStringList('mekanzeka_wasm_modules')!;
      expect(saved, hasLength(1));
      final module = jsonDecode(saved.single) as Map<String, dynamic>;
      expect(module['hash'], 'a' * 64);
      expect(module.containsKey('binary_path'), isFalse);
      expect(module.containsKey('binary_available'), isFalse);
      expect(_enabled(tester, _importLabel), isTrue);
    });
  });

  group('isValidModuleHash', () {
    final valid = 'a' * 64;

    test('64 küçük harfli hex kabul edilir', () {
      expect(isValidModuleHash(valid), isTrue);
      expect(isValidModuleHash('0123456789abcdef' * 4), isTrue);
    });

    test('dizin dışına çıkabilecek ya da bozuk değerler reddedilir', () {
      for (final bad in [
        '',
        'a' * 63,
        'a' * 65,
        'A' * 64,
        '../${'a' * 61}',
        '${'a' * 60}/../',
        'g' * 64,
        '$valid\n',
      ]) {
        expect(isValidModuleHash(bad), isFalse, reason: bad);
      }
    });
  });
}
