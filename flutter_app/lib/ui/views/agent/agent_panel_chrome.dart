part of 'agent_panel.dart';

// ── Header ───────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.session,
    required this.onNew,
    this.onStop,
  });

  final AgentSessionState? session;
  final VoidCallback onNew;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {

    final t = MekanThemeTokens.of(context);
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: MekanSpacing.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          Icon(MekanIcons.agent, size: 16, color: t.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              session?.title ?? context.l10n.agentTitle,
              style: MekanTypography.uiLabel.copyWith(
                color: t.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onStop != null)
            IconButton(
              icon: const Icon(MekanIcons.stop, size: 18),
              color: t.textSecondary,
              tooltip: context.l10n.stop,
              onPressed: onStop,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
          IconButton(
            icon: const Icon(MekanIcons.add, size: 18),
            color: t.textSecondary,
            tooltip: context.l10n.newSession,
            onPressed: onNew,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}

// ── Session status strip ─────────────────────────────────────────────────────

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.session});
  final AgentSessionState session;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final visual = _sessionVisual(context, session.status);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: MekanSpacing.sm,
        vertical: 6,
      ),
      color: t.elevated,
      child: Row(
        children: [
          Icon(visual.icon, size: 14, color: visual.color),
          const SizedBox(width: 6),
          Text(
            visual.label,
            style: MekanTypography.uiCaption.copyWith(
              color: visual.color,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (session.intent != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                session.intent!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MekanTypography.uiCaption.copyWith(
                  color: t.textTertiary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionVisual {
  const _SessionVisual(this.color, this.icon, this.label);
  final Color color;
  final IconData icon;
  final String label;
}

_SessionVisual _sessionVisual(BuildContext context, String status) {
  final t = MekanThemeTokens.of(context);
  final isLight = Theme.of(context).brightness == Brightness.light;
  final success = isLight ? MekanLightStatus.success : MekanStatus.success;
  final danger = isLight ? MekanLightStatus.danger : MekanStatus.danger;
  final warning = isLight ? MekanLightStatus.warning : MekanStatus.warning;

  return switch (status) {
    'idle' => _SessionVisual(t.textTertiary, Icons.radio_button_unchecked, context.l10n.statusIdle),
    'planning' => _SessionVisual(t.accent, Icons.account_tree_outlined, context.l10n.planning),
    'executing' || 'running' =>
      _SessionVisual(t.accent, Icons.play_circle_outline, context.l10n.statusRunning),
    'waitingApproval' || 'waiting_approval' =>
      _SessionVisual(warning, Icons.hourglass_top, context.l10n.statusWaitingApproval),
    'completed' || 'done' =>
      _SessionVisual(success, Icons.check_circle_outline, context.l10n.statusCompleted),
    'failed' || 'error' =>
      _SessionVisual(danger, Icons.error_outline, context.l10n.errorLabel),
    'cancelled' =>
      _SessionVisual(t.textTertiary, Icons.do_not_disturb, context.l10n.cancelled),
    _ => _SessionVisual(t.textSecondary, Icons.info_outline, status),
  };
}

// ── Tabs ─────────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.tab,
    required this.pendingApprovals,
    required this.onSelect,
  });

  final _AgentTab tab;
  final int pendingApprovals;
  final ValueChanged<_AgentTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    Widget chip(_AgentTab value, String label, {int badge = 0}) {
      final sel = tab == value;
      return Expanded(
        child: InkWell(
          onTap: () => onSelect(value),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: sel ? t.accent : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: MekanTypography.uiCaption.copyWith(
                    color: sel ? t.textPrimary : t.textSecondary,
                    fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (badge > 0) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: t.accent.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$badge',
                      style: MekanTypography.uiMicro.copyWith(
                        color: t.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Row(
        children: [
          chip(_AgentTab.chat, context.l10n.agentTabChat),
          chip(_AgentTab.plan, context.l10n.agentTabPlan),
          chip(_AgentTab.changes, context.l10n.files),
          chip(
            _AgentTab.approvals,
            context.l10n.agentTabApprovals,
            badge: pendingApprovals,
          ),
        ],
      ),
    );
  }
}

// ── Empty ────────────────────────────────────────────────────────────────────

class _EmptySession extends StatelessWidget {
  const _EmptySession({required this.onNew});
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(MekanIcons.agent, size: 40, color: t.textTertiary),
            const SizedBox(height: 12),
            Text(
              context.l10n.agentNoSession,
              style: MekanTypography.uiBody.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.agentPanelEmptyHint,
              textAlign: TextAlign.center,
              style:
                  MekanTypography.uiCaption.copyWith(color: t.textTertiary),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onNew,
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.l10n.newSession),
            ),
          ],
        ),
      ),
    );
  }
}
