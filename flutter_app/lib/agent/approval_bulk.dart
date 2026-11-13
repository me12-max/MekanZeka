import 'agent_models.dart';

/// Toplu onayda otomatik onaylanabilecek rutin risk seviyeleri. `high` ve
/// `critical` (silme, commit, workflow, betik…) HER ZAMAN tek tek insan
/// gözünden geçer.
bool isRoutineRisk(String risk) {
  switch (risk.trim().toLowerCase()) {
    case '':
    case 'low':
    case 'medium':
      return true;
    default:
      return false;
  }
}

List<AgentApproval> pendingApprovals(Iterable<AgentApproval> all) =>
    [for (final a in all) if (a.status == ApprovalStatus.pending) a];

/// "Tümünü onayla" yalnızca bunları kapsar.
List<String> bulkApprovableIds(Iterable<AgentApproval> all) => [
      for (final a in pendingApprovals(all))
        if (isRoutineRisk(a.risk)) a.id,
    ];

/// "Tümünü reddet" her bekleyeni kapsar (reddetmek her zaman güvenlidir).
List<String> bulkRejectableIds(Iterable<AgentApproval> all) =>
    [for (final a in pendingApprovals(all)) a.id];
