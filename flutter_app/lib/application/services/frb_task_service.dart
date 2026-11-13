import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import 'task_service.dart';

/// Production [TaskService] via [AetherApi] → FRB → Rust runtime.
class FrbTaskService implements TaskService {
  @override
  Future<String> submit({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  }) {
    return AetherApi.submitTask(
      entrypoint: entrypoint,
      wasmModuleHash: wasmModuleHash,
      priority: priority,
      timeoutMs: timeoutMs,
      maxRetries: maxRetries,
    );
  }

  @override
  Future<rust.TaskStatusResponse> getStatus(String taskId) {
    return AetherApi.getTaskStatus(taskId);
  }

  @override
  Future<List<rust.TaskStatusResponse>> list({int limit = 50}) {
    return AetherApi.listTasks(limit: limit);
  }

  @override
  Future<String> resubmit(String taskId) {
    return AetherApi.resubmitTask(taskId);
  }

  @override
  Future<bool> cancel(String taskId) => AetherApi.cancelTask(taskId);

  @override
  Future<List<rust.LogRecord>> recentLogs({int limit = 100}) {
    return AetherApi.getRecentLogs(limit: limit);
  }

  @override
  Future<List<rust.LogRecord>> taskLogs(String taskId, {int limit = 50}) {
    return AetherApi.getTaskLogs(taskId, limit: limit);
  }

  @override
  void dispose() {}
}
