import 'package:flutter/material.dart';

import '../../application/services/terminal_service.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../state/problems_state.dart';
import '../design/aether_theme.dart';
import '../localized_labels.dart';
import '../views/terminal/terminal_view.dart';
import 'problems_list.dart';

class AetherBottomPanel extends StatelessWidget {
  const AetherBottomPanel({
    super.key,
    required this.state,
    required this.onStateUpdate,
    required this.terminal,
    this.onOpenProblem,
    this.onFixProblem,
  });

  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final TerminalService terminal;
  final void Function(ProblemItem item)? onOpenProblem;
  final void Function(ProblemItem item)? onFixProblem;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final height = state.workbench.clampedBottomPanelHeight;
    final panels = state.panel.panels;
    final activeId = state.panel.activePanelId;

    return SizedBox(
      height: height,
      child: Container(
        color: t.panel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 32,
              decoration: BoxDecoration(
                color: t.chrome,
                border: Border(
                  bottom: BorderSide(color: t.border, width: 1),
                ),
              ),
              child: Row(
                children: [
                  for (final p in panels)
                    _PanelTab(
                      label: localizedPanelLabel(p, context.l10n),
                      selected: p.id == activeId,
                      badge: p.badgeCount,
                      onTap: () => onStateUpdate(
                          (s) => s.copyWith(panel: s.panel.activate(p.id))),
                    ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(AetherIcons.close, size: 16),
                    color: t.textTertiary,
                    onPressed: () => onStateUpdate((s) => s.copyWith(
                          workbench: s.workbench
                              .copyWith(bottomPanelVisible: false),
                        )),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    tooltip: context.l10n.closePanel,
                  ),
                ],
              ),
            ),
            Expanded(child: _body(context, activeId)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, String id) {
    final t = AetherThemeTokens.of(context);
    switch (id) {
      case 'terminal':
        return TerminalView(state: state, terminal: terminal);
      case 'problems':
        return AetherProblemsList(
          problems: state.problems,
          onOpen: (p) => onOpenProblem?.call(p),
          onFixWithAgent: onFixProblem,
        );
      default:
        return Padding(
          padding: const EdgeInsets.all(AetherSpacing.sm),
          child: Text(
            id,
            style: AetherTypography.uiBody.copyWith(
              color: t.textSecondary,
            ),
          ),
        );
    }
  }
}

class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger =
        isLight ? AetherLightStatus.danger : AetherStatus.danger;

    return InkWell(
      onTap: onTap,
      hoverColor: t.hover.withOpacity(0.4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? t.accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: AetherTypography.uiCaption.copyWith(
                color: selected ? t.textPrimary : t.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            if (badge != null && badge! > 0) ...[
              const SizedBox(width: 4),
              Text(
                '$badge',
                style: AetherTypography.uiMicro.copyWith(
                  color: danger,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
