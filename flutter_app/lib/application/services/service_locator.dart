import 'agent_service.dart';
import 'audit_service.dart';
import 'git_service.dart';
import 'remote_service.dart';
import 'task_service.dart';
import 'terminal_service.dart';
import 'wasm_service.dart';
import 'workflow_service.dart';
import 'workspace_service.dart';

/// Typed service access — no dynamic / string-key lookups.
///
/// Composition root: [AetherApplication]. UI layers reach Rust only through
/// these boundaries; they must not import [AetherApi] directly.
class ServiceLocator {
  const ServiceLocator({
    required this.workspace,
    required this.git,
    required this.agent,
    required this.terminal,
    required this.task,
    required this.workflow,
    required this.audit,
    required this.remote,
    required this.wasm,
  });

  final WorkspaceService workspace;
  final GitService git;
  final AgentService agent;
  final TerminalService terminal;
  final TaskService task;
  final WorkflowService workflow;
  final AuditService audit;
  final RemoteService remote;
  final WasmService wasm;


  void dispose() {
    workspace.dispose();
    git.dispose();
    agent.dispose();
    terminal.dispose();
    task.dispose();
    workflow.dispose();
    audit.dispose();
    remote.dispose();
    wasm.dispose();
  }
}
