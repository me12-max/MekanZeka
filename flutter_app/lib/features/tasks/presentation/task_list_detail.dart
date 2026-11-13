part of 'task_list_screen.dart';

class _TaskDetailSheet extends StatelessWidget {
  const _TaskDetailSheet({
    required this.task,
    required this.onRetry,
    required this.onCancel,
  });

  final rust.TaskStatusResponse task;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final style = _statusStyle(context, task.state);
    final created =
        DateTime.fromMillisecondsSinceEpoch(task.createdAt).toLocal();
    final updated =
        DateTime.fromMillisecondsSinceEpoch(task.updatedAt).toLocal();

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      expand: false,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: t.dialog,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: t.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.taskDetail,
                    style: AetherTypography.uiTitle.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: t.textSecondary, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(style.icon, color: style.color, size: 18),
                const SizedBox(width: 8),
                _StatusBadge(label: style.label, color: style.color),
              ],
            ),
            const SizedBox(height: 16),
            _DetailRow(
              label: context.l10n.taskIdLabel,
              value: task.taskId,
              mono: true,
              trailing: IconButton(
                icon: Icon(Icons.copy, color: t.accent, size: 16),
                tooltip: context.l10n.copy,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: task.taskId));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.idCopied),
                      backgroundColor: t.accent,
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ),
            _DetailRow(label: context.l10n.statusLabel, value: task.state),
            _DetailRow(label: context.l10n.attemptLabel, value: '${task.attempts}'),
            _DetailRow(label: context.l10n.createdLabel, value: _fmt(created)),
            _DetailRow(label: context.l10n.updatedLabel, value: _fmt(updated)),
            if (task.errorMessage != null && task.errorMessage!.isNotEmpty)
              _DetailRow(
                label: context.l10n.errorLabel,
                value: task.errorMessage!,
                error: true,
              ),
            if (isTaskCancellable(task.state)) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: Text(context.l10n.cancelTask),
                ),
              ),
            ],
            if (task.state == 'Failed') ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.l10n.retry),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _fmt(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}';
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.error = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool mono;
  final bool error;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger =
        isLight ? AetherLightStatus.danger : AetherStatus.danger;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AetherTypography.uiBody.copyWith(
                color: error ? danger : t.textPrimary,
                fontFamily: mono ? 'monospace' : null,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
