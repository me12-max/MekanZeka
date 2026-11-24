part of 'agent_panel.dart';

// ── Niyet netleştirme penceresi ──────────────────────────────────────────────

/// Netleştirme sonucu: `answer` boşsa "olduğu gibi gönder".
class _ClarifyChoice {
  const _ClarifyChoice(this.answer);
  final String answer;
}

/// Belirsizlik sorusunu gösterir. `null` = vazgeç/düzenle (gönderme).
/// Yalnızca bilgilendirir: cevap hedefe not olarak eklenir, yetki vermez.
Future<_ClarifyChoice?> _showClarifyDialog(
  BuildContext context,
  IntentPreview preview,
) {
  final answer = TextEditingController();
  return showDialog<_ClarifyChoice>(
    context: context,
    builder: (ctx) {
      final t = MekanThemeTokens.of(ctx);
      return AlertDialog(
        title: Text(context.l10n.clarifyTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(preview.question ?? ''),
              if (preview.constraints.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  context.l10n.detectedConstraints,
                  style: MekanTypography.uiCaption
                      .copyWith(color: t.textSecondary),
                ),
                for (final c in preview.constraints)
                  Text('• $c', style: MekanTypography.uiCaption),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: answer,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: context.l10n.optionalAnswer,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.edit),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, const _ClarifyChoice('')),
            child: Text(context.l10n.sendAsIs),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, _ClarifyChoice(answer.text.trim())),
            child: Text(context.l10n.send),
          ),
        ],
      );
    },
  ).whenComplete(answer.dispose);
}

// ── Eksik yetki penceresi ────────────────────────────────────────────────────

/// `true` = yetkileri aç ve gönder, `false` = yetkisiz gönder, `null` = vazgeç.
Future<bool?> _showMissingCapsDialog(BuildContext context, List<String> ids) {
  final names = ids.map((id) => localizedCapabilityLabelById(id, context.l10n)).join(', ');
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.l10n.requiredCapabilityOff),
      content: Text(
        context.l10n.capabilityNeededBody(names),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.l10n.edit),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(context.l10n.sendUnauthorized),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(context.l10n.openAndSend),
        ),
      ],
    ),
  );
}

// ── Niyet kartı ──────────────────────────────────────────────────────────────

/// Yazarken "agent isteği nasıl anladı" özeti: hedef listesi, kısıtlar, risk,
/// varsa belirsizlik. Yalnızca bilgi; yetki vermez, göndermeyi engellemez.
class _IntentCard extends StatefulWidget {
  const _IntentCard({required this.preview});
  final IntentPreview preview;

  @override
  State<_IntentCard> createState() => _IntentCardState();
}

class _IntentCardState extends State<_IntentCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final p = widget.preview;
    final hot = const {'yüksek', 'kritik', 'high', 'critical'}.contains(p.risk);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final warning = isLight ? MekanLightStatus.warning : MekanStatus.warning;
    final color = hot ? warning : t.textSecondary;
    final n = p.goals.length;
    final summary = [
      context.l10n.intent,
      if (n > 0) context.l10n.goalCount(n),
      context.l10n.intentRiskSummary(localizedIntentRisk(p.risk, context.l10n)),
      if (p.hasQuestion) context.l10n.intentNeedsClarification,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        decoration: BoxDecoration(
          color: t.elevated,
          border: Border.all(color: t.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.psychology_outlined, size: 16, color: color),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        summary,
                        style: MekanTypography.uiMicro.copyWith(color: color),
                      ),
                    ),
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: t.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
            if (_open)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < p.goals.length; i++)
                      Text('${i + 1}) ${p.goals[i]}',
                          style: MekanTypography.uiCaption),
                    if (p.constraints.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(context.l10n.constraints,
                          style: MekanTypography.uiCaption
                              .copyWith(color: t.textSecondary)),
                      for (final c in p.constraints)
                        Text('• $c', style: MekanTypography.uiCaption),
                    ],
                    if (p.hasQuestion) ...[
                      const SizedBox(height: 4),
                      Text(context.l10n.ambiguity(p.question ?? ''),
                          style: MekanTypography.uiCaption
                              .copyWith(color: t.textSecondary)),
                    ],
                    if (p.goals.isEmpty && p.constraints.isEmpty && !p.hasQuestion)
                      Text(context.l10n.kindValue(p.kind),
                          style: MekanTypography.uiCaption
                              .copyWith(color: t.textSecondary)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rust niyet önerisi risk düzeyini Türkçe verir (düşük|orta|yüksek|kritik); arayüz dilinde gösterilir.
/// İngilizce ham değerler de kabul edilir; bilinmeyen değer olduğu gibi döner.
String localizedIntentRisk(String raw, AppLocalizations l) => switch (raw) {
      'düşük' || 'low' => l.riskLow,
      'orta' || 'medium' => l.riskMedium,
      'yüksek' || 'high' => l.riskHigh,
      'kritik' || 'critical' => l.riskCritical,
      _ => raw,
    };
