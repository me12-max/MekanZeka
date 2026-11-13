part of 'audit_view.dart';

String auditKindLabel(String kind) => switch (kind) {
      'governor_decision' => 'Yetki kararı',
      'tool_invoked' => 'Araç çağrısı',
      'execution_paused' => 'Duraklatıldı',
      'execution_resumed' => 'Devam etti',
      'approval_denied' => 'Onay reddedildi',
      'execution_completed' => 'Tamamlandı',
      'execution_summary' => 'Agent özeti',
      'execution_failed' => 'Hata',
      _ => kind,
    };

IconData _kindIcon(String kind) => switch (kind) {
      'governor_decision' => Icons.policy_outlined,
      'tool_invoked' => Icons.build_circle_outlined,
      'execution_paused' => Icons.pause_circle_outline,
      'execution_resumed' => Icons.play_circle_outline,
      'approval_denied' => Icons.block_outlined,
      'execution_completed' => Icons.check_circle_outline,
      'execution_summary' => Icons.chat_bubble_outline,
      'execution_failed' => Icons.error_outline,
      _ => Icons.fact_check_outlined,
    };

String _clock(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

String _prettyJson(String raw) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
  } catch (_) {
    return raw;
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});
  final rust.AuditEvent event;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final hash = event.hash;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: AetherSpacing.sm),
        childrenPadding: const EdgeInsets.fromLTRB(
          AetherSpacing.md,
          0,
          AetherSpacing.sm,
          AetherSpacing.sm,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: Icon(_kindIcon(event.kindLabel),
            size: 20, color: t.textTertiary),
        title: Text(
          event.summary.isNotEmpty
              ? event.summary
              : auditKindLabel(event.kindLabel),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AetherTypography.uiBody.copyWith(color: t.textPrimary),
        ),
        subtitle: Text(
          '${auditKindLabel(event.kindLabel)} · ${_clock(event.createdAt)}',
          style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
        children: [
          SelectableText(
            _prettyJson(event.detailsJson),
            style: AetherTypography.code
                .copyWith(color: t.textSecondary, fontSize: 11),
          ),
          if (hash.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'hash: ${hash.substring(0, hash.length < 16 ? hash.length : 16)}…',
              style: AetherTypography.uiMicro.copyWith(color: t.textTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

