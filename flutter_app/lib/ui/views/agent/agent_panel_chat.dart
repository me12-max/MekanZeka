part of 'agent_panel.dart';

class _ChatPane extends StatelessWidget {
  const _ChatPane({required this.session});
  final AgentSessionState session;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    if (session.messages.isEmpty) {
      return Center(
        child: Text(
          context.l10n.agentHintObjective,
          style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AetherSpacing.sm),
      itemCount: session.messages.length,
      itemBuilder: (_, i) {
        final m = session.messages[i];
        final isUser = m.role == 'user';
        return Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.85,
            ),
            decoration: BoxDecoration(
              color: isUser ? t.accentMuted : t.elevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: t.border.withOpacity(0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isUser ? context.l10n.you : context.l10n.agentTitle,
                  style: AetherTypography.uiMicro.copyWith(
                    color: isUser ? t.accent : t.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  m.content,
                  style: AetherTypography.agentMessage.copyWith(
                    color: t.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
