import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../state/problems_state.dart';
import '../design/aether_theme.dart';

/// "Problems" paneli: hatalar önce, sonra uyarılar; dokununca dosyayı açıp
/// satıra gider. Veri `ProblemsState`ten gelir (yerleşik denetim + varsa LSP).
class AetherProblemsList extends StatelessWidget {
  const AetherProblemsList({
    super.key,
    required this.problems,
    required this.onOpen,
    this.onFixWithAgent,
  });

  final ProblemsState problems;
  final void Function(ProblemItem item) onOpen;

  /// Verilirse hata/uyarı satırlarında "Agent'a düzelttir" düğmesi çıkar.
  final void Function(ProblemItem item)? onFixWithAgent;

  static int _rank(ProblemSeverity s) => switch (s) {
        ProblemSeverity.error => 0,
        ProblemSeverity.warning => 1,
        ProblemSeverity.info => 2,
        ProblemSeverity.hint => 3,
      };

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final items = [...problems.items]..sort((a, b) {
        final r = _rank(a.severity).compareTo(_rank(b.severity));
        if (r != 0) return r;
        final p = (a.path ?? '').compareTo(b.path ?? '');
        return p != 0 ? p : (a.line ?? 0).compareTo(b.line ?? 0);
      });
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AetherSpacing.sm),
        child: Text(
          context.l10n.noProblemsInOpenFiles,
          style: AetherTypography.uiBody.copyWith(color: t.textSecondary),
        ),
      );
    }
    final isLight = Theme.of(context).brightness == Brightness.light;
    Color colorOf(ProblemSeverity s) => switch (s) {
          ProblemSeverity.error =>
            isLight ? AetherLightStatus.danger : AetherStatus.danger,
          ProblemSeverity.warning =>
            isLight ? AetherLightStatus.warning : AetherStatus.warning,
          _ => isLight ? AetherLightStatus.info : AetherStatus.info,
        };
    IconData iconOf(ProblemSeverity s) => switch (s) {
          ProblemSeverity.error => Icons.error_outline,
          ProblemSeverity.warning => Icons.warning_amber_rounded,
          _ => Icons.info_outline,
        };

    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: items.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: t.border),
      itemBuilder: (context, i) {
        final p = items[i];
        final where = [
          p.path ?? '',
          if (p.line != null) '${p.line}${p.column != null ? ':${p.column}' : ''}',
        ].where((e) => e.isNotEmpty).join(':');
        return InkWell(
          onTap: p.path == null ? null : () => onOpen(p),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AetherSpacing.sm,
              vertical: 6,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(iconOf(p.severity), size: 16, color: colorOf(p.severity)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.message,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AetherTypography.uiBody
                            .copyWith(color: t.textPrimary),
                      ),
                      Text(
                        p.source == null ? where : '$where · ${p.source}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AetherTypography.uiCaption
                            .copyWith(color: t.textTertiary),
                      ),
                    ],
                  ),
                ),
                if (onFixWithAgent != null &&
                    p.path != null &&
                    (p.severity == ProblemSeverity.error ||
                        p.severity == ProblemSeverity.warning))
                  IconButton(
                    tooltip: context.l10n.askAgentToFix,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    icon: const Icon(Icons.auto_fix_high),
                    onPressed: () => onFixWithAgent!(p),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Mobil düzende alt panel/durum çubuğu yoktur; sorun varsa editörün altında
/// ince bir şerit gösterilir. Dokununca sorun listesi alttan açılır.
class AetherProblemsBar extends StatelessWidget {
  const AetherProblemsBar({
    super.key,
    required this.problems,
    required this.onTap,
  });

  final ProblemsState problems;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final errors = problems.errorCount;
    final warnings = problems.warningCount;
    if (errors + warnings == 0) return const SizedBox.shrink();
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;
    final warning = isLight ? AetherLightStatus.warning : AetherStatus.warning;
    return Material(
      color: t.chrome,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: AetherSpacing.sm),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline, size: 16, color: danger),
              const SizedBox(width: 4),
              Text('$errors', style: AetherTypography.uiCaption),
              const SizedBox(width: 12),
              Icon(Icons.warning_amber_rounded, size: 16, color: warning),
              const SizedBox(width: 4),
              Text('$warnings', style: AetherTypography.uiCaption),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.l10n.showProblems,
                  style: AetherTypography.uiCaption
                      .copyWith(color: t.textSecondary),
                ),
              ),
              Icon(Icons.expand_less, size: 18, color: t.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}
