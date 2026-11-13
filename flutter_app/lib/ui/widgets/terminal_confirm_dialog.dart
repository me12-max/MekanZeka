import 'package:flutter/material.dart';

import '../design/aether_theme.dart';

/// Confirmation dialog before running a potentially destructive terminal
/// command (or any high-impact shell action).
///
/// Call sites pass [argv] (command + args) and [reason] (why confirmation is
/// required). Returns `true` if confirmed, `false` if cancelled, `null` if
/// dismissed.
Future<bool?> showTerminalConfirmDialog(
  BuildContext context, {
  required List<String> argv,
  required String reason,
  String? title,
  String confirmLabel = 'Run',
  String cancelLabel = 'Cancel',
  bool isDestructive = true,
}) {
  final tokens = AetherThemeTokens.of(context);
  final preview = argv.join(' ');
  final resolvedTitle = title ?? 'Confirm command';

  return showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final errorColor = Theme.of(ctx).colorScheme.error;
      return AlertDialog(
        backgroundColor: tokens.elevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: tokens.chrome),
        ),
        title: Text(
          resolvedTitle,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              reason,
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
            ),
            if (preview.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: tokens.editor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: tokens.chrome),
                ),
                child: Text(
                  preview,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: isDestructive
                ? FilledButton.styleFrom(backgroundColor: errorColor)
                : null,
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
}
