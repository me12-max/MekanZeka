import '../../api/mekanzeka_api.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import 'remote_service.dart';

/// Production [RemoteService] via [MekanApi] → FRB → Rust runtime.
class FrbRemoteService implements RemoteService {
  @override
  Future<rust.ClusterStatusResponse> clusterStatus() {
    return MekanApi.getClusterStatus();
  }

  @override
  Future<rust.NodeRegistrationResponse> registerNode({
    required String address,
    List<String> capabilities = const ['wasm'],
  }) {
    return MekanApi.registerNode(
      address: address,
      capabilities: capabilities,
    );
  }

  @override
  Future<rust.MetricsSnapshot> metrics() {
    return MekanApi.getMetrics();
  }

  @override
  Future<rust.RuntimeInfo> runtimeInfo() {
    return MekanApi.getRuntimeInfo();
  }

  @override
  Future<bool> isReady() {
    return MekanApi.isReady();
  }

  @override
  void dispose() {}
}
