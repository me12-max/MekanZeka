import '../../api/mekanzeka_api.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import 'audit_service.dart';

/// Production [AuditService] via [MekanApi] → FRB → Rust runtime.
class FrbAuditService implements AuditService {
  @override
  Future<List<rust.AuditEvent>> listAll() {
    return MekanApi.listAllAuditEvents();
  }

  @override
  Future<List<rust.AuditEvent>> listForExecution(String executionId) {
    return MekanApi.listAuditEvents(executionId);
  }

  @override
  Future<rust.AuditChainStatus> verifyChain() {
    return MekanApi.verifyAuditChain();
  }

  @override
  Future<rust.AuditAnchorCheck> verifyAnchor(String anchor) {
    return MekanApi.verifyAuditAnchor(anchor);
  }

  @override
  void dispose() {}
}
