part of 'workflow_screen.dart';

class _WorkflowCard extends StatelessWidget {
  final rust.WorkflowStatusResponse workflow;
  final VoidCallback onTap;
  final VoidCallback onRetry;
  const _WorkflowCard({required this.workflow, required this.onTap, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final status = workflow.status;
    final color  = _statusColor(status);
    final start  = DateTime.fromMillisecondsSinceEpoch(workflow.startedAt);
    final end    = workflow.finishedAt != null
        ? DateTime.fromMillisecondsSinceEpoch(workflow.finishedAt!)
        : null;
    final dur = end != null
        ? _fmt(end.difference(start))
        : _fmt(DateTime.now().difference(start));

    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AetherThemeTokens.of(context).panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.account_tree, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(workflow.name,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold)),
              Text(workflow.workflowId.substring(0, 8).toUpperCase(),
                  style: const TextStyle(color: AetherAdaptive.tertiary,
                      fontSize: 11, fontFamily: 'monospace')),
            ],
          )),
          // Yeniden çalıştır — koşum bitmiş (completed/failed) her workflow
          // için gösterilir; hâlâ çalışan (running) bir tanesini tekrar
          // tetiklemek anlamsız olduğu için sadece bitmişlerde çıkar.
          if (status != 'running')
            IconButton(
              icon: const Icon(Icons.replay, color: AetherAdaptive.tertiary, size: 20),
              tooltip: context.l10n.restartWorkflowAction,
              onPressed: onRetry,
            ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(status,
                  style: TextStyle(color: color, fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
            Text(dur, style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  Color _statusColor(String s) => switch (s) {
    'completed' => AetherStatus.success,
    'failed'    => AetherStatus.danger,
    'running'   => AetherStatus.warning,
    _           => AetherAdaptive.tertiary,
  };

  String _fmt(Duration d) {
    if (d.inSeconds < 60) return '${d.inSeconds}s';
    if (d.inMinutes < 60) return '${d.inMinutes}dk';
    return '${d.inHours}sa';
  }
}

// ── Workflow detay ────────────────────────────────────────────

class _WorkflowDetailSheet extends StatelessWidget {
  final rust.WorkflowStatusResponse workflow;
  final VoidCallback onRetry;
  const _WorkflowDetailSheet({required this.workflow, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      maxChildSize: 0.9,
      builder: (_, ctrl) => Container(
        padding: const EdgeInsets.all(20),
        child: ListView(controller: ctrl, children: [
          Center(child: Container(width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: AetherAdaptive.hairline,
                  borderRadius: BorderRadius.circular(2)))),
          Text(context.l10n.workflowDetail,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          _Row(context.l10n.workflowId, workflow.workflowId),
          _Row('Ad',          workflow.name),
          _Row('Durum',       workflow.status),
          if (workflow.error != null)
            _Row('Hata', workflow.error!, errorColor: true),
          const SizedBox(height: 16),
          if (workflow.status != 'running')
            SizedBox(width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.replay, size: 18),
                label: Text(context.l10n.restartWorkflow,
                    style: TextStyle()),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AetherStatus.warning),
              ),
            ),
          const SizedBox(height: 10),
          SizedBox(width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: workflow.workflowId));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.workflowIdCopied),
                  duration: Duration(seconds: 1),
                ));
              },
              icon: const Icon(Icons.copy, size: 16, color: AetherStatus.warning),
              label: Text(context.l10n.copyId,
                  style: TextStyle(color: AetherStatus.warning)),
              style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AetherStatus.warning)),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Küçük yardımcılar ─────────────────────────────────────────

class _KindChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _KindChip({required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: selected ? AetherStatus.warning : AetherThemeTokens.of(context).panel,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: selected ? AetherStatus.warning : AetherAdaptive.hairline),
      ),
      child: Text(label,
          style: TextStyle(
              color: selected ? AetherThemeTokens.of(context).onAccent : AetherAdaptive.tertiary,
              fontSize: 11, fontWeight: FontWeight.w600)),
    ),
  );
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final bool errorColor;
  const _Row(this.label, this.value, {this.errorColor = false});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AetherColorPrimitives.neutral300,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110,
          child: Text(label,
              style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 13))),
      Expanded(child: Text(value,
          style: TextStyle(
              color: errorColor ? AetherStatus.danger : null,
              fontSize: 13))),
    ]),
  );
}

InputDecoration _inputDeco(String label, String hint) => InputDecoration(
  labelText: label,
  hintText: hint,
  labelStyle: const TextStyle(color: AetherAdaptive.tertiary),
  hintStyle: const TextStyle(color: AetherAdaptive.tertiary),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AetherAdaptive.hairline),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AetherStatus.warning),
  ),
  filled: true,
  fillColor: AetherColorPrimitives.neutral300,
);
