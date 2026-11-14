import 'dart:io';

import 'agent_service.dart' show AgentMessageAttachment;
import '../../api/aetheros_api.dart';
import '../../core/app_error.dart';
import '../../core/app_log.dart';
import '../../core/wasm_inspect.dart';

/// Agent'a araç olarak kaydedilmiş bir WASM eki.
class RegisteredWasmTool {
  const RegisteredWasmTool({
    required this.name,
    required this.entrypoint,
    required this.exports,
    required this.hash,
  });

  /// Agent'ın çağıracağı araç adı.
  final String name;
  final String entrypoint;

  /// Modülün fonksiyon export'ları (bilgi amaçlı).
  final List<String> exports;
  final String hash;
}

/// Bir `.wasm` ekinin kaydı sonucu: başarıda [tool], başarısızlıkta [error].
class WasmAttachmentResult {
  const WasmAttachmentResult.ok(RegisteredWasmTool this.tool)
      : error = null,
        fileName = null;
  const WasmAttachmentResult.failed(String this.fileName, String this.error)
      : tool = null;

  final RegisteredWasmTool? tool;
  final String? fileName;
  final String? error;
}

bool isWasmFileName(String name) => name.toLowerCase().endsWith('.wasm');

typedef ReadBytesFn = Future<List<int>> Function(String path);
typedef UploadWasmFn = Future<String> Function(List<int> bytes);
typedef RegisterScriptFn = Future<void> Function({
  required String name,
  required String hash,
  required String entrypoint,
  required int timeoutMs,
});

/// `.wasm` ekini yükler ve agent aracı olarak kaydeder; böylece agent dosyayı
/// yalnızca metin olarak görmek yerine `wasm_execution` yetkisiyle çalıştırabilir.
class AgentWasmRegistrar {
  AgentWasmRegistrar({
    ReadBytesFn? readBytes,
    UploadWasmFn? upload,
    RegisterScriptFn? register,
    this.timeoutMs = 30000,
  })  : _read = readBytes ?? _defaultRead,
        _upload = upload ?? _defaultUpload,
        _register = register ?? _defaultRegister;

  static Future<List<int>> _defaultRead(String path) => File(path).readAsBytes();

  static Future<String> _defaultUpload(List<int> bytes) async =>
      (await AetherApi.uploadWasmModule(bytes: bytes)).hash;

  static Future<void> _defaultRegister({
    required String name,
    required String hash,
    required String entrypoint,
    required int timeoutMs,
  }) {
    return AetherApi.registerAgentScript(
      name: name,
      wasmModuleHashHex: hash,
      entrypoint: entrypoint,
      timeoutMs: timeoutMs,
    );
  }

  final ReadBytesFn _read;
  final UploadWasmFn _upload;
  final RegisterScriptFn _register;
  final int timeoutMs;

  /// Ek `.wasm` değilse ya da yerel yolu yoksa `null`.
  Future<WasmAttachmentResult?> registerIfWasm(
    AgentMessageAttachment attachment,
  ) async {
    final path = attachment.path;
    if (!isWasmFileName(attachment.name) || path == null || path.isEmpty) {
      return null;
    }
    try {
      final bytes = await _read(path);
      final exports = parseWasmExports(bytes);
      final entrypoint = pickEntrypoint(exports);
      if (entrypoint == null) {
        return WasmAttachmentResult.failed(
          attachment.name,
          'modülde çağrılabilir (fonksiyon) export yok',
        );
      }
      final hash = await _upload(bytes);
      final name = agentScriptNameFor(attachment.name);
      await _register(
        name: name,
        hash: hash,
        entrypoint: entrypoint,
        timeoutMs: timeoutMs,
      );
      return WasmAttachmentResult.ok(
        RegisteredWasmTool(
          name: name,
          entrypoint: entrypoint,
          exports: [for (final e in exports) if (e.isFunction) e.name],
          hash: hash,
        ),
      );
    } catch (e, st) {
      AppLog.warn('WASM eki araç olarak kaydedilemedi: ${attachment.name}', e, st);
      return WasmAttachmentResult.failed(attachment.name, userFacingError(e));
    }
  }

  /// Tüm `.wasm` eklerini sırayla kaydeder.
  Future<List<WasmAttachmentResult>> registerAll(
    Iterable<AgentMessageAttachment> attachments,
  ) async {
    final out = <WasmAttachmentResult>[];
    for (final a in attachments) {
      final r = await registerIfWasm(a);
      if (r != null) out.add(r);
    }
    return out;
  }
}

/// Agent'a giden hedef metnine, kaydedilen/başarısız WASM araçlarını anlatan
/// bölümü ekler. Sonuç yoksa `objective` aynen döner.
String appendWasmToolNotes(String objective, List<WasmAttachmentResult> results) {
  if (results.isEmpty) return objective;
  final buf = StringBuffer(objective.trimRight())
    ..writeln()
    ..writeln()
    ..writeln(kWasmNotesMarker);
  final ok = [for (final r in results) if (r.tool != null) r.tool!];
  final failed = [for (final r in results) if (r.tool == null) r];
  if (ok.isNotEmpty) {
    buf.writeln(
      'Attached WASM modules were uploaded and registered as agent tools. '
      'Call them by tool name (each call runs the entrypoint once, without '
      'arguments; the wasm_execution capability is granted). Do NOT look for '
      'a wasm runtime in the terminal:',
    );
    for (final t in ok) {
      buf.writeln(
        '- tool "${t.name}" (entrypoint: ${t.entrypoint}; '
        'exports: ${t.exports.join(', ')})',
      );
    }
  }
  for (final f in failed) {
    buf
      ..writeln()
      ..write('Note: ${f.fileName} could not be registered as a tool: ${f.error}');
  }
  return buf.toString().trim();
}
