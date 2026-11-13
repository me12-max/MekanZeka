import '../../src/rust/api/aetheros.dart' as rust;

/// WASM module upload, existence check, and WAT compile.
///
/// UI must not call [AetherApi] for modules; use this boundary instead.
abstract class WasmService {
  Future<rust.ModuleUploadResponse> upload({required List<int> bytes});

  Future<bool> exists(String hashHex);

  Future<rust.ModuleUploadResponse> compileWat({
    required String name,
    required String watSource,
    required String entrypoint,
    int timeoutMs = 30000,
  });

  /// Register an uploaded module as a named agent tool (needs the
  /// `wasm_execution` capability to run).
  Future<void> registerAgentScript({
    required String name,
    required String hashHex,
    required String entrypoint,
    int timeoutMs = 30000,
  });

  /// Names of the registered agent tools.
  Future<List<String>> listAgentScripts();

  void dispose();
}

/// In-memory stub for tests and offline UI.
class StubWasmService implements WasmService {
  final Set<String> _hashes = {};
  int _seq = 0;

  @override
  Future<rust.ModuleUploadResponse> upload({required List<int> bytes}) async {
    final hash = 'stub-hash-${++_seq}';
    _hashes.add(hash);
    return rust.ModuleUploadResponse(hash: hash, size: bytes.length);
  }

  @override
  Future<bool> exists(String hashHex) async => _hashes.contains(hashHex);

  @override
  Future<rust.ModuleUploadResponse> compileWat({
    required String name,
    required String watSource,
    required String entrypoint,
    int timeoutMs = 30000,
  }) async {
    final hash = 'stub-wat-${++_seq}';
    _hashes.add(hash);
    return rust.ModuleUploadResponse(hash: hash, size: watSource.length);
  }

  final Map<String, String> _scripts = {};

  @override
  Future<void> registerAgentScript({
    required String name,
    required String hashHex,
    required String entrypoint,
    int timeoutMs = 30000,
  }) async {
    if (!_hashes.contains(hashHex)) {
      throw StateError('Modül bulunamadı: $hashHex');
    }
    _scripts[name] = entrypoint;
  }

  @override
  Future<List<String>> listAgentScripts() async => _scripts.keys.toList();

  @override
  void dispose() {}
}
