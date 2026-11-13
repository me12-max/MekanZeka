part of 'workflow_screen.dart';

/// Toplu işlemler. "Yeniden başlat" yalnızca adım tanımı önbellekte olan,
/// başarısız workflow'larda çalışır; önbelleği olmayanlar atlanır ve sayılır.
extension _WorkflowBulk on _WorkflowScreenState {
  List<rust.WorkflowStatusResponse> get _selectedWorkflows => [
        for (final w in _visible)
          if (_tools.selection.contains(w.workflowId)) w,
      ];

  List<BulkAction> _bulkActions() {
    final failed = _selectedWorkflows.where((w) => w.status == 'failed').length;
    return [
      BulkAction(
        label: context.l10n.restartCount(failed),
        icon: Icons.replay,
        enabled: failed > 0,
        onPressed: _bulkRestart,
      ),
      BulkAction(
        label: context.l10n.copyIdBulk,
        icon: Icons.copy,
        onPressed: _bulkCopy,
      ),
    ];
  }

  Future<void> _bulkRestart() async {
    final targets =
        _selectedWorkflows.where((w) => w.status == 'failed').toList();
    if (targets.isEmpty) return;
    final ok = await confirmBulk(
      context,
      title: context.l10n.restartWorkflowsTitle(targets.length),
      message: context.l10n.restartWorkflowsBody,
      confirmLabel: context.l10n.restart,
    );
    if (!ok || !mounted) return;
    final svc = ServiceScope.of(context).workflow;
    final r = await runBulk(targets, (w) async {
      final steps = _stepsCache[w.workflowId];
      if (steps == null) return false;
      final resp = await svc.start(name: w.name, steps: steps);
      _stepsCache[resp.workflowId] = steps;
      await _persistStepCache(resp.workflowId, steps);
      return true;
    });
    if (!mounted) return;
    _tools.selection.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(r.summary('yeniden başlatıldı', noun: 'workflow'))),
    );
    _load();
  }

  Future<void> _bulkCopy() async {
    final ids = _selectedWorkflows.map((w) => w.workflowId).join('\n');
    await Clipboard.setData(ClipboardData(text: ids));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.workflowIdsCopied(_selectedWorkflows.length))),
    );
  }
}
