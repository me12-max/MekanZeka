import '../../api/mekanzeka_api.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import 'workflow_service.dart';

/// Production [WorkflowService] via [MekanApi] → FRB → Rust runtime.
class FrbWorkflowService implements WorkflowService {
  @override
  Future<rust.WorkflowStartResponse> start({
    required String name,
    List<rust.WorkflowStepRequest> steps = const [],
  }) {
    return MekanApi.startWorkflow(name: name, steps: steps);
  }

  @override
  Future<rust.WorkflowStatusResponse> getStatus(String workflowId) {
    return MekanApi.getWorkflowStatus(workflowId);
  }

  @override
  Future<List<rust.WorkflowStatusResponse>> list({int limit = 50}) {
    return MekanApi.listWorkflows(limit: limit);
  }

  @override
  void dispose() {}
}
