import 'package:mekanzeka_app/application/services/task_service.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;

/// Controllable in-memory [TaskService] for critical-path smoke tests.
///
/// Supports explicit state transitions (Queued → Executing → Failed / Completed)
/// so fail → retry / cancel flows can be asserted without FRB.
class FakeTaskService implements TaskService {
  final List<rust.TaskStatusResponse> _tasks = [];
  final List<rust.LogRecord> _logs = [];
  final Map<String, _TaskMeta> _meta = {};
  int _seq = 0;

  @override
  Future<String> submit({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  }) async {
    final id = 'fake-task-${++_seq}';
    final now = DateTime.now().millisecondsSinceEpoch;
    _meta[id] = _TaskMeta(
      entrypoint: entrypoint,
      wasmModuleHash: wasmModuleHash,
      priority: priority,
      timeoutMs: timeoutMs,
      maxRetries: maxRetries,
    );
    _tasks.insert(
      0,
      rust.TaskStatusResponse(
        taskId: id,
        state: 'Queued',
        createdAt: now,
        updatedAt: now,
        attempts: 0,
      ),
    );
    _log(id, 'info', 'submitted $entrypoint hash=$wasmModuleHash', 'task_submitted');
    return id;
  }

  /// Force a task into [state] (test driver).
  void setState(String taskId, String state, {int? attempts}) {
    final i = _tasks.indexWhere((t) => t.taskId == taskId);
    if (i < 0) throw StateError('unknown task $taskId');
    final t = _tasks[i];
    _tasks[i] = rust.TaskStatusResponse(
      taskId: t.taskId,
      state: state,
      createdAt: t.createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      attempts: attempts ?? t.attempts,
    );
    _log(taskId, state == 'Failed' ? 'error' : 'info', 'state=$state', 'task_state');
  }

  @override
  Future<rust.TaskStatusResponse> getStatus(String taskId) async {
    return _tasks.firstWhere(
      (t) => t.taskId == taskId,
      orElse: () => rust.TaskStatusResponse(
        taskId: taskId,
        state: 'Unknown',
        createdAt: 0,
        updatedAt: 0,
        attempts: 0,
      ),
    );
  }

  @override
  Future<List<rust.TaskStatusResponse>> list({int limit = 50}) async {
    return _tasks.take(limit).toList();
  }

  @override
  Future<String> resubmit(String taskId) async {
    final meta = _meta[taskId];
    if (meta == null) throw StateError('cannot resubmit unknown $taskId');
    return submit(
      entrypoint: meta.entrypoint,
      wasmModuleHash: meta.wasmModuleHash,
      priority: meta.priority,
      timeoutMs: meta.timeoutMs,
      maxRetries: meta.maxRetries,
    );
  }

  @override
  Future<bool> cancel(String taskId) async {
    final i = _tasks.indexWhere((t) => t.taskId == taskId);
    if (i < 0) throw StateError('Task bulunamadı: $taskId');
    final t = _tasks[i];
    if (const {'Completed', 'Failed', 'Cancelled'}.contains(t.state)) {
      return false;
    }
    setState(taskId, 'Cancelled');
    return true;
  }

  @override
  Future<List<rust.LogRecord>> recentLogs({int limit = 100}) async {
    return _logs.take(limit).toList();
  }

  @override
  Future<List<rust.LogRecord>> taskLogs(String taskId, {int limit = 50}) async {
    return _logs.where((l) => l.taskId == taskId).take(limit).toList();
  }

  @override
  void dispose() {}

  void _log(String taskId, String level, String message, String eventType) {
    _logs.insert(
      0,
      rust.LogRecord(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        level: level,
        taskId: taskId,
        message: message,
        eventType: eventType,
      ),
    );
  }
}

class _TaskMeta {
  _TaskMeta({
    required this.entrypoint,
    required this.wasmModuleHash,
    required this.priority,
    required this.timeoutMs,
    required this.maxRetries,
  });
  final String entrypoint;
  final String wasmModuleHash;
  final String priority;
  final int timeoutMs;
  final int maxRetries;
}
