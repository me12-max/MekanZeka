import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_state.dart';
import 'application.dart';
import 'services/agent_service.dart';
import 'services/audit_service.dart';
import 'services/git_service.dart';
import 'services/remote_service.dart';
import 'services/service_locator.dart';
import 'services/task_service.dart';
import 'services/terminal_service.dart';
import 'services/wasm_service.dart';
import 'services/workflow_service.dart';
import 'services/workspace_service.dart';

/// `main()` içinde override edilir:
/// `ProviderScope(overrides: [applicationProvider.overrideWithValue(app)])`
final applicationProvider = Provider<AetherApplication>(
  (ref) => throw UnimplementedError('applicationProvider override edilmeli'),
);

/// Workbench uygulama durumu — tek kaynak [AetherApplication.state].
///
/// Kullanım: `ref.watch(appStateProvider.select((s) => s.git))`
final appStateProvider =
    NotifierProvider<AppStateNotifier, AppState>(AppStateNotifier.new);

class AppStateNotifier extends Notifier<AppState> {
  @override
  AppState build() {
    final app = ref.watch(applicationProvider);
    void onChange(AppState s) => state = s;
    app.addListener(onChange);
    ref.onDispose(() => app.removeListener(onChange));
    return app.state;
  }
}

/// Domain servisleri — UI [ServiceScope] veya bu provider'lar üzerinden erişir.
/// Doğrudan [AetherApi] yok.
final servicesProvider = Provider<ServiceLocator>(
  (ref) => ref.watch(applicationProvider).services,
);

final workspaceServiceProvider =
    Provider<WorkspaceService>((ref) => ref.watch(servicesProvider).workspace);
final gitServiceProvider =
    Provider<GitService>((ref) => ref.watch(servicesProvider).git);
final agentServiceProvider =
    Provider<AgentService>((ref) => ref.watch(servicesProvider).agent);
final terminalServiceProvider =
    Provider<TerminalService>((ref) => ref.watch(servicesProvider).terminal);
final taskServiceProvider =
    Provider<TaskService>((ref) => ref.watch(servicesProvider).task);
final workflowServiceProvider =
    Provider<WorkflowService>((ref) => ref.watch(servicesProvider).workflow);
final auditServiceProvider =
    Provider<AuditService>((ref) => ref.watch(servicesProvider).audit);
final remoteServiceProvider =
    Provider<RemoteService>((ref) => ref.watch(servicesProvider).remote);
final wasmServiceProvider =
    Provider<WasmService>((ref) => ref.watch(servicesProvider).wasm);
