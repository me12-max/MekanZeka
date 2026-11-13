import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import 'wasm_service.dart';

/// Production [WasmService] via [AetherApi] → FRB → Rust runtime.
class FrbWasmService implements WasmService {
  @override
  Future<rust.ModuleUploadResponse> upload({required List<int> bytes}) {
    return AetherApi.uploadWasmModule(bytes: bytes);
  }

  @override
  Future<bool> exists(String hashHex) {
    return AetherApi.checkModuleExists(hashHex);
  }

  @override
  Future<rust.ModuleUploadResponse> compileWat({
    required String name,
    required String watSource,
    required String entrypoint,
    int timeoutMs = 30000,
  }) {
    return AetherApi.compileWatToWasm(
      name: name,
      watSource: watSource,
      entrypoint: entrypoint,
      timeoutMs: timeoutMs,
    );
  }

  @override
  Future<void> registerAgentScript({
    required String name,
    required String hashHex,
    required String entrypoint,
    int timeoutMs = 30000,
  }) {
    return AetherApi.registerAgentScript(
      name: name,
      wasmModuleHashHex: hashHex,
      entrypoint: entrypoint,
      timeoutMs: timeoutMs,
    );
  }

  @override
  Future<List<String>> listAgentScripts() => AetherApi.listAgentScripts();

  @override
  void dispose() {}
}
