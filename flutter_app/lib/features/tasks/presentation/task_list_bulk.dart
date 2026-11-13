part of 'task_list_screen.dart';

/// Toplu işlemler: seçili (ve görünen) görevler üzerinde.
extension _TaskBulk on _TaskListScreenState {
  List<rust.TaskStatusResponse> get _selectedTasks => [
        for (final t in _filtered)
          if (_tools.selection.contains(t.taskId)) t,
      ];

  List<BulkAction> _bulkActions() {
    final sel = _selectedTasks;
    final cancellable = sel.where((t) => isTaskCancellable(t.state)).length;
    final failed = sel.where((t) => t.state == 'Failed').length;
    return [
      BulkAction(
        label: context.l10n.cancelCount(cancellable),
        icon: Icons.stop_circle_outlined,
        destructive: true,
        enabled: cancellable > 0,
        onPressed: _bulkCancel,
      ),
      BulkAction(
        label: context.l10n.retryCount(failed),
        icon: Icons.replay,
        enabled: failed > 0,
        onPressed: _bulkRetry,
      ),
      BulkAction(
        label: context.l10n.copyIdBulk,
        icon: Icons.copy,
        onPressed: _bulkCopy,
      ),
    ];
  }

  void _bulkDone(BulkResult r, String doneLabel) {
    _tools.selection.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(r.summary(doneLabel, noun: 'görev'))),
    );
    _load();
  }

  Future<void> _bulkCancel() async {
    final targets =
        _selectedTasks.where((t) => isTaskCancellable(t.state)).toList();
    if (targets.isEmpty) return;
    final ok = await confirmBulk(
      context,
      title: context.l10n.cancelTasksTitle(targets.length),
      message: context.l10n.cancelTasksBody,
      confirmLabel: context.l10n.cancelAction,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final svc = ServiceScope.of(context).task;
    final r = await runBulk(targets, (t) => svc.cancel(t.taskId));
    if (mounted) _bulkDone(r, 'iptal edildi');
  }

  Future<void> _bulkRetry() async {
    final targets = _selectedTasks.where((t) => t.state == 'Failed').toList();
    if (targets.isEmpty) return;
    final svc = ServiceScope.of(context).task;
    final r = await runBulk(targets, (t) async {
      await svc.resubmit(t.taskId);
      return true;
    });
    if (mounted) _bulkDone(r, 'yeniden kuyruğa alındı');
  }

  Future<void> _bulkCopy() async {
    final ids = _selectedTasks.map((t) => t.taskId).join('\n');
    await Clipboard.setData(ClipboardData(text: ids));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.taskIdsCopied(_selectedTasks.length))),
    );
  }
}
