part of 'agent_panel.dart';

// ── Plan (task steps) ────────────────────────────────────────────────────────

class _PlanPane extends StatelessWidget {
  const _PlanPane({required this.session});
  final AgentSessionState session;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    if (session.tasks.isEmpty && session.activity.isEmpty) {
      return Center(
        child: Text(
          context.l10n.planEmpty,
          style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(AetherSpacing.sm),
      children: [
        if (session.tasks.isNotEmpty) ...[
          Text(
            context.l10n.planSteps,
            style: AetherTypography.uiMicro.copyWith(
              color: t.textTertiary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          for (final task in session.tasks) _TaskStepTile(task: task),
          const SizedBox(height: 16),
        ],
        if (session.activity.isNotEmpty) ...[
          Text(
            context.l10n.toolActivity,
            style: AetherTypography.uiMicro.copyWith(
              color: t.textTertiary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          for (final a in session.activity) _ActivityTile(activity: a),
        ],
        if (session.verification.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            context.l10n.verification,
            style: AetherTypography.uiMicro.copyWith(
              color: t.textTertiary,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          for (final v in session.verification) _VerificationTile(item: v),
        ],
      ],
    );
  }
}

class _TaskStepTile extends StatelessWidget {
  const _TaskStepTile({required this.task});
  final AgentTaskNode task;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final success = isLight ? AetherLightStatus.success : AetherStatus.success;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;

    final (IconData icon, Color color, String label) = switch (task.status) {
      AgentTaskStatus.completed => (
          AetherIcons.success,
          success,
          context.l10n.statusCompleted
        ),
      AgentTaskStatus.running => (
          AetherIcons.running,
          t.accent,
          context.l10n.statusRunning
        ),
      AgentTaskStatus.failed => (AetherIcons.error, danger, context.l10n.errorLabel),
      AgentTaskStatus.skipped => (
          Icons.skip_next,
          t.textTertiary,
          context.l10n.skipped
        ),
      AgentTaskStatus.pending => (
          AetherIcons.pending,
          t.textTertiary,
          context.l10n.planned
        ),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: AetherRadius.smR,
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              localizedTaskTitle(task.title, context.l10n),
              style: AetherTypography.taskTitle.copyWith(color: t.textPrimary),
            ),
          ),
          Text(
            label,
            style: AetherTypography.uiMicro.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity});
  final AgentToolActivity activity;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;
    final success = isLight ? AetherLightStatus.success : AetherStatus.success;
    final warning = isLight ? AetherLightStatus.warning : AetherStatus.warning;

    final color = switch (activity.status) {
      AgentToolStatus.completed => success,
      AgentToolStatus.running => t.accent,
      AgentToolStatus.failed => danger,
      AgentToolStatus.pending => t.textTertiary,
    };

    final riskColor = switch (activity.risk) {
      'high' || 'critical' => danger,
      'medium' => warning,
      _ => t.textTertiary,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_kindIcon(activity.kind), size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  localizedActivitySummary(activity.summary, context.l10n),
                  style: AetherTypography.agentTool.copyWith(
                    color: t.textPrimary,
                  ),
                ),
                if (activity.path != null)
                  Text(
                    activity.path!,
                    style: AetherTypography.uiMicro.copyWith(
                      color: t.textTertiary,
                      fontFamily: 'monospace',
                    ),
                  ),
                if (activity.detail != null)
                  Text(
                    activity.detail!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AetherTypography.uiCaption.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (activity.risk != 'low')
            Text(
              activity.risk,
              style: AetherTypography.uiMicro.copyWith(
                color: riskColor,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  static IconData _kindIcon(AgentToolKind kind) => switch (kind) {
        AgentToolKind.file => Icons.insert_drive_file_outlined,
        AgentToolKind.search => Icons.search,
        AgentToolKind.terminal => Icons.terminal,
        AgentToolKind.git => Icons.merge_type,
        AgentToolKind.workspace => Icons.folder_outlined,
      };
}

class _VerificationTile extends StatelessWidget {
  const _VerificationTile({required this.item});
  final VerificationItem item;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final success = isLight ? AetherLightStatus.success : AetherStatus.success;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;

    final color = switch (item.status) {
      VerificationStatus.passed => success,
      VerificationStatus.failed => danger,
      VerificationStatus.skipped => t.textTertiary,
      VerificationStatus.pending => t.accent,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            item.status == VerificationStatus.passed
                ? Icons.check
                : item.status == VerificationStatus.failed
                    ? Icons.close
                    : Icons.hourglass_empty,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.title,
              style: AetherTypography.uiCaption.copyWith(color: t.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Changes (files / diff context) ───────────────────────────────────────────
