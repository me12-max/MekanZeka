import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/app_log.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';
import '../../../l10n/app_localizations.dart';

const _backupVersion = 2;
/// Zip backup hard limits (DoS / OOM guard).
const maxBackupBytes = 50 * 1024 * 1024; // 50 MiB (compressed, on disk)
const maxArchiveEntries = 500;
const maxBackupUncompressedBytes = 200 * 1024 * 1024; // 200 MiB total
const maxBackupEntryBytes = 64 * 1024 * 1024; // matches backend WASM limit

/// Modül hash'i: 64 hex karakter (SHA-256). Dosya yolu oluşturmadan önce
/// doğrulanır; `../` içeren sahte hash dizin dışına çıkamaz.
final _hashPattern = RegExp(r'^[0-9a-f]{64}$');
bool isValidModuleHash(String hash) => _hashPattern.hasMatch(hash);

/// Shared with unit tests — rejects oversized / entry-heavy / bomb archives.
///
/// [entrySizes] are the *declared uncompressed* sizes of the archive entries;
/// they are checked before any entry content is inflated.
void validateBackupEnvelope({
  required int byteLength,
  int? entryCount,
  Iterable<int>? entrySizes,
}) {
  if (byteLength > maxBackupBytes) {
    throw FormatException(
      'Yedek çok büyük ($byteLength bayt). Üst sınır: $maxBackupBytes.',
    );
  }
  if (entryCount != null && entryCount > maxArchiveEntries) {
    throw FormatException(
      'Yedekte çok fazla giriş ($entryCount). Üst sınır: $maxArchiveEntries.',
    );
  }
  if (entrySizes != null) {
    var total = 0;
    for (final size in entrySizes) {
      if (size < 0 || size > maxBackupEntryBytes) {
        throw FormatException(
          'Yedekteki bir dosya çok büyük ($size bayt). '
          'Üst sınır: $maxBackupEntryBytes.',
        );
      }
      total += size;
      if (total > maxBackupUncompressedBytes) {
        throw const FormatException(
          'Yedeğin açılmış boyutu izin verilen üst sınırı aşıyor.',
        );
      }
    }
  }
}

/// Kullanıcının seçtiği yedek dosyası.
class PickedBackup {
  const PickedBackup(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Yedek ekranının platform bağımlılıkları (dosya seçici, uygulama dizini)
/// için tek sınır. Testler bunun yerine sahte bir uygulama verir.
abstract class BackupIo {
  const BackupIo();

  /// Önbelleğe alınmış WASM binary'lerinin dizini (yoksa oluşturulur).
  Future<Directory> wasmDir();

  /// Kullanıcıdan bir yedek dosyası seçmesini ister; iptalde `null`.
  Future<PickedBackup?> pickBackup();

  /// Yedeği kaydettirir. Kaydedilen yolu döndürür; iptalde `null`.
  Future<String?> saveBackup({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  });
}

/// Gerçek cihaz uygulaması: `file_picker` + `path_provider`.
class PlatformBackupIo extends BackupIo {
  const PlatformBackupIo();

  @override
  Future<Directory> wasmDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/wasm');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  @override
  Future<PickedBackup?> pickBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['aetheros', 'json'],
      withData: true,
    );
    final file = result?.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return null;
    return PickedBackup(file.name, bytes);
  }

  @override
  Future<String?> saveBackup({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
  }) =>
      FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        bytes: bytes,
      );
}

const _kWasmModules = 'aetheros_wasm_modules';
const _kWat = 'script_editor_wat';
const _kJson = 'script_editor_json';

/// Portable AetherOS backup. Version 2 is a ZIP container with a JSON manifest
/// and actual cached WASM binaries. API keys are deliberately excluded.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key, this.io = const PlatformBackupIo()});

  /// Platform sınırı; testlerde sahtesi verilir.
  final BackupIo io;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;
  String? _message;
  bool _error = false;

  Future<void> _export() async {
    AppLog.breadcrumb('backup.export');
    final saveTitle = context.l10n.backupSaveDialog; // await'lerden önce al
    setState(() { _busy = true; _message = null; });
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawModules = prefs.getStringList(_kWasmModules) ?? const [];
      final dir = await widget.io.wasmDir();
      final archive = Archive();
      final modules = <Map<String, dynamic>>[];

      for (final raw in rawModules) {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final hash = decoded['hash']?.toString() ?? '';
        if (!isValidModuleHash(hash)) continue;
        final binary = File('${dir.path}/$hash.wasm');
        final hasBinary = await binary.exists();
        final path = 'wasm/$hash.wasm';
        if (hasBinary) {
          final bytes = await binary.readAsBytes();
          archive.addFile(ArchiveFile(path, bytes.length, bytes));
        }
        modules.add({
          ...Map<String, dynamic>.from(decoded),
          'binary_path': hasBinary ? path : null,
          'binary_available': hasBinary,
        });
      }

      final manifest = <String, dynamic>{
        'aetheros_backup_version': _backupVersion,
        'format': 'aetheros-zip',
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'wasm_modules': modules,
        'script_editor': {
          'wat': prefs.getString(_kWat) ?? '',
          'json': prefs.getString(_kJson) ?? '',
        },
      };
      final manifestBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));
      archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));
      final bytes = ZipEncoder().encode(archive);
      if (bytes.isEmpty) throw StateError('Yedek arşivi oluşturulamadı.');

      final ts = DateTime.now();
      final name = 'aetheros_backup_${ts.year}${_p(ts.month)}${_p(ts.day)}_${_p(ts.hour)}${_p(ts.minute)}.aetheros';
      final path = await widget.io.saveBackup(
        dialogTitle: saveTitle,
        fileName: name,
        bytes: Uint8List.fromList(bytes),
      );
      if (!mounted) return;
      setState(() {
        _message = path == null ? 'Yedek oluşturuldu ancak kaydetme iptal edildi.' : 'Yedek kaydedildi: $name';
        _error = false;
      });
    } catch (e) {
      if (mounted) setState(() { _message = userFacingError(e, context.l10n); _error = true; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    AppLog.breadcrumb('backup.import');
    setState(() { _busy = true; _message = null; });
    try {
      final picked = await widget.io.pickBackup();
      if (picked == null) return;
      final bytes = picked.bytes;
      validateBackupEnvelope(byteLength: bytes.length);

      Map<String, dynamic> manifest;
      final selectedName = picked.name.toLowerCase();
      Archive? decodedArchive;
      if (selectedName.endsWith('.json')) {
        // Backward-compatible import for v1 JSON backups.
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map<String, dynamic>) throw const FormatException('Yedek kökü object olmalı.');
        manifest = decoded;
      } else {
        decodedArchive = ZipDecoder().decodeBytes(bytes);
        validateBackupEnvelope(
          byteLength: bytes.length,
          entryCount: decodedArchive.length,
          entrySizes: decodedArchive.files.map((f) => f.size),
        );
        final file = _findArchiveFile(decodedArchive, 'manifest.json');
        if (file == null) throw const FormatException('manifest.json bulunamadı.');
        manifest = jsonDecode(utf8.decode(file.content)) as Map<String, dynamic>;
      }

      final version = (manifest['aetheros_backup_version'] as num?)?.toInt();
      if (version == null || version < 1 || version > _backupVersion) {
        throw FormatException('Desteklenmeyen yedek sürümü: $version');
      }
      if (!mounted) return;
      final ok = await _confirmImport(manifest);
      if (ok != true || !mounted) return;

      // await'lerden ÖNCE al: ekran terk edilse bile context kullanılmaz.
      final wasmService = ServiceScope.of(context).wasm;
      final prefs = await SharedPreferences.getInstance();
      final modules = (manifest['wasm_modules'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? const <Map<String, dynamic>>[];
      final savedModules = <String>[];
      final wasmDir = await widget.io.wasmDir();
      int restoredBinaryCount = 0;

      // 1) Önce her şeyi belleğe al ve doğrula (hiçbir yan etki yok).
      //    Başlık boyutuna güvenilmez: açılmış gerçek uzunluk da denetlenir.
      final pending = <({Map<String, dynamic> map, List<int>? wasm})>[];
      var inflatedTotal = 0;
      for (final module in modules) {
        final map = Map<String, dynamic>.from(module);
        final path = map['binary_path']?.toString();
        List<int>? wasm;
        if (decodedArchive != null && path != null) {
          final file = _findArchiveFile(decodedArchive, path);
          if (file != null) {
            wasm = file.content;
            inflatedTotal += wasm.length;
            if (wasm.length > maxBackupEntryBytes ||
                inflatedTotal > maxBackupUncompressedBytes) {
              throw const FormatException(
                'Yedek arşivi izin verilen açılmış boyutu aşıyor.',
              );
            }
          }
        }
        if (wasm == null && !isValidModuleHash(map['hash']?.toString() ?? '')) {
          // Binary'siz kayıtta hash dosya adı olarak kullanılır; geçersizse atla.
          continue;
        }
        pending.add((map: map, wasm: wasm));
      }

      // 2) Yükleme ve yazma. Prefs en sonda, hepsi başarılı olunca güncellenir.
      for (final item in pending) {
        final map = item.map;
        final wasm = item.wasm;
        if (wasm != null) {
          final uploaded = await wasmService.upload(bytes: wasm);
          map['hash'] = uploaded.hash;
          map['size'] = uploaded.size;
          await File('${wasmDir.path}/${uploaded.hash}.wasm')
              .writeAsBytes(wasm, flush: true);
          restoredBinaryCount++;
        }
        map.remove('binary_path');
        map.remove('binary_available');
        savedModules.add(jsonEncode(map));
      }
      await prefs.setStringList(_kWasmModules, savedModules);

      final editor = manifest['script_editor'];
      if (editor is Map) {
        await prefs.setString(_kWat, editor['wat']?.toString() ?? '');
        await prefs.setString(_kJson, editor['json']?.toString() ?? '');
      }

      if (!mounted) return;
      setState(() {
        _message = 'Geri yükleme tamamlandı. ${savedModules.length} modül kaydı, $restoredBinaryCount WASM binary ve editör verileri geri yüklendi. API anahtarları güvenlik nedeniyle aktarılmadı.';
        _error = false;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() { _message = e.message; _error = true; });
    } catch (e) {
      if (mounted) setState(() { _message = userFacingError(e, context.l10n); _error = true; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmImport(Map<String, dynamic> data) {
    final modules = data['wasm_modules'] as List? ?? const [];
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(context.l10n.restoreConfirmTitle),
        content: Text(context.l10n.restoreConfirmBody(modules.length)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.l10n.restore)),
        ],
      ),
    );
  }

  ArchiveFile? _findArchiveFile(Archive archive, String name) {
    for (final file in archive.files) {
      if (file.name == name) return file;
    }
    return null;
  }

  String _p(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {

    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final success =
        isLight ? AetherLightStatus.success : AetherStatus.success;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;

    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.backupTitle,
          style: AetherTypography.uiSubtitle.copyWith(color: t.textPrimary),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: t.panel,
              borderRadius: AetherRadius.cardR,
              border: Border.all(color: t.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.shield_outlined, color: t.accent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.secureBackupTitle,
                      style: AetherTypography.uiLabel.copyWith(
                        color: t.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.backupInfo(context.l10n.backupApiKeysExcluded),
                  style: AetherTypography.uiBody.copyWith(
                    color: t.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.upload_file),
            label: Text(_busy ? 'İşleniyor…' : 'Yedek oluştur (.aetheros)'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.download),
            label: Text(context.l10n.backupImport),
          ),
          if (_message != null) ...[
            const SizedBox(height: 16),
            SelectableText(
              _message!,
              style: AetherTypography.uiBody.copyWith(
                color: _error ? danger : success,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
