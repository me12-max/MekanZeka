import 'package:flutter/material.dart';

import '../../editor/editor_document.dart';
import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

enum ConflictResolution { reload, overwrite, keepLocal, cancel }

/// Kayıt çakışması veya dışarıdan değişiklik/silinme bildirimi.
class SaveConflictDialog extends StatelessWidget {
  const SaveConflictDialog({
    super.key,
    required this.conflict,
    this.isExternal = false,
    this.isRemoved = false,
  });

  final SaveConflict conflict;
  final bool isExternal;

  /// Dosya diskten silindi: "yeniden yükle / üzerine yaz" anlamsız, yalnızca
  /// bilgilendirme gösterilir.
  final bool isRemoved;

  static Future<ConflictResolution?> show(
    BuildContext context, {
    required SaveConflict conflict,
    bool isExternal = false,
    bool isRemoved = false,
  }) {
    return showDialog<ConflictResolution>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SaveConflictDialog(
        conflict: conflict,
        isExternal: isExternal,
        isRemoved: isRemoved,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final String title;
    final String body;
    if (isRemoved) {
      title = 'Dosya silindi';
      body = 'Bu dosya diskten silindi (ör. agent veya terminal tarafından).\n\n'
          '${conflict.path}\n\n'
          'Düzenleyicideki kopya açık kalıyor.';
    } else if (isExternal) {
      title = 'Dosya dışarıdan değişti';
      body = 'Dosya düzenleyicinin dışında değiştirildi.\n\n${conflict.path}';
    } else {
      title = 'Kaydetme çakışması';
      body = 'Dosya açıldığından beri diskte değişti.\n\n'
          '${conflict.path}\n${conflict.message ?? ''}';
    }

    return AlertDialog(
      backgroundColor: t.popup,
      title: Text(
        title,
        style: AetherTypography.uiTitle.copyWith(color: t.textPrimary),
      ),
      content: Text(
        body.trim(),
        style: AetherTypography.uiBody.copyWith(color: t.textSecondary),
      ),
      actions: isRemoved
          ? [
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, ConflictResolution.keepLocal),
                child: Text(context.l10n.ok),
              ),
            ]
          : [
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, ConflictResolution.cancel),
                child: Text(context.l10n.dialogDismiss, style: TextStyle(color: t.textSecondary)),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, ConflictResolution.keepLocal),
                child: Text(
                  context.l10n.keepLocal,
                  style: TextStyle(color: t.textSecondary),
                ),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, ConflictResolution.reload),
                child: Text(context.l10n.reload, style: TextStyle(color: t.accent)),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, ConflictResolution.overwrite),
                child: Text(context.l10n.overwrite),
              ),
            ],
    );
  }
}
