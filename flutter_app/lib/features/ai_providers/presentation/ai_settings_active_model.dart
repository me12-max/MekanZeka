part of 'ai_settings_screen.dart';

class _ActiveModelSelector extends StatelessWidget {
  final List<String> enabledIds;
  final String? activeId;
  final VoidCallback onChanged;

  const _ActiveModelSelector({
    required this.enabledIds,
    required this.activeId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AetherThemeTokens.of(context).accent.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AetherThemeTokens.of(context).accent.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.bolt, color: AetherThemeTokens.of(context).accent, size: 16),
            const SizedBox(width: 8),
            Text(context.l10n.activeModel,
                style: TextStyle(
                    color: AetherThemeTokens.of(context).accent, fontWeight: FontWeight.bold, fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Text(
            context.l10n.pickWhichModelHint,
            style: TextStyle(color: AetherThemeTokens.of(context).textSecondary, fontSize: 12),
          ),
          ...enabledIds.map((id) {
            final info = aiProviderById(id);
            return RadioListTile<String>(
              value: id,
              groupValue: activeId,
              activeColor: AetherThemeTokens.of(context).accent,
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(info.displayName,
                  style: TextStyle(color: AetherThemeTokens.of(context).textPrimary, fontSize: 13)),
              onChanged: (v) async {
                if (v == null) return;
                try {
                  await AiProviderService.setActive(v);
                  onChanged();
                } catch (e, st) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(context.l10n.activeModelChangeFailed(reportError(e, st, where: 'Aktif model değiştirme', l10n: context.l10n))),
                    backgroundColor: (Theme.of(context).brightness == Brightness.light ? AetherLightStatus.danger : AetherStatus.danger),
                  ));
                }
              },
            );
          }),
        ],
      ),
    );
  }
}

// ── Tek bir provider kartı ───────────────────────────────────

