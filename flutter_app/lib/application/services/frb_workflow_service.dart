import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import 'workflow_service.dart';

/// Production [WorkflowService] via [AetherApi] → FRB → Rust runtime.
class FrbWorkflowService implements WorkflowService {
  @override
  Future<rust.WorkflowStartResponse> start({
    required String name,
    List<rust.WorkflowStepRequest> steps = const [],
  }) {
    return AetherApi.startWorkflow(name: name, steps: steps);
  }

  @override
  Future<rust.WorkflowStatusResponse> getStatus(String workflowId) {
    return AetherApi.getWorkflowStatus(workflowId);
  }

  @override
  Future<List<rust.WorkflowStatusResponse>> list({int limit = 50}) {
    return AetherApi.listWorkflows(limit: limit);
  }

  @override
  void dispose() {}
}
