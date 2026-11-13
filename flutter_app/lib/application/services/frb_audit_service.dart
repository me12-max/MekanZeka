import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import 'audit_service.dart';

/// Production [AuditService] via [AetherApi] → FRB → Rust runtime.
class FrbAuditService implements AuditService {
  @override
  Future<List<rust.AuditEvent>> listAll() {
    return AetherApi.listAllAuditEvents();
  }

  @override
  Future<List<rust.AuditEvent>> listForExecution(String executionId) {
    return AetherApi.listAuditEvents(executionId);
  }

  @override
  Future<rust.AuditChainStatus> verifyChain() {
    return AetherApi.verifyAuditChain();
  }

  @override
  Future<rust.AuditAnchorCheck> verifyAnchor(String anchor) {
    return AetherApi.verifyAuditAnchor(anchor);
  }

  @override
  void dispose() {}
}
