import 'package:flutter/material.dart';

import '../../application/services/lsp_models.dart';
import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

/// `.yoza/lsp.json` dil sunucusu başlatmak istediğinde ÇALIŞTIRILACAK komutları
/// gösterip onay alır. Yapılandırma depodan gelebileceği için komutlar asla
/// sessizce çalıştırılmaz.
class LspStartDialog extends StatelessWidget {
  const LspStartDialog({super.key, required this.entries});

  final List<LspConfigEntry> entries;

  static Future<bool?> show(
    BuildContext context, {
    required List<LspConfigEntry> entries,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => LspStartDialog(entries: entries),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return AlertDialog(
      backgroundColor: t.popup,
      title: Text(
        context.l10n.lspStartTitle,
        style: AetherTypography.uiBody.copyWith(color: t.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.lspStartBody,
              style: AetherTypography.uiCaption.copyWith(
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            for (final e in entries) ...[
              Text(
                '${e.name}  ·  ${e.languages.join(', ')}',
                style: AetherTypography.uiCaption.copyWith(
                  color: t.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SelectableText(
                e.commandLine,
                style: AetherTypography.uiCaption.copyWith(
                  color: t.textSecondary,
                  fontFamily: 'monospace',
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.l10n.notNow, style: TextStyle(color: t.textSecondary)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(context.l10n.start),
        ),
      ],
    );
  }
}
