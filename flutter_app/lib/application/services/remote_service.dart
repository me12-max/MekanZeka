import '../../src/rust/api/aetheros.dart' as rust;

/// Cluster status, node registration, and runtime metrics.
///
/// UI must not call [AetherApi] for remote/cluster; use this boundary instead.
abstract class RemoteService {
  Future<rust.ClusterStatusResponse> clusterStatus();

  Future<rust.NodeRegistrationResponse> registerNode({
    required String address,
    List<String> capabilities = const ['wasm'],
  });

  Future<rust.MetricsSnapshot> metrics();

  Future<rust.RuntimeInfo> runtimeInfo();

  Future<bool> isReady();

  void dispose();
}

/// Static stub for tests and offline UI.
class StubRemoteService implements RemoteService {
  @override
  Future<rust.ClusterStatusResponse> clusterStatus() async {
    return const rust.ClusterStatusResponse(
      health: 'Healthy',
      total: 1,
      healthy: 1,
      hasQuorum: true,
      leader: 'local',
      nodes: [
        rust.ClusterNode(
          nodeId: 'local',
          address: '127.0.0.1',
          healthy: true,
          capabilities: ['wasm'],
          cpuPercent: 0,
          memoryMb: 0,
          activeExecutions: 0,
        ),
      ],
    );
  }

  @override
  Future<rust.NodeRegistrationResponse> registerNode({
    required String address,
    List<String> capabilities = const ['wasm'],
  }) async {
    return rust.NodeRegistrationResponse(
      nodeId: 'stub-node',
      address: address,
      status: 'registered',
    );
  }

  @override
  Future<rust.MetricsSnapshot> metrics() async {
    return const rust.MetricsSnapshot(
      activeWorkers: 0,
      queuedTasks: 0,
      completedTasks: 0,
      failedTasks: 0,
      retriedTasks: 0,
    );
  }

  @override
  Future<rust.RuntimeInfo> runtimeInfo() async {
    return const rust.RuntimeInfo(
      version: 'stub',
      isRunning: true,
      backend: 'stub',
      workerCount: 0,
    );
  }

  @override
  Future<bool> isReady() async => true;

  @override
  void dispose() {}
}
