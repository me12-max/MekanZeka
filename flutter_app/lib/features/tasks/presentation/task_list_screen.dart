// AetherOS — Task Center (AOS-UI-06)
// Task list via TaskService.
// Surfaces resolve via Theme / AetherThemeTokens (light default).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../core/lifecycle_poller.dart';
import '../../../state/bulk.dart';
import '../../../state/list_query.dart';
import '../../../state/list_tools.dart';
import '../../../ui/widgets/aether_bulk_bar.dart';
import '../../../ui/widgets/aether_list_header.dart';
import '../../../ui/widgets/load_error_banner.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../../ui/design/aether_theme.dart';
import '../domain/task_state.dart';
import 'submit_task_screen.dart';

import '../../../ui/widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';
/// Süzgeçler: Tümü / Aktif / Onay bekleyen / Tamamlanan / Hata

part 'task_list_filters.dart';
part 'task_list_card.dart';
part 'task_list_detail.dart';
part 'task_list_bulk.dart';

enum TaskCenterFilter { all, active, awaitingApproval, completed, failed }

extension on TaskCenterFilter {
  String get label => switch (this) {
        TaskCenterFilter.all => 'Tümü',
        TaskCenterFilter.active => 'Aktif',
        TaskCenterFilter.awaitingApproval => 'Onay bekleyen',
        TaskCenterFilter.completed => 'Tamamlanan',
        TaskCenterFilter.failed => 'Hata',
      };

  bool matches(String state) => switch (this) {
        TaskCenterFilter.all => true,
        TaskCenterFilter.active => kActiveTaskStates.contains(state),
        TaskCenterFilter.awaitingApproval =>
          kApprovalTaskStates.contains(state),
        TaskCenterFilter.completed => state == 'Completed',
        TaskCenterFilter.failed => state == 'Failed',
      };
}

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key, this.embedded = false});

  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  List<rust.TaskStatusResponse> _tasks = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;
  final _tools = ListToolsController(scope: 'tasks');
  late final LifecyclePoller _poller;
  final _loadError = LoadErrorBanner();

  @override
  void initState() {
    super.initState();
    _tools.load();
    _load();
    _poller = LifecyclePoller(
      interval: const Duration(seconds: 3),
      onTick: () => _load(silent: true),
    );
    _poller.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadError.attach(context);
  }

  @override
  void dispose() {
    _poller.stop();
    _loadError.dispose();
    _tools.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _refreshing = true;
        if (_tasks.isEmpty) _loading = true;
        _error = null;
      });
    }
    try {
      final tasks = await ServiceScope.read(context).task.list(limit: 100);
      _loadError.clear();
      if (!mounted) return;
      _tools.selection.prune(tasks.map((t) => t.taskId));
      setState(() {
        _tasks = tasks;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e, st) {
      _loadError.report(e, onRetry: _load);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = reportError(e, st, where: 'Görev listesi', l10n: context.l10n);
      });
    }
  }

  List<rust.TaskStatusResponse> get _filtered => applyListQuery(
        _tasks,
        _tools.query,
        matches: (t, f) => _filterOf(f).matches(t.state),
        searchText: (t) => '${t.taskId} ${t.state} ${t.errorMessage ?? ''}',
        time: (t) => t.createdAt,
        status: (t) => t.state,
      );

  TaskCenterFilter _filterOf(String id) => TaskCenterFilter.values
      .firstWhere((f) => f.name == id, orElse: () => TaskCenterFilter.all);

  int _count(TaskCenterFilter f) =>
      _tasks.where((t) => f.matches(t.state)).length;

  Future<void> _retry(rust.TaskStatusResponse task) async {
    final t = AetherThemeTokens.of(context);
    try {
      final newTaskId = await ServiceScope.of(context).task.resubmit(task.taskId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.taskRequeued(newTaskId.substring(0, 8)),
          ),
          backgroundColor: t.accent,
        ),
      );
      await _load();
    } catch (e, st) {
      if (!mounted) return;
      final isLight = Theme.of(context).brightness == Brightness.light;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.retryFailed(reportError(e, st, where: 'Görev yeniden deneme', l10n: context.l10n))),
          backgroundColor:
              isLight ? AetherLightStatus.danger : AetherStatus.danger,
        ),
      );
    }
  }

  Future<void> _cancel(rust.TaskStatusResponse task) async {
    final t = AetherThemeTokens.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.cancelTaskTitle),
        content: Text(
          context.l10n.cancelTaskBody(task.taskId.length >= 8 ? task.taskId.substring(0, 8).toUpperCase() : task.taskId),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.dialogDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.cancelAction),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final cancelled = await ServiceScope.of(context).task.cancel(task.taskId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cancelled ? 'Görev iptal edildi' : 'Görev zaten tamamlanmıştı',
          ),
          backgroundColor: t.accent,
        ),
      );
      await _load();
    } catch (e, st) {
      if (!mounted) return;
      final isLight = Theme.of(context).brightness == Brightness.light;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.cancelFailed(reportError(e, st, where: 'Görev iptali', l10n: context.l10n))),
          backgroundColor:
              isLight ? AetherLightStatus.danger : AetherStatus.danger,
        ),
      );
    }
  }

  void _showDetail(rust.TaskStatusResponse task) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskDetailSheet(
        task: task,
        onRetry: () {
          Navigator.pop(context);
          _retry(task);
        },
        onCancel: () {
          Navigator.pop(context);
          _cancel(task);
        },
      ),
    );
  }

  void _openNewTask() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SubmitTaskScreen(),
      ),
    ).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {

    final t = AetherThemeTokens.of(context);

    return Scaffold(
      backgroundColor: t.canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Row(
          children: [
            Text(
              context.l10n.tasksTitle,
              style: AetherTypography.uiSubtitle.copyWith(color: t.textPrimary),
            ),
            const SizedBox(width: 8),
            _LiveDot(active: !_loading && _error == null, color: t.accent),
          ],
        ),
        actions: [
          if (_refreshing)
            Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: t.accent,
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              color: t.textSecondary,
              tooltip: context.l10n.refresh,
              onPressed: _load,
            ),
        ],
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _tools.selection,
        builder: (_, __) => _tools.selection.active
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                onPressed: _openNewTask,
                icon: const Icon(Icons.add),
                label: Text(context.l10n.newTask),
              ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoadErrorBannerView(banner: _loadError),
          AetherListHeader(
            tools: _tools,
            searchHint: 'Görev ara (ID, durum, hata)',
            filters: [
              for (final f in TaskCenterFilter.values)
                ListFilterOption(f.name, f.label, _count(f)),
            ],
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([_tools, _tools.selection]),
              builder: (_, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _body(t)),
                  AetherBulkBar(
                    selection: _tools.selection,
                    visibleIds: [for (final x in _filtered) x.taskId],
                    actions: _bulkActions(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(AetherThemeTokens t) {
    if (_loading && _tasks.isEmpty) {
      return const AetherLoadingView();
    }

    if (_error != null && _tasks.isEmpty) {
      return AetherErrorView(
        title: context.l10n.tasksLoadFailed,
        message: _error!,
        onRetry: _load,
      );
    }

    if (_filtered.isEmpty) {
      final all = _tools.query.isDefault;
      return AetherEmptyView(
        message: all
            ? 'Henüz görev yok'
            : 'Bu süzgece uyan görev yok',
        actionLabel: all ? 'Yeni görev' : 'Süzgeci temizle',
        onAction: all ? _openNewTask : _tools.reset,
      );
    }

    return RefreshIndicator(
      color: t.accent,
      backgroundColor: t.panel,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
        itemCount: _filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (ctx, i) => AetherSelectable(
          id: _filtered[i].taskId,
          selection: _tools.selection,
          child: _TaskCard(
            task: _filtered[i],
            onTap: () => _showDetail(_filtered[i]),
            onRetry: () => _retry(_filtered[i]),
            onCancel: () => _cancel(_filtered[i]),
          ),
        ),
      ),
    );
  }
}
