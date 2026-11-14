part of 'agent_panel.dart';

class _ChangesPane extends StatelessWidget {
  const _ChangesPane({required this.session});
  final AgentSessionState session;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    if (session.changes.isEmpty) {
      return Center(
        child: Text(
          context.l10n.noLinkedFileChanges,
          style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AetherSpacing.sm),
      itemCount: session.changes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final c = session.changes[i];
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: AetherRadius.smR,
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ChangeKindBadge(kind: c.kind),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.path,
                      style: AetherTypography.uiCaption.copyWith(
                        color: t.textPrimary,
                        fontFamily: 'monospace',
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (c.diff != null && c.diff!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: t.elevated,
                    borderRadius: AetherRadius.xsR,
                  ),
                  child: Text(
                    c.diff!,
                    style: AetherTypography.uiMicro.copyWith(
                      color: t.textSecondary,
                      fontFamily: 'monospace',
                    ),
                    maxLines: 12,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ] else
                _ChangeDiffInline(path: c.path),
            ],
          ),
        );
      },
    );
  }
}

class _ChangeKindBadge extends StatelessWidget {
  const _ChangeKindBadge({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final success = isLight ? AetherLightStatus.success : AetherStatus.success;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;
    final info = isLight ? AetherLightStatus.info : AetherStatus.info;

    final color = switch (kind.toUpperCase()) {
      'A' || 'ADDED' => success,
      'D' || 'DELETED' => danger,
      'M' || 'MODIFIED' => info,
      _ => t.textSecondary,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        kind.length <= 2 ? kind.toUpperCase() : kind,
        style: AetherTypography.uiMicro.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}


/// İsteğe bağlı, satır içi diff.
///
/// Önce agent değişiklik günlüğüne (önce/sonra metin; git GEREKMEZ) bakar,
/// kayıt yoksa `git diff`e düşer. İkisi de yoksa bunu açıkça söyler; uydurma
/// diff göstermez. Günlük kaydı varsa güvenli "Geri al" sunar.
class _ChangeDiffInline extends StatefulWidget {
  const _ChangeDiffInline({required this.path});
  final String path;

  @override
  State<_ChangeDiffInline> createState() => _ChangeDiffInlineState();
}

class _ChangeDiffInlineState extends State<_ChangeDiffInline> {
  bool _open = false;
  bool _loading = false;
  String? _error;
  String? _note;
  DiffExcerpt? _excerpt;
  AgentChangeRecord? _record;

  Future<void> _load() async {
    final services = ServiceScope.maybeOf(context);
    if (services == null) {
      setState(() => _error = context.l10n.servicesMissing);
      return;
    }
    // await'lerden önce al: sonrasında context kullanılmaz.
    final l10n = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
      _note = null;
    });
    try {
      // 1) Agent günlüğü (git'siz).
      AgentChangeRecord? rec;
      try {
        final records = await services.agent.changeRecords(path: widget.path);
        rec = records.isEmpty ? null : records.first;
      } catch (e, st) {
        AppLog.fine('Değişiklik günlüğü okunamadı (git farkına düşülür)', e, st);
        rec = null; // günlük okunamadı → git'e düş
      }
      DiffExcerpt? excerpt;
      String? note;
      if (rec != null && rec.hasTextDiff) {
        excerpt = diffTexts(rec.before, rec.after);
      } else if (rec != null && rec.kind == 'renamed') {
        note = l10n.renamedTo(rec.fromPath ?? '', rec.path);
      } else if (rec != null && rec.clipped) {
        note = l10n.fileTooLargeOrBinary;
      }
      // 2) Günlükte yoksa git diff.
      if (excerpt == null && note == null) {
        final d = await services.git.diff(path: widget.path);
        excerpt = excerptDiff(d.files);
      }
      if (!mounted) return;
      setState(() {
        _record = rec;
        _excerpt = excerpt;
        _note = note;
        _loading = false;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _error = context.l10n.diffFailed(reportError(e, st, where: 'Değişiklik farkı', l10n: context.l10n));
        _loading = false;
      });
    }
  }

  Future<void> _toggle() async {
    if (_open) {
      setState(() => _open = false);
      return;
    }
    setState(() => _open = true);
    if (_excerpt == null && _note == null && !_loading) await _load();
  }

  Future<void> _revert() async {
    final rec = _record;
    final services = ServiceScope.maybeOf(context);
    if (rec == null || services == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.undoChangeTitle),
        content: Text(
          '${context.l10n.undoChangeBody(rec.path)} ${context.l10n.undoOnlyIfUnedited}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.githubDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.undoChange),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final doneText = context.l10n.undoChangeDone;
    try {
      await services.agent.revertChange(rec.seq);
      messenger?.showSnackBar(
        SnackBar(content: Text(doneText)),
      );
    } catch (e, st) {
      messenger?.showSnackBar(SnackBar(content: Text(reportError(e, st, where: 'Değişiklik geri alma'))));
    }
    if (!mounted) return;
    setState(() {
      _excerpt = null;
      _note = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final e = _excerpt;
    final rec = _record;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TextButton.icon(
              onPressed: _toggle,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(
                _open ? Icons.expand_less : Icons.difference_outlined,
                size: 16,
                color: t.accent,
              ),
              label: Text(
                _open
                    ? 'Diff\'i gizle'
                    : (e == null || e.isEmpty
                        ? context.l10n.showDiff
                        : context.l10n.showDiffStats(e.added, e.removed)),
                style: AetherTypography.uiCaption.copyWith(color: t.accent),
              ),
            ),
            const Spacer(),
            if (_open && rec != null && rec.revertible)
              TextButton.icon(
                onPressed: _revert,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: Icon(Icons.undo, size: 16, color: t.textSecondary),
                label: Text(
                  context.l10n.undoChange,
                  style: AetherTypography.uiCaption
                      .copyWith(color: t.textSecondary),
                ),
              ),
          ],
        ),
        if (_open) ...[
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_error != null)
            Text(
              _error!,
              style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
            )
          else if (_note != null)
            Text(
              _note!,
              style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
            )
          else if (e == null || e.isEmpty)
            Text(
              rec != null && rec.reverted
                  ? context.l10n.undoChangeDoneDetail
                  : context.l10n.diffUnavailable,
              style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
            )
          else
            _DiffExcerptView(excerpt: e),
        ],
      ],
    );
  }
}

class _DiffExcerptView extends StatelessWidget {
  const _DiffExcerptView({required this.excerpt});
  final DiffExcerpt excerpt;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.elevated,
        borderRadius: AetherRadius.xsR,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in excerpt.lines)
              Container(
                color: AetherGit.diffLineBackground(context, line),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  line,
                  softWrap: false,
                  style: AetherTypography.diffLine.copyWith(
                    color: line.startsWith('@@')
                        ? t.textTertiary
                        : AetherGit.diffLineColor(context, line),
                  ),
                ),
              ),
            if (excerpt.hidden > 0)
              Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  context.l10n.moreLinesScm(excerpt.hidden),
                  style: AetherTypography.uiMicro
                      .copyWith(color: t.textTertiary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
