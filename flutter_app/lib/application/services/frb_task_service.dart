import '../../api/mekanzeka_api.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import 'task_service.dart';

/// Production [TaskService] via [MekanApi] → FRB → Rust runtime.
class FrbTaskService implements TaskService {
  @override
  Future<String> submit({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  }) {
    return MekanApi.submitTask(
      entrypoint: entrypoint,
      wasmModuleHash: wasmModuleHash,
      priority: priority,
      timeoutMs: timeoutMs,
      maxRetries: maxRetries,
    );
  }

  @override
  Future<rust.TaskStatusResponse> getStatus(String taskId) {
    return MekanApi.getTaskStatus(taskId);
  }

  @override
  Future<List<rust.TaskStatusResponse>> list({int limit = 50}) {
    return MekanApi.listTasks(limit: limit);
  }

  @override
  Future<String> resubmit(String taskId) {
    return MekanApi.resubmitTask(taskId);
  }

  @override
  Future<bool> cancel(String taskId) => MekanApi.cancelTask(taskId);

  @override
  Future<List<rust.LogRecord>> recentLogs({int limit = 100}) {
    return MekanApi.getRecentLogs(limit: limit);
  }

  @override
  Future<List<rust.LogRecord>> taskLogs(String taskId, {int limit = 50}) {
    return MekanApi.getTaskLogs(taskId, limit: limit);
  }

  @override
  void dispose() {}
}
