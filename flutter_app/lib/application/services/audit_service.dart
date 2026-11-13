import '../../src/rust/api/aetheros.dart' as rust;

/// Audit event listing and chain integrity checks.
///
/// UI must not call [AetherApi] for audit; use this boundary instead.
/// Per-execution audit during an active agent session may still be loaded
/// by [AgentService]; this service covers global / settings / audit view.
abstract class AuditService {
  Future<List<rust.AuditEvent>> listAll();

  Future<List<rust.AuditEvent>> listForExecution(String executionId);

  Future<rust.AuditChainStatus> verifyChain();

  Future<rust.AuditAnchorCheck> verifyAnchor(String anchor);

  void dispose();
}

/// Empty stub for tests and offline UI.
class StubAuditService implements AuditService {
  @override
  Future<List<rust.AuditEvent>> listAll() async => const [];

  @override
  Future<List<rust.AuditEvent>> listForExecution(String executionId) async =>
      const [];

  @override
  Future<rust.AuditChainStatus> verifyChain() async {
    return const rust.AuditChainStatus(
      ok: true,
      verified: 0,
      legacy: 0,
      headHash: '',
    );
  }

  @override
  Future<rust.AuditAnchorCheck> verifyAnchor(String anchor) async {
    return const rust.AuditAnchorCheck(state: 'not_found');
  }

  @override
  void dispose() {}
}
