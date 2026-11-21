import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../design/mekan_theme.dart';

class MekanStatusBar extends StatelessWidget {
  const MekanStatusBar({
    super.key,
    required this.state,
    this.height = 24,
    this.onProblemsTap,
    this.lspActive = false,
  });

  final AppState state;

  /// Verilirse hata/uyarı sayacı tıklanabilir olur (Problems panelini açar).
  final VoidCallback? onProblemsTap;

  /// En az bir dil sunucusu çalışıyorsa "LSP" göstergesi çıkar.
  final bool lspActive;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger =
        isLight ? MekanLightStatus.danger : MekanStatus.danger;
    final warning =
        isLight ? MekanLightStatus.warning : MekanStatus.warning;

    final git = state.git;
    final problems = state.problems;

    final branchLabel = git.branch != null
        ? 'Git ${git.branch}${git.ahead > 0 || git.behind > 0 ? ', ahead ${git.ahead}, behind ${git.behind}' : ''}'
        : null;
    final problemsLabel =
        (problems.errorCount > 0 || problems.warningCount > 0)
            ? '${problems.errorCount} errors, ${problems.warningCount} warnings'
            : null;

    return Semantics(
      container: true,
      label: [
        'Status bar',
        if (branchLabel != null) branchLabel,
        if (problemsLabel != null) problemsLabel,
        if (lspActive) 'Language server running',
      ].join('. '),
      child: Container(
        height: height,
        color: t.chrome,
        padding: const EdgeInsets.symmetric(horizontal: MekanSpacing.sm),
        child: Row(
          children: [
            if (git.branch != null) ...[
              Icon(MekanIcons.branch, size: 12, color: t.textSecondary),
              const SizedBox(width: 4),
              Text(
                git.branch!,
                style: MekanTypography.uiMicro.copyWith(
                  color: t.textSecondary,
                ),
              ),
              if (git.ahead > 0 || git.behind > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '↑${git.ahead} ↓${git.behind}',
                  style: MekanTypography.uiMicro.copyWith(
                    color: t.textTertiary,
                  ),
                ),
              ],
              const SizedBox(width: MekanSpacing.md),
            ],
            if (problems.errorCount > 0 || problems.warningCount > 0)
              Semantics(
                button: onProblemsTap != null,
                child: InkWell(
                  onTap: onProblemsTap,
                  child: Row(children: [
              Icon(MekanIcons.error, size: 12, color: danger),
              const SizedBox(width: 2),
              Text('${problems.errorCount}',
                  style: MekanTypography.uiMicro
                      .copyWith(color: t.textSecondary)),
              const SizedBox(width: 6),
              Icon(MekanIcons.warning, size: 12, color: warning),
              const SizedBox(width: 2),
              Text('${problems.warningCount}',
                  style: MekanTypography.uiMicro
                      .copyWith(color: t.textSecondary)),
                  ]),
                ),
              ),
            const Spacer(),
            if (lspActive) ...[
              Icon(MekanIcons.check, size: 12, color: t.accent),
              const SizedBox(width: 2),
              Text(
                'LSP',
                style: MekanTypography.uiMicro.copyWith(color: t.textSecondary),
              ),
              const SizedBox(width: MekanSpacing.md),
            ],
            Text(
              'UTF-8',
              style:
                  MekanTypography.uiMicro.copyWith(color: t.textTertiary),
            ),
            const SizedBox(width: MekanSpacing.md),
            Text(
              'LF',
              style:
                  MekanTypography.uiMicro.copyWith(color: t.textTertiary),
            ),
            const SizedBox(width: MekanSpacing.md),
            Text(
              state.workbench.density,
              style:
                  MekanTypography.uiMicro.copyWith(color: t.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}
