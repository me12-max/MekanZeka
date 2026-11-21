import '../../api/mekanzeka_api.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import 'wasm_service.dart';

/// Production [WasmService] via [MekanApi] → FRB → Rust runtime.
class FrbWasmService implements WasmService {
  @override
  Future<rust.ModuleUploadResponse> upload({required List<int> bytes}) {
    return MekanApi.uploadWasmModule(bytes: bytes);
  }

  @override
  Future<bool> exists(String hashHex) {
    return MekanApi.checkModuleExists(hashHex);
  }

  @override
  Future<rust.ModuleUploadResponse> compileWat({
    required String name,
    required String watSource,
    required String entrypoint,
    int timeoutMs = 30000,
  }) {
    return MekanApi.compileWatToWasm(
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
    return MekanApi.registerAgentScript(
      name: name,
      wasmModuleHashHex: hashHex,
      entrypoint: entrypoint,
      timeoutMs: timeoutMs,
    );
  }

  @override
  Future<List<String>> listAgentScripts() => MekanApi.listAgentScripts();

  @override
  void dispose() {}
}
