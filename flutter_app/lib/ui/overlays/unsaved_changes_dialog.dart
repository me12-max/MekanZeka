import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

enum UnsavedChangesAction { save, discard, cancel }

/// Shared confirmation when closing a dirty editor tab (WB-103 / WB-501).
class UnsavedChangesDialog extends StatelessWidget {
  const UnsavedChangesDialog({
    super.key,
    required this.fileName,
  });

  final String fileName;

  static Future<UnsavedChangesAction?> show(
    BuildContext context, {
    required String fileName,
  }) {
    return showDialog<UnsavedChangesAction>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UnsavedChangesDialog(fileName: fileName),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return AlertDialog(
      backgroundColor: t.popup,
      title: Text(
        context.l10n.unsavedChanges,
        style: AetherTypography.uiBody.copyWith(
          color: t.textPrimary,
        ),
      ),
      content: Text(
        context.l10n.unsavedChangesBody(fileName),
        style: AetherTypography.uiCaption.copyWith(
          color: t.textSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, UnsavedChangesAction.cancel),
          child: Text(context.l10n.dialogDismiss, style: TextStyle(color: t.textSecondary)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, UnsavedChangesAction.save),
          child: Text(context.l10n.save, style: TextStyle(color: t.accent)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, UnsavedChangesAction.discard),
          child: Text(
            context.l10n.dontSave,
            style: TextStyle(color: AetherStatus.danger),
          ),
        ),
      ],
    );
  }
}
