part of 'task_list_screen.dart';

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onTap,
    required this.onRetry,
    required this.onCancel,
  });

  final rust.TaskStatusResponse task;
  final VoidCallback onTap;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final style = _statusStyle(context, task.state);

    return Material(
      color: t.panel,
      borderRadius: AetherRadius.cardR,
      child: InkWell(
        onTap: onTap,
        borderRadius: AetherRadius.cardR,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: AetherRadius.cardR,
            border: Border.all(color: t.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(style.icon, color: style.color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.taskId.length >= 8
                                ? task.taskId.substring(0, 8).toUpperCase()
                                : task.taskId,
                            style: AetherTypography.uiLabel.copyWith(
                              color: t.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        _StatusBadge(
                          label: style.label,
                          color: style.color,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.l10n.attemptAgo(task.attempts, _ago(task.updatedAt)),
                      style: AetherTypography.uiCaption.copyWith(
                        color: t.textTertiary,
                      ),
                    ),
                    if (task.errorMessage != null &&
                        task.errorMessage!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        task.errorMessage!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AetherTypography.uiCaption.copyWith(
                          color: style.color,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isTaskCancellable(task.state)) ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onCancel,
                  icon: const Icon(Icons.stop_circle_outlined, size: 20),
                  color: t.textSecondary,
                  tooltip: context.l10n.cancelAction,
                  visualDensity: VisualDensity.compact,
                ),
              ],
              if (task.state == 'Failed') ...[
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  color: t.accent,
                  tooltip: context.l10n.retry,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _ago(int ms) {
    final d =
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
    if (d.inSeconds < 60) return '${d.inSeconds}sn önce';
    if (d.inMinutes < 60) return '${d.inMinutes}dk önce';
    if (d.inHours < 24) return '${d.inHours}sa önce';
    return '${d.inDays}g önce';
  }
}

class _StatusVisual {
  const _StatusVisual(this.color, this.icon, this.label);
  final Color color;
  final IconData icon;
  final String label;
}

_StatusVisual _statusStyle(BuildContext context, String state) {
  final isLight = Theme.of(context).brightness == Brightness.light;
  final t = AetherThemeTokens.of(context);
  final success = isLight ? AetherLightStatus.success : AetherStatus.success;
  final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;
  final warning = isLight ? AetherLightStatus.warning : AetherStatus.warning;
  final info = isLight ? AetherLightStatus.info : AetherStatus.info;

  return switch (state) {
    'Completed' => _StatusVisual(success, Icons.check_circle_outline, 'Tamamlandı'),
    'Failed' => _StatusVisual(danger, Icons.cancel_outlined, 'Hata'),
    'Executing' => _StatusVisual(t.accent, Icons.play_circle_outline, 'Çalışıyor'),
    'Queued' ||
    'Persisted' =>
      _StatusVisual(warning, Icons.schedule, 'Kuyrukta'),
    'Scheduled' => _StatusVisual(warning, Icons.event_available, 'Zamanlandı'),
    'Retrying' => _StatusVisual(info, Icons.refresh, 'Yeniden deneniyor'),
    'Cancelled' => _StatusVisual(t.textTertiary, Icons.do_not_disturb, 'İptal'),
    'Created' => _StatusVisual(info, Icons.fiber_new, 'Oluşturuldu'),
    'WaitingApproval' ||
    'AwaitingApproval' ||
    'PendingApproval' ||
    'ApprovalRequired' =>
      _StatusVisual(warning, Icons.hourglass_top, 'Onay bekliyor'),
    _ => _StatusVisual(t.textTertiary, Icons.radio_button_unchecked, state),
  };
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: AetherTypography.uiMicro.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ── Detail sheet ─────────────────────────────────────────────────────────────

