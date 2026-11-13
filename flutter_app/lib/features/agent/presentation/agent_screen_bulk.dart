part of 'agent_screen.dart';

/// Toplu işlemler. Bilinçli olarak TOPLU ONAY yok: onay, işlem başına gözden
/// geçirilmesi gereken bir yönetişim kararıdır; yalnızca toplu reddetme var.
extension _AgentBulk on _AgentScreenState {
  List<rust.AgentStatusResponse> get _selectedAgents => [
        for (final a in _visible)
          if (_tools.selection.contains(a.executionId)) a,
      ];

  List<BulkAction> _bulkActions() {
    final pending =
        _selectedAgents.where((a) => a.pendingApprovalId != null).length;
    return [
      BulkAction(
        label: context.l10n.rejectCount(pending),
        icon: Icons.block,
        destructive: true,
        enabled: pending > 0,
        onPressed: _bulkReject,
      ),
      BulkAction(
        label: context.l10n.copyIdBulk,
        icon: Icons.copy,
        onPressed: _bulkCopy,
      ),
    ];
  }

  Future<void> _bulkReject() async {
    final targets =
        _selectedAgents.where((a) => a.pendingApprovalId != null).toList();
    if (targets.isEmpty) return;
    final ok = await confirmBulk(
      context,
      title: context.l10n.rejectApprovalsTitle(targets.length),
      message: context.l10n.rejectApprovalsBody,
      confirmLabel: context.l10n.reject,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final svc = ServiceScope.of(context).agent;
    final r = await runBulk(targets, (a) async {
      await svc.reject(a.pendingApprovalId!);
      return true;
    });
    if (!mounted) return;
    _tools.selection.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(r.summary('reddedildi', noun: 'onay'))),
    );
    _load();
  }

  Future<void> _bulkCopy() async {
    final ids = _selectedAgents.map((a) => a.executionId).join('\n');
    await Clipboard.setData(ClipboardData(text: ids));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.agentIdsCopied(_selectedAgents.length))),
    );
  }
}
