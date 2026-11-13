import '../../src/rust/api/aetheros.dart' as rust;

/// Task submission, listing, and log access.
///
/// UI must not call [AetherApi] for tasks; use this boundary instead.
abstract class TaskService {
  /// Submit a new task. Returns the task id.
  Future<String> submit({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  });

  Future<rust.TaskStatusResponse> getStatus(String taskId);

  Future<List<rust.TaskStatusResponse>> list({int limit = 50});

  /// Re-queue an existing task with a new id (keeps original settings).
  Future<String> resubmit(String taskId);

  /// Cancel a task. `true`: cancelled · `false`: it had already finished.
  Future<bool> cancel(String taskId);

  Future<List<rust.LogRecord>> recentLogs({int limit = 100});

  Future<List<rust.LogRecord>> taskLogs(String taskId, {int limit = 50});

  void dispose();
}

/// In-memory stub for tests and offline UI.
class StubTaskService implements TaskService {
  final List<rust.TaskStatusResponse> _tasks = [];
  final List<rust.LogRecord> _logs = [];
  int _seq = 0;

  @override
  Future<String> submit({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  }) async {
    final id = 'stub-task-${++_seq}';
    final now = DateTime.now().millisecondsSinceEpoch;
    _tasks.insert(
      0,
      rust.TaskStatusResponse(
        taskId: id,
        state: 'Pending',
        createdAt: now,
        updatedAt: now,
        attempts: 0,
      ),
    );
    _logs.insert(
      0,
      rust.LogRecord(
        timestampMs: now,
        level: 'info',
        taskId: id,
        message: 'Submitted $entrypoint',
        eventType: 'task_submitted',
      ),
    );
    return id;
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
    final id = 'stub-task-${++_seq}';
    final now = DateTime.now().millisecondsSinceEpoch;
    _tasks.insert(
      0,
      rust.TaskStatusResponse(
        taskId: id,
        state: 'Pending',
        createdAt: now,
        updatedAt: now,
        attempts: 0,
      ),
    );
    return id;
  }

  @override
  Future<bool> cancel(String taskId) async {
    final i = _tasks.indexWhere((t) => t.taskId == taskId);
    if (i < 0) throw StateError('Task bulunamadı: $taskId');
    final t = _tasks[i];
    if (const {'Completed', 'Failed', 'Cancelled'}.contains(t.state)) {
      return false;
    }
    _tasks[i] = rust.TaskStatusResponse(
      taskId: t.taskId,
      state: 'Cancelled',
      createdAt: t.createdAt,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      attempts: t.attempts,
    );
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
}
