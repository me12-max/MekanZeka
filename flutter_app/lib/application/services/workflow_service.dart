import '../../src/rust/api/mekanzeka.dart' as rust;

/// Workflow start, status, and listing.
///
/// UI must not call [MekanApi] for workflows; use this boundary instead.
abstract class WorkflowService {
  Future<rust.WorkflowStartResponse> start({
    required String name,
    List<rust.WorkflowStepRequest> steps = const [],
  });

  Future<rust.WorkflowStatusResponse> getStatus(String workflowId);

  Future<List<rust.WorkflowStatusResponse>> list({int limit = 50});

  void dispose();
}

/// In-memory stub for tests and offline UI.
class StubWorkflowService implements WorkflowService {
  final List<rust.WorkflowStatusResponse> _items = [];
  int _seq = 0;

  @override
  Future<rust.WorkflowStartResponse> start({
    required String name,
    List<rust.WorkflowStepRequest> steps = const [],
  }) async {
    final id = 'stub-wf-${++_seq}';
    final now = DateTime.now().millisecondsSinceEpoch;
    _items.insert(
      0,
      rust.WorkflowStatusResponse(
        workflowId: id,
        name: name,
        status: 'running',
        startedAt: now,
      ),
    );
    return rust.WorkflowStartResponse(
      workflowId: id,
      name: name,
      status: 'running',
    );
  }

  @override
  Future<rust.WorkflowStatusResponse> getStatus(String workflowId) async {
    return _items.firstWhere(
      (w) => w.workflowId == workflowId,
      orElse: () => rust.WorkflowStatusResponse(
        workflowId: workflowId,
        name: '',
        status: 'unknown',
        startedAt: 0,
      ),
    );
  }

  @override
  Future<List<rust.WorkflowStatusResponse>> list({int limit = 50}) async {
    return _items.take(limit).toList();
  }

  @override
  void dispose() {}
}
