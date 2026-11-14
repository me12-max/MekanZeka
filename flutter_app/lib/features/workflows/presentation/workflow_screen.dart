// ============================================================
// flutter_app/lib/screens/workflow_screen.dart
//
// Faz-1 UI — Workflow yönetimi
//   • Yeni workflow oluştur (adım ekleyerek)
//   • Çalışan/tamamlanan workflow'ları listele
//   • Workflow detayı (durum, adımlar, süre)
// ============================================================

import '../../../state/bulk.dart';
import '../../../state/list_query.dart';
import '../../../state/list_tools.dart';
import '../../../ui/widgets/aether_bulk_bar.dart';
import '../../../ui/widgets/aether_list_header.dart';
import '../../../ui/widgets/load_error_banner.dart';
import 'dart:convert';
import '../../../core/lifecycle_poller.dart';
import '../../../core/app_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../application/service_scope.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../../ui/design/aether_theme.dart';

import '../../../core/app_log.dart';
import '../../../ui/widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';

part 'workflow_builder.dart';
part 'workflow_cards.dart';
part 'workflow_bulk.dart';

class WorkflowScreen extends StatefulWidget {
  const WorkflowScreen({super.key, this.embedded = false});

  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;
  @override
  State<WorkflowScreen> createState() => _WorkflowScreenState();
}

class _WorkflowScreenState extends State<WorkflowScreen> {
  List<rust.WorkflowStatusResponse> _workflows = [];
  final _tools = ListToolsController(scope: 'workflows');
  bool   _loading = true;
  late final LifecyclePoller _poller;

  // Rust tarafı bir workflow'un orijinal adım tanımını geri döndürmüyor
  // (WorkflowStatusResponse sadece durum metadata'sı taşıyor) — bu yüzden
  // "yeniden çalıştır" için adımları burada, uygulama oturumu boyunca
  // client-side önbelleğe alıyoruz. NOT: Uygulama yeniden başlatılırsa bu
  // önbellek sıfırlanır; o durumda eski bir workflow retry edilemez,
  // yeniden oluşturulması gerekir.
  final Map<String, List<rust.WorkflowStepRequest>> _stepsCache = {};

  @override
  void initState() {
    super.initState();
    _tools.load();
    _restoreStepCache();
    _load();
    _poller = LifecyclePoller(interval: const Duration(seconds: 3), onTick: () => _load(silent: true));
    _poller.start();
  }

  final _loadError = LoadErrorBanner();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadError.attach(context);
  }

  @override
  void dispose() { _poller.stop(); _loadError.dispose(); _tools.dispose(); super.dispose(); }

  Future<void> _restoreStepCache() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith('workflow_steps_'))) {
      final workflowId = key.substring('workflow_steps_'.length);
      final raw = prefs.getStringList(key) ?? const [];
      final steps = <rust.WorkflowStepRequest>[];
      for (final value in raw) {
        try {
          final m = jsonDecode(value) as Map<String, dynamic>;
          steps.add(rust.WorkflowStepRequest(
            id: m['id'].toString(), name: m['name'].toString(),
            kind: m['kind'].toString(), entrypoint: m['entrypoint']?.toString(),
            dependsOn: (m['dependsOn'] as List? ?? const []).map((e) => e.toString()).toList(),
            retryable: m['retryable'] == true,
          ));
        } catch (e, st) {
          AppLog.warn('Bozuk workflow adımı atlandı ($workflowId)', e, st);
        }
      }
      if (steps.isNotEmpty) _stepsCache[workflowId] = steps;
    }
  }

  Future<void> _persistStepCache(String workflowId, List<rust.WorkflowStepRequest> steps) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('workflow_steps_$workflowId', steps.map((s) => jsonEncode({
      'id': s.id, 'name': s.name, 'kind': s.kind, 'entrypoint': s.entrypoint,
      'dependsOn': s.dependsOn, 'retryable': s.retryable,
    })).toList());
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final wf = await ServiceScope.read(context).workflow.list(limit: 50);
      _loadError.clear();
      if (mounted) {
        _tools.selection.prune(wf.map((w) => w.workflowId));
        setState(() { _workflows = wf; _loading = false; });
      }
    } catch (e) {
      _loadError.report(e, onRetry: _load);
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onWorkflowCreated(rust.WorkflowStartResponse resp, List<rust.WorkflowStepRequest> steps) {
    _stepsCache[resp.workflowId] = steps;
    _persistStepCache(resp.workflowId, steps);
    _load();
  }

  Future<void> _retry(rust.WorkflowStatusResponse wf) async {
    final steps = _stepsCache[wf.workflowId];
    if (steps == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.stepsCacheMissing),
        backgroundColor: Theme.of(context).brightness == Brightness.light ? AetherLightStatus.danger : AetherStatus.danger,
      ));
      return;
    }
    try {
      final resp = await ServiceScope.of(context).workflow.start(name: wf.name, steps: steps);
      _stepsCache[resp.workflowId] = steps;
      await _persistStepCache(resp.workflowId, steps);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.workflowRestarted),
        backgroundColor: AetherStatus.warning,
      ));
      _load();
    } catch (e, st) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.l10n.restartFailed(reportError(e, st, where: 'Workflow yeniden başlatma', l10n: context.l10n))),
        backgroundColor: Theme.of(context).brightness == Brightness.light ? AetherLightStatus.danger : AetherStatus.danger,
      ));
    }
  }

  void _showBuilder() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AetherThemeTokens.of(context).panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _WorkflowBuilderSheet(onCreated: _onWorkflowCreated),
    );
  }

  static const _filters = <(String, String)>[
    ('all', 'Tümü'),
    ('running', 'Çalışan'),
    ('completed', 'Tamamlanan'),
    ('failed', 'Hata'),
  ];

  List<rust.WorkflowStatusResponse> get _visible => applyListQuery(
        _workflows,
        _tools.query,
        matches: (w, f) => f == 'all' || w.status == f,
        searchText: (w) => '${w.workflowId} ${w.name} ${w.status} ${w.error ?? ''}',
        time: (w) => w.startedAt,
        status: (w) => w.status,
      );

  Widget _list() {
    return ListenableBuilder(
      listenable: Listenable.merge([_tools, _tools.selection]),
      builder: (context, _) {
        final items = _visible;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AetherListHeader(
              tools: _tools,
              searchHint: 'Workflow ara (ad, ID, durum)',
              filters: [
                for (final f in _filters)
                  ListFilterOption(
                    f.$1,
                    f.$2,
                    _workflows.where((w) => f.$1 == 'all' || w.status == f.$1).length,
                  ),
              ],
            ),
            Expanded(
              child: items.isEmpty
                  ? AetherEmptyView(
                      icon: Icons.search_off,
                      message: context.l10n.noWorkflowMatchesFilter,
                      actionLabel: context.l10n.clearFilter,
                      onAction: _tools.reset,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                      itemCount: items.length,
                      itemBuilder: (_, i) => AetherSelectable(
                        id: items[i].workflowId,
                        selection: _tools.selection,
                        child: _WorkflowCard(
                          workflow: items[i],
                          onTap: () => _showDetail(items[i]),
                          onRetry: () => _retry(items[i]),
                        ),
                      ),
                    ),
            ),
            AetherBulkBar(
              selection: _tools.selection,
              visibleIds: [for (final w in items) w.workflowId],
              actions: _bulkActions(),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: Colors.transparent,
        title: Text(context.l10n.workflowManagement,
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AetherAdaptive.secondary),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _tools.selection,
        builder: (_, __) => _tools.selection.active
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                onPressed: _showBuilder,
                backgroundColor: AetherStatus.warning,
                icon: const Icon(Icons.account_tree),
                label: Text(context.l10n.newWorkflow, style: TextStyle()),
              ),
      ),
      body: Column(
        children: [
          LoadErrorBannerView(banner: _loadError),
          Expanded(
            child: _loading
          ? const AetherLoadingView()
          : _workflows.isEmpty
              ? AetherEmptyView(
                  icon: Icons.account_tree_outlined,
                  message:
                      context.l10n.workflowEmpty,
                  actionLabel: context.l10n.newWorkflow,
                  onAction: _showBuilder,
                )
              : _list(),
          ),
        ],
      ),
    );
  }

  void _showDetail(rust.WorkflowStatusResponse wf) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AetherThemeTokens.of(context).panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _WorkflowDetailSheet(
        workflow: wf,
        onRetry: () {
          Navigator.pop(context);
          _retry(wf);
        },
      ),
    );
  }
}
