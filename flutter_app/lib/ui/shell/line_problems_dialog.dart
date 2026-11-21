import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../state/problems_state.dart';
import '../design/mekan_theme.dart';

/// Gutter noktasına dokunulan satırın sorun mesajlarını gösterir.
void showLineProblems(BuildContext context, List<ProblemItem> items) {
  if (items.isEmpty) return;
  final isLight = Theme.of(context).brightness == Brightness.light;
  final t = MekanThemeTokens.of(context);
  Color colorOf(ProblemSeverity s) => switch (s) {
        ProblemSeverity.error =>
          isLight ? MekanLightStatus.danger : MekanStatus.danger,
        ProblemSeverity.warning =>
          isLight ? MekanLightStatus.warning : MekanStatus.warning,
        _ => t.textSecondary,
      };
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      p.severity == ProblemSeverity.error
                          ? MekanIcons.error
                          : MekanIcons.warning,
                      size: 16,
                      color: colorOf(p.severity),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectableText(
                        p.source == null ? p.message : '${p.message}  (${p.source})',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.l10n.close),
        ),
      ],
    ),
  );
}
