part of 'audit_view.dart';

class _IntegrityBanner extends StatelessWidget {
  const _IntegrityBanner({
    required this.status,
    required this.onRefresh,
    required this.onVerifyAnchor,
  });

  final rust.AuditChainStatus status;
  final VoidCallback onRefresh;
  final VoidCallback onVerifyAnchor;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final light = Theme.of(context).brightness == Brightness.light;
    final d = describeChain(status, context.l10n);
    final color = d.ok
        ? (light ? AetherLightStatus.success : AetherStatus.success)
        : (light ? AetherLightStatus.danger : AetherStatus.danger);
    final head = status.headHash;

    return Container(
      margin: const EdgeInsets.all(AetherSpacing.sm),
      padding: const EdgeInsets.all(AetherSpacing.sm),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withAlpha(30), t.panel),
        borderRadius: AetherRadius.cardR,
        border: Border.all(color: color.withAlpha(120)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            d.ok ? Icons.verified_user_outlined : Icons.gpp_bad_outlined,
            color: color,
            size: 20,
          ),
          const SizedBox(width: AetherSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.title,
                  style: AetherTypography.uiBody.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  d.detail,
                  style: AetherTypography.uiCaption
                      .copyWith(color: t.textSecondary),
                ),
                if (head.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    context.l10n.chainHead(head.substring(0, head.length < 12 ? head.length : 12)),
                    style: AetherTypography.uiMicro
                        .copyWith(color: t.textTertiary),
                  ),
                ],
                TextButton(
                  onPressed: onVerifyAnchor,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    alignment: Alignment.centerLeft,
                  ),
                  child: Text(
                    context.l10n.verifyAnchor,
                    style: AetherTypography.uiCaption.copyWith(color: t.accent),
                  ),
                ),
              ],
            ),
          ),
          if (head.isNotEmpty)
            IconButton(
              tooltip: context.l10n.copyChainHead,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy_outlined, size: 18, color: t.textTertiary),
              onPressed: () => Clipboard.setData(ClipboardData(text: head)),
            ),
          IconButton(
            tooltip: context.l10n.refresh,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.refresh, size: 18, color: t.textTertiary),
            onPressed: onRefresh,
          ),
        ],
      ),
    );
  }
}

// ── Olay satırı ──────────────────────────────────────────────────────────

