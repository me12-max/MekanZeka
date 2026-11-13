// ============================================================
// flutter_app/lib/screens/wasm_module_screen.dart
// Sprint 3 — WASM modül yükleyici + modül listesi
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import '../../../application/service_scope.dart';
import '../../tasks/presentation/submit_task_screen.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';

import '../../../core/app_log.dart';
import '../../../core/wasm_inspect.dart';
import 'register_agent_tool_dialog.dart';
import '../../../ui/widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';

part 'wasm_module_model.dart';
part 'wasm_module_card.dart';

// ── Model ─────────────────────────────────────────────────

class WasmModuleScreen extends StatefulWidget {
  const WasmModuleScreen({super.key, this.embedded = false});

  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;
  @override
  State<WasmModuleScreen> createState() => _WasmModuleScreenState();
}

class _WasmModuleScreenState extends State<WasmModuleScreen> {
  List<WasmModule> _modules = [];
  bool _uploading = false;
  String? _uploadError;

  @override
  void initState() {
    super.initState();
    _loadFromPrefs();
  }

  // ── Persistence ──────────────────────────────────────

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_prefsKey) ?? [];
      if (!mounted) return;
      final wasm = ServiceScope.of(context).wasm;
      final modules = <WasmModule>[];
      var pruned = false;
      for (final rawEntry in raw) {
        final WasmModule module;
        try {
          module = WasmModule.fromJson(
              jsonDecode(rawEntry) as Map<String, dynamic>);
        } catch (e, st) {
          AppLog.warn('Bozuk modül kaydı atlandı', e, st);
          continue;
        }
        try {
          if (await wasm.exists(module.hash) ||
              await _hasLocalBinary(module.hash)) {
            modules.add(module);
          } else {
            pruned = true; // runtime'da da yerelde de yok: gerçekten kayıp
          }
        } catch (e, st) {
          // Köprü geçici hata verdi: kaydı silme.
          AppLog.warn('Modül doğrulanamadı, korunuyor', e, st);
          modules.add(module);
        }
      }
      modules.sort((a, b) => b.uploadedAt.compareTo(a.uploadedAt));
      if (!mounted) return;
      setState(() => _modules = modules);
      if (pruned) await _saveToPrefs();
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadError = 'Modül listesi yüklenemedi: $e');
    }
  }

  Future<Directory> _binaryDir() async {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/wasm');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static final _hashRe = RegExp(r'^[0-9a-f]{64}$');

  Future<bool> _hasLocalBinary(String hash) async =>
      _hashRe.hasMatch(hash) && await (await _binaryFile(hash)).exists();

  Future<File> _binaryFile(String hash) async {
    // Dosya adı olarak kullanılır: yalnızca 64 hex hash kabul edilir.
    if (!_hashRe.hasMatch(hash)) throw ArgumentError.value(hash, 'hash');
    return File('${(await _binaryDir()).path}/$hash.wasm');
  }

  Future<void> _saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsKey,
      _modules.map((m) => jsonEncode(m.toJson())).toList(),
    );
  }

  // ── Yükleme ───────────────────────────────────────────

  Future<void> _pickAndUpload() async {
    setState(() { _uploading = true; _uploadError = null; });
    try {
      final wasm = ServiceScope.of(context).wasm; // await'ten önce al
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wasm'],
        withData: true,
      );

      if (result == null || result.files.single.bytes == null) {
        if (mounted) setState(() => _uploading = false);
        return;
      }

      final file  = result.files.single;
      final bytes = file.bytes!.toList();

      final response = await wasm.upload(bytes: bytes);

      final module = WasmModule(
        hash:       response.hash,
        size:       response.size,
        filename:   file.name,
        uploadedAt: DateTime.now().millisecondsSinceEpoch,
      );
      // Keep a local binary cache so a backup can restore the actual WASM.
      await (await _binaryFile(module.hash)).writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      setState(() {
        // Aynı hash varsa üzerine yaz
        _modules.removeWhere((m) => m.hash == module.hash);
        _modules.insert(0, module);
      });
      await _saveToPrefs();

      if (mounted) _showSuccess(module);
    } catch (e) {
      if (mounted) setState(() => _uploadError = userFacingError(e, context.l10n));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteModule(WasmModule m) async {
    if (!mounted) return;
    setState(() => _modules.remove(m));
    try {
      final binary = await _binaryFile(m.hash);
      if (await binary.exists()) await binary.delete();
      await _saveToPrefs();
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadError = 'Modül listesi kaydedilemedi: $e');
    }
  }

  void _copyHash(String hash) {
    Clipboard.setData(ClipboardData(text: hash));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.wasmHashCopied),
      backgroundColor: AetherAccent.primary,
      duration: Duration(seconds: 1),
    ));
  }

  void _showSuccess(WasmModule m) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.l10n.moduleUploaded(m.filename, _kb(m.size))),
      backgroundColor: AetherStatus.success,
      duration: const Duration(seconds: 3),
    ));
  }

  // ── Build ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: AetherThemeTokens.of(context).canvas,
        title: Text(context.l10n.wasmModulesTitle,
            style: TextStyle()),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline, color: AetherAdaptive.tertiary, size: 20),
            onPressed: _showHelp,
          ),
        ],
      ),
      body: Column(children: [
        // ── Yükle butonu ────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AetherAccent.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _uploading ? null : _pickAndUpload,
              icon: _uploading
                  ? SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AetherThemeTokens.of(context).onAccent))
                  : const Icon(Icons.upload_file),
              label: Text(
                _uploading ? context.l10n.loading : context.l10n.wasmPickFile,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),

        // ── Hata ────────────────────────────────────
        if (_uploadError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AetherStatus.danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: AetherStatus.danger.withOpacity(0.3)),
              ),
              child: Text(_uploadError!,
                  style: const TextStyle(
                      color: AetherStatus.danger, fontSize: 12)),
            ),
          ),

        const SizedBox(height: 12),

        // ── Modül listesi ────────────────────────────
        Expanded(
          child: _modules.isEmpty
              ? AetherEmptyView(
                  icon: Icons.cloud_upload_outlined,
                  message:
                      context.l10n.noWasmModules,
                  actionLabel: context.l10n.chooseFile,
                  onAction: _pickAndUpload,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: _modules.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _ModuleCard(
                    module: _modules[i],
                    onCopyHash: () => _copyHash(_modules[i].hash),
                    onDelete: () => _confirmDelete(_modules[i]),
                    onSubmitTask: () => _goSubmit(_modules[i]),
                    onRegisterTool: () => _registerAgentTool(_modules[i]),
                  ),
                ),
        ),
      ]),
    );
  }

  /// Yüklü modülü agent'ların çağırabileceği isimli araç olarak kaydet.
  Future<void> _registerAgentTool(WasmModule m) async {
    // Yerel ikili önbellek varsa export'lardan giriş noktası önerilir.
    var exports = <String>[];
    var entry = 'main';
    try {
      final file = await _binaryFile(m.hash);
      if (await file.exists()) {
        final parsed = parseWasmExports(await file.readAsBytes());
        exports = [for (final e in parsed) if (e.isFunction) e.name];
        entry = pickEntrypoint(parsed) ?? entry;
      }
    } catch (e, st) {
      AppLog.warn('WASM export okunamadı: ${m.filename}', e, st);
    }
    if (!mounted) return;
    final choice = await showRegisterAgentToolDialog(
      context,
      initialName: agentScriptNameFor(m.filename),
      initialEntrypoint: entry,
      exports: exports,
    );
    if (choice == null || !mounted) return;
    try {
      await ServiceScope.of(context).wasm.registerAgentScript(
            name: choice.name,
            hashHex: m.hash,
            entrypoint: choice.entrypoint,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.registeredAsAgentTool(choice.name)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.registerFailed(userFacingError(e, context.l10n)))),
      );
    }
  }

  void _goSubmit(WasmModule m) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SubmitTaskScreen(prefilledHash: m.hash),
      ),
    );
  }

  Future<void> _confirmDelete(WasmModule m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AetherThemeTokens.of(context).panel,
        title: Text(context.l10n.wasmDeleteModule,
            style: TextStyle()),
        content: Text(
          context.l10n.deleteModuleConfirm(m.filename),
          style: const TextStyle(color: AetherAdaptive.secondary),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.cancel,
                  style: TextStyle(color: AetherAdaptive.tertiary))),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.delete,
                  style: TextStyle(color: AetherStatus.danger))),
        ],
      ),
    );
    if (ok == true) _deleteModule(m);
  }

  void _showHelp() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AetherThemeTokens.of(context).panel,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 4,
              decoration: BoxDecoration(
                  color: AetherAdaptive.hairline,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 20),
          Text(context.l10n.wasmUsage,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          ...[
            ('1', context.l10n.wasmPickAndUpload),
            ('2', 'Modül hash\'ini kopyala veya "Task Gönder" butonuna bas'),
            ('3', context.l10n.wasmTaskHashFills),
            ('4', context.l10n.wasmEntrypointHint),
          ].map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 22, height: 22,
                decoration: BoxDecoration(
                  color: AetherAccent.primary.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: Center(child: Text(item.$1,
                    style: const TextStyle(
                        color: AetherAccent.primary, fontSize: 11,
                        fontWeight: FontWeight.bold))),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(item.$2,
                  style: const TextStyle(color: AetherAdaptive.secondary, fontSize: 13))),
            ]),
          )),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  String _kb(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(2)}MB';
  }
}

// ── Modül kartı ───────────────────────────────────────────
