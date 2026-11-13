import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import 'remote_service.dart';

/// Production [RemoteService] via [AetherApi] → FRB → Rust runtime.
class FrbRemoteService implements RemoteService {
  @override
  Future<rust.ClusterStatusResponse> clusterStatus() {
    return AetherApi.getClusterStatus();
  }

  @override
  Future<rust.NodeRegistrationResponse> registerNode({
    required String address,
    List<String> capabilities = const ['wasm'],
  }) {
    return AetherApi.registerNode(
      address: address,
      capabilities: capabilities,
    );
  }

  @override
  Future<rust.MetricsSnapshot> metrics() {
    return AetherApi.getMetrics();
  }

  @override
  Future<rust.RuntimeInfo> runtimeInfo() {
    return AetherApi.getRuntimeInfo();
  }

  @override
  Future<bool> isReady() {
    return AetherApi.isReady();
  }

  @override
  void dispose() {}
}
