part of 'audit_view.dart';

// ── Çıpa doğrulama ───────────────────────────────────────────────────────

enum AuditTone { ok, warn, bad }

String _dateTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
}

/// Çıpa sonucu metni (test edilebilir saf fonksiyon).
///
/// `not_found` bilinçli olarak İKİ olası nedeni söyler; ikisi ayırt edilemez.
({String title, String detail, AuditTone tone}) describeAnchor(
  rust.AuditAnchorCheck c, [
  AppLocalizations? l10n,
]) {
  switch (c.state) {
    case 'invalid':
      return (
        title: l10n?.anchorInvalidTitle ?? 'Geçersiz çıpa',
        detail: l10n?.anchorInvalidDetail ??
            'Zincir başı 64 karakterlik onaltılık (hex) bir değerdir.',
        tone: AuditTone.warn,
      );
    case 'found':
      final pos = (c.position ?? 0) + 1;
      if (c.chainOk) {
        return (
          title: l10n?.anchorVerifiedTitle ?? 'Çıpa doğrulandı',
          detail: l10n?.anchorVerifiedDetail(pos, c.eventsAfter) ??
              'Bu hash zincirde $pos. kayıt; ondan sonra ${c.eventsAfter} '
                  'olay eklendi. Çıpa anına kadarki geçmiş sağlam.',
          tone: AuditTone.ok,
        );
      }
      return (
        title: l10n?.anchorBrokenTitle ?? 'Çıpa bulundu ama zincir bozuk',
        detail: l10n?.anchorBrokenDetail(pos) ??
            'Hash $pos. kayıtta duruyor; ancak zincirde tutarsızlık var '
                '(yukarıdaki banner\'a bak).',
        tone: AuditTone.bad,
      );
    default:
      final oldestDate =
          c.oldestCreatedAt == null ? null : _dateTime(c.oldestCreatedAt!);
      final oldest = oldestDate == null
          ? ''
          : (l10n?.anchorOldestRecord(oldestDate) ??
              ' (en eski kayıt: $oldestDate)');
      return (
        title: l10n?.anchorMissingTitle ?? 'Çıpa zincirde yok',
        detail: l10n?.anchorMissingDetail(c.windowEvents, oldest) ??
            'İki olası neden var ve ayırt edilemez: çıpa, görünümdeki '
                '${c.windowEvents} kayıtlık pencerenin dışına çıkacak kadar eski'
                '$oldest ya da kayıtlar silinmiş/değiştirilmiş olabilir.',
        tone: AuditTone.warn,
      );
  }
}

class _AnchorDialog extends StatefulWidget {
  const _AnchorDialog({required this.verify});
  final AnchorVerifier verify;

  @override
  State<_AnchorDialog> createState() => _AnchorDialogState();
}

class _AnchorDialogState extends State<_AnchorDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;
  ({String title, String detail, AuditTone tone})? _result;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || !mounted) return;
    setState(() {
      _ctrl.text = text;
      _result = null;
      _error = null;
    });
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await widget.verify(_ctrl.text);
      if (!mounted) return;
      setState(() => _result = describeAnchor(r, context.l10n));
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _error = reportError(e, st, where: 'Çıpa doğrulama', l10n: context.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final light = Theme.of(context).brightness == Brightness.light;
    Color toneColor(AuditTone tone) => switch (tone) {
          AuditTone.ok =>
            light ? AetherLightStatus.success : AetherStatus.success,
          AuditTone.warn =>
            light ? AetherLightStatus.warning : AetherStatus.warning,
          AuditTone.bad =>
            light ? AetherLightStatus.danger : AetherStatus.danger,
        };

    return AlertDialog(
      backgroundColor: t.popup,
      title: Text(
        context.l10n.verifyAnchor,
        style: AetherTypography.uiTitle.copyWith(color: t.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.anchorPasteHint,
              style: AetherTypography.uiCaption.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: AetherSpacing.sm),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              minLines: 2,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {
                _result = null;
                _error = null;
              }),
              style: AetherTypography.code
                  .copyWith(color: t.textPrimary, fontSize: 12),
              decoration: InputDecoration(
                hintText: context.l10n.hash64Hint,
                suffixIcon: IconButton(
                  tooltip: context.l10n.paste,
                  icon: const Icon(Icons.paste_outlined, size: 18),
                  onPressed: _paste,
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: AetherSpacing.sm),
              const LinearProgressIndicator(),
            ],
            if (_error != null) ...[
              const SizedBox(height: AetherSpacing.sm),
              Text(
                _error!,
                style: AetherTypography.uiCaption.copyWith(
                  color: light ? AetherLightStatus.danger : AetherStatus.danger,
                ),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: AetherSpacing.sm),
              Text(
                _result!.title,
                style: AetherTypography.uiBody.copyWith(
                  color: toneColor(_result!.tone),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _result!.detail,
                style:
                    AetherTypography.uiCaption.copyWith(color: t.textSecondary),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.close, style: TextStyle(color: t.textSecondary)),
        ),
        FilledButton(
          onPressed: _busy || _ctrl.text.trim().isEmpty ? null : _run,
          child: Text(context.l10n.verify),
        ),
      ],
    );
  }
}
