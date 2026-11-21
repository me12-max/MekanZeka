// MekanZeka — Audit log (Faz 5 / Operasyon)
// Uses AuditService via ServiceScope.

import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../domain/audit_format.dart';
import '../../../core/lifecycle_poller.dart';
import '../../../src/rust/api/mekanzeka.dart' as rust;
import '../../../ui/design/mekan_theme.dart';

import '../../../ui/widgets/mekan_state_views.dart';
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  List<rust.AuditEvent> _events = [];
  bool _loading = true;
  String? _error;
  AuditFilter _filter = AuditFilter.all;
  late final LifecyclePoller _poller;

  @override
  void initState() {
    super.initState();
    _poller = LifecyclePoller(
      interval: const Duration(seconds: 3),
      onTick: _load,
    );
    _poller.start();
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final ev = await ServiceScope.of(context).audit.listAll();
      ev.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!mounted) return;
      setState(() {
        _events = ev;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = userFacingError(e, context.l10n);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final warning =
        isLight ? MekanLightStatus.warning : MekanStatus.warning;

    final shown = _events
        .where((e) => auditMatches(_filter, e.kindLabel, e.summary))
        .toList();

    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.auditLogsTitle,
          style: MekanTypography.uiSubtitle.copyWith(color: t.textPrimary),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            color: t.textSecondary,
            tooltip: context.l10n.refresh,
            onPressed: _load,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: MekanSpacing.md,
                vertical: 6,
              ),
              children: [
                for (final f in AuditFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(
                        auditFilterLabel(f),
                        style: MekanTypography.uiCaption.copyWith(
                          color: _filter == f ? t.onAccent : t.textSecondary,
                        ),
                      ),
                      selected: _filter == f,
                      selectedColor: t.accent,
                      backgroundColor: t.elevated,
                      side: BorderSide(color: t.border),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MekanSpacing.md),
              child: Text(
                context.l10n.listRefreshFailed('$_error'),
                style: MekanTypography.uiCaption.copyWith(color: warning),
              ),
            ),
          Expanded(child: _body(shown, t)),
        ],
      ),
    );
  }

  Widget _body(List<rust.AuditEvent> shown, MekanThemeTokens t) {
    if (_loading) {
      return const MekanLoadingView();
    }
    if (_error != null && shown.isEmpty) {
      return MekanErrorView(
        title: context.l10n.errorGeneric,
        message: _error,
        onRetry: () => _load(),
      );
    }
    if (shown.isEmpty) {
      return MekanEmptyView(
        icon: Icons.fact_check_outlined,
        title: context.l10n.noRecords,
        message: context.l10n.noAuditEventsForFilter,
        actionLabel: context.l10n.refresh,
        onAction: () => _load(),
      );
    }
    return RefreshIndicator(
      color: t.accent,
      backgroundColor: t.panel,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(MekanSpacing.md),
        itemCount: shown.length,
        itemBuilder: (_, i) =>
            AuditTile(event: shown[i], showExecution: true),
      ),
    );
  }
}

/// Shared audit event card (general screen + agent detail).
class AuditTile extends StatelessWidget {
  const AuditTile({
    super.key,
    required this.event,
    this.showExecution = false,
  });

  final rust.AuditEvent event;
  final bool showExecution;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger =
        isLight ? MekanLightStatus.danger : MekanStatus.danger;
    final problem = auditIsProblem(event.kindLabel, event.summary);
    final titleColor = problem ? danger : t.textPrimary;
    final out = parseOutputPreview(event.detailsJson);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: MekanRadius.cardR,
        border: Border.all(
          color: problem ? danger.withOpacity(0.45) : t.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  auditTitle(event.kindLabel),
                  style: MekanTypography.uiLabel.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                clockLabel(event.createdAt),
                style: MekanTypography.uiMicro.copyWith(
                  color: t.textTertiary,
                ),
              ),
            ],
          ),
          if (showExecution)
            Text(
              context.l10n.executionShort(shortId(event.executionId)),
              style: MekanTypography.uiMicro.copyWith(
                color: t.textTertiary,
              ),
            ),
          const SizedBox(height: 6),
          SelectableText(
            event.summary,
            style: MekanTypography.codeSmall.copyWith(
              color: t.textSecondary,
              height: 1.35,
            ),
          ),
          if (out != null) ...[
            const SizedBox(height: 4),
            Text(
              outputLabel(out),
              style: MekanTypography.uiCaption.copyWith(
                color: t.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
