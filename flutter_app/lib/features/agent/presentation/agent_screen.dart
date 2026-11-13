// ============================================================
// flutter_app/lib/screens/agent_screen.dart
//
// Faz-1 UI — Agent yönetimi
//   • Yeni agent başlat (objective + ayarlar)
//   • Aktif/tamamlanmış execution'ları listele
//   • Execution detayı (durum, süre, hata)
// ============================================================

import '../../../state/bulk.dart';
import '../../../state/list_query.dart';
import '../../../state/list_tools.dart';
import '../../../ui/localized_labels.dart';
import '../../../ui/widgets/aether_bulk_bar.dart';
import '../../../ui/widgets/aether_list_header.dart';
import '../../../ui/widgets/load_error_banner.dart';
import '../../../core/lifecycle_poller.dart';
import '../../../core/agent_capabilities.dart';
import '../../../core/app_error.dart';
import 'approvals_screen.dart';
import 'audit_screen.dart';
import 'package:flutter/material.dart';
import '../../../core/app_log.dart';
import 'package:flutter/services.dart';
import '../../../application/service_scope.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../../ui/design/aether_theme.dart';

import '../../../ui/widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';

part 'agent_screen_widgets.dart';
part 'agent_screen_detail.dart';
part 'agent_screen_bulk.dart';
class AgentScreen extends StatefulWidget {
  /// Doluysa ekran açılır açılmaz Yeni Agent formu bu hedefle (ve Terminal
  /// yetkisi önceden seçili olarak) açılır — Chat'ten "Agent ile yap".
  final String? initialObjective;
  const AgentScreen({super.key, this.initialObjective});
  @override
  State<AgentScreen> createState() => _AgentScreenState();
}

class _AgentScreenState extends State<AgentScreen> {
  List<rust.AgentStatusResponse> _agents = [];
  final _tools = ListToolsController(scope: 'agents');
  bool   _loading   = true;
  late final LifecyclePoller _poller;

  @override
  void initState() {
    super.initState();
    _tools.load();
    _load();
    _poller = LifecyclePoller(interval: const Duration(seconds: 3), onTick: () => _load(silent: true));
    _poller.start();
    final objective = widget.initialObjective;
    if (objective != null && objective.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showNewAgentDialog(
          objective: objective,
          caps: const {kTerminalCapabilityId},
        );
      });
    }
  }

  final _loadError = LoadErrorBanner();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadError.attach(context);
  }

  @override
  void dispose() { _poller.stop(); _loadError.dispose(); _tools.dispose(); super.dispose(); }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final agents = await ServiceScope.read(context).agent.listAgents(limit: 50);
      _loadError.clear();
      if (mounted) {
        _tools.selection.prune(agents.map((a) => a.executionId));
        setState(() { _agents = agents; _loading = false; });
      }
    } catch (e) {
      _loadError.report(e, onRetry: _load);
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showNewAgentDialog({String? objective, Set<String> caps = const {}}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AetherThemeTokens.of(context).panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _NewAgentSheet(
        onCreated: _load,
        initialObjective: objective,
        initialCaps: caps,
      ),
    );
  }

  static const _filters = <(String, String)>[
    ('all', 'Tümü'),
    ('running', 'Çalışan'),
    ('pending_approval', 'Onay bekleyen'),
    ('completed', 'Tamamlanan'),
    ('failed', 'Hata'),
  ];

  List<rust.AgentStatusResponse> get _visible => applyListQuery(
        _agents,
        _tools.query,
        matches: (a, f) => f == 'all' || a.status == f,
        searchText: (a) =>
            '${a.executionId} ${a.agentId} ${a.objective} ${a.status} ${a.error ?? ''}',
        time: (a) => a.startedAt,
        status: (a) => a.status,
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
              searchHint: 'Agent ara (hedef, ID, durum)',
              filters: [
                for (final f in _filters)
                  ListFilterOption(
                    f.$1,
                    f.$2,
                    _agents.where((a) => f.$1 == 'all' || a.status == f.$1).length,
                  ),
              ],
            ),
            Expanded(
              child: items.isEmpty
                  ? AetherEmptyView(
                      icon: Icons.search_off,
                      message: context.l10n.noAgentMatchesFilter,
                      actionLabel: context.l10n.clearFilter,
                      onAction: _tools.reset,
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                      itemCount: items.length,
                      itemBuilder: (_, i) => AetherSelectable(
                        id: items[i].executionId,
                        selection: _tools.selection,
                        child: _AgentCard(
                          agent: items[i],
                          onTap: () => _showDetail(items[i]),
                        ),
                      ),
                    ),
            ),
            AetherBulkBar(
              selection: _tools.selection,
              visibleIds: [for (final a in items) a.executionId],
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
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(context.l10n.agentManagement,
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
                onPressed: _showNewAgentDialog,
                backgroundColor: AetherAccent.primary,
                icon: const Icon(Icons.smart_toy, color: AetherAccent.onAccent),
                label: Text(context.l10n.newAgent, style: TextStyle(color: AetherAccent.onAccent)),
              ),
      ),
      body: Column(
        children: [
          LoadErrorBannerView(banner: _loadError),
          Expanded(
            child: _loading
          ? const AetherLoadingView()
          : _agents.isEmpty
              ? AetherEmptyView(
                  icon: Icons.smart_toy_outlined,
                  message: context.l10n.agentEmpty,
                  actionLabel: context.l10n.newAgent,
                  onAction: _showNewAgentDialog,
                )
              : _list(),
          ),
        ],
      ),
    );
  }

  void _showDetail(rust.AgentStatusResponse agent) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AetherThemeTokens.of(context).panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AgentDetailSheet(agent: agent),
    );
  }
}

// ── Yeni Agent formu ──────────────────────────────────────────

