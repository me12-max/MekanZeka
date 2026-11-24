part of 'agent_panel.dart';

// ── Approvals ────────────────────────────────────────────────────────────────

class _ApprovalsPane extends StatelessWidget {
  const _ApprovalsPane({
    required this.session,
    required this.onApprove,
    required this.onReject,
  });

  final AgentSessionState session;
  final ValueChanged<String> onApprove;
  final ValueChanged<String> onReject;

  @override
  Widget build(BuildContext context) {

    final t = MekanThemeTokens.of(context);
    final items = session.approvals;
    if (items.isEmpty) {
      return Center(
        child: Text(
          context.l10n.noPendingApprovals,
          style: MekanTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
      );
    }

    final rejectable = bulkRejectableIds(items);
    final approvable = bulkApprovableIds(items);
    final showBulk = rejectable.length >= 2;
    final offset = showBulk ? 1 : 0;

    return ListView.builder(
      padding: const EdgeInsets.all(MekanSpacing.sm),
      itemCount: items.length + offset,
      itemBuilder: (_, index) {
        if (showBulk && index == 0) {
          return _BulkBar(
            approvable: approvable.length,
            blocked: rejectable.length - approvable.length,
            onApproveAll: approvable.isEmpty
                ? null
                : () => approvable.forEach(onApprove),
            onRejectAll: () => rejectable.forEach(onReject),
          );
        }
        final i = index - offset;
        final a = items[i];
        return _ApprovalCard(
          approval: a,
          onApprove: a.status == ApprovalStatus.pending
              ? () => onApprove(a.id)
              : null,
          onReject: a.status == ApprovalStatus.pending
              ? () => onReject(a.id)
              : null,
        );
      },
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({
    required this.approval,
    this.onApprove,
    this.onReject,
  });

  final AgentApproval approval;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final warning = isLight ? MekanLightStatus.warning : MekanStatus.warning;
    final danger = isLight ? MekanLightStatus.danger : MekanStatus.danger;
    final success = isLight ? MekanLightStatus.success : MekanStatus.success;

    final riskColor = switch (approval.risk.toLowerCase()) {
      'high' || 'critical' => danger,
      'medium' => warning,
      _ => t.textSecondary,
    };

    final statusColor = switch (approval.status) {
      ApprovalStatus.pending => warning,
      ApprovalStatus.approved => success,
      ApprovalStatus.rejected => danger,
      ApprovalStatus.expired => t.textTertiary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: MekanRadius.cardR,
        border: Border.all(
          color: approval.status == ApprovalStatus.pending
              ? warning.withOpacity(0.5)
              : t.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: statusColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  approval.title,
                  style: MekanTypography.uiLabel.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                switch (approval.status) {
                  ApprovalStatus.pending => context.l10n.statusWaiting,
                  ApprovalStatus.approved => context.l10n.approved,
                  ApprovalStatus.rejected => context.l10n.approvalRejected,
                  ApprovalStatus.expired => context.l10n.expired,
                },
                style: MekanTypography.uiMicro.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            approval.description,
            style: MekanTypography.uiBody.copyWith(color: t.textSecondary),
          ),
          if (approval.risk.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  context.l10n.riskPrefix,
                  style: MekanTypography.uiCaption
                      .copyWith(color: t.textTertiary),
                ),
                Text(
                  approval.risk,
                  style: MekanTypography.uiCaption.copyWith(
                    color: riskColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
          if (onApprove != null || onReject != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (onReject != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onReject,
                      child: Text(context.l10n.reject),
                    ),
                  ),
                if (onReject != null && onApprove != null)
                  const SizedBox(width: 8),
                if (onApprove != null)
                  Expanded(
                    child: FilledButton(
                      onPressed: onApprove,
                      child: Text(context.l10n.approve),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Composer ─────────────────────────────────────────────────────────────────


// ── Capability strip ─────────────────────────────────────────────────────────


/// Toplu işlem çubuğu. Yüksek/kritik riskli bekleyenler "onayla"ya DAHİL
/// DEĞİLDİR; tek tek incelenir. Reddetmek her zaman toplu yapılabilir.
class _BulkBar extends StatelessWidget {
  const _BulkBar({
    required this.approvable,
    required this.blocked,
    required this.onApproveAll,
    required this.onRejectAll,
  });

  final int approvable;
  final int blocked;
  final VoidCallback? onApproveAll;
  final VoidCallback onRejectAll;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.elevated,
        borderRadius: MekanRadius.cardR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: onApproveAll,
                  child: Text(context.l10n.approveRoutine(approvable)),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onRejectAll,
                child: Text(context.l10n.rejectAll),
              ),
            ],
          ),
          if (blocked > 0) ...[
            const SizedBox(height: 6),
            Text(
              context.l10n.highRiskExcluded(blocked),
              style: MekanTypography.uiCaption
                  .copyWith(color: t.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}
