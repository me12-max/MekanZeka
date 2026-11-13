// ============================================================
// flutter_app/lib/screens/remote_screen.dart
//
// Faz-1 UI — Cluster / Remote yönetimi
//   • Cluster sağlık durumu
//   • Node listesi (IP, kapasite, CPU/bellek)
//   • Yeni node kayıt
// ============================================================

import '../../../ui/widgets/load_error_banner.dart';
import '../../../core/lifecycle_poller.dart';
import '../../../core/app_error.dart';
import 'package:flutter/material.dart';
import '../../../ui/widgets/aether_state_views.dart';
import '../../../application/service_scope.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../../ui/design/aether_theme.dart';
import '../../../l10n/app_localizations.dart';
part 'remote_widgets.dart';

class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key, this.embedded = false});

  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;
  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  rust.ClusterStatusResponse? _cluster;
  bool   _loading = true;
  late final LifecyclePoller _poller;

  @override
  void initState() {
    super.initState();
    _load();
    _poller = LifecyclePoller(interval: const Duration(seconds: 5), onTick: () => _load(silent: true));
    _poller.start();
  }

  final _loadError = LoadErrorBanner();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadError.attach(context);
  }

  @override
  void dispose() { _poller.stop(); _loadError.dispose(); super.dispose(); }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final c = await ServiceScope.read(context).remote.clusterStatus();
      _loadError.clear();
      if (mounted) setState(() { _cluster = c; _loading = false; });
    } catch (e) {
      _loadError.report(e, onRetry: _load);
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showRegisterDialog() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AetherThemeTokens.of(context).panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RegisterNodeSheet(onRegistered: _load),
    );
  }

  @override
  Widget build(BuildContext context) {

    final health     = _cluster?.health ?? 'unknown';
    final healthColor = _healthColor(health);

    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Cluster / Remote',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AetherAdaptive.secondary),
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showRegisterDialog,
        backgroundColor: AetherColorPrimitives.teal400,
        icon: const Icon(Icons.add_link, color: AetherAccent.onAccent),
        label: Text(context.l10n.addNode, style: TextStyle(color: AetherAccent.onAccent)),
      ),
      body: Column(
        children: [
          LoadErrorBannerView(banner: _loadError),
          Expanded(
            child: _loading
          ? const AetherLoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                // ── Cluster genel durum kartı ──────────────
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AetherThemeTokens.of(context).panel,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: healthColor.withOpacity(0.4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Container(
                          width: 10, height: 10,
                          decoration: BoxDecoration(
                            color: healthColor,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(
                              color: healthColor.withOpacity(0.5),
                              blurRadius: 6,
                            )],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _healthLabel(health),
                          style: TextStyle(
                            color: healthColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const Spacer(),
                        if (_cluster?.hasQuorum == true)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AetherStatus.success.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text('Quorum ✓',
                                style: TextStyle(
                                    color: AetherStatus.success, fontSize: 11)),
                          ),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        _StatPill(
                          label: context.l10n.totalNodes,
                          value: '${_cluster?.total ?? 0}',
                          color: AetherAdaptive.secondary,
                        ),
                        const SizedBox(width: 10),
                        _StatPill(
                          label: context.l10n.healthy,
                          value: '${_cluster?.healthy ?? 0}',
                          color: AetherStatus.success,
                        ),
                        if (_cluster?.leader != null) ...[
                          const SizedBox(width: 10),
                          _StatPill(
                            label: context.l10n.leader,
                            value: (_cluster!.leader!)
                                .substring(0, 8)
                                .toUpperCase(),
                            color: AetherColorPrimitives.teal400,
                          ),
                        ],
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ── Node listesi ──────────────────────────────
                Text(context.l10n.nodes,
                    style: TextStyle(color: AetherAdaptive.secondary,
                        fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),

                if (_cluster?.nodes.isEmpty ?? true)
                  _EmptyNodes(onAdd: _showRegisterDialog)
                else
                  ...(_cluster!.nodes.map((n) => _NodeCard(node: n))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _healthColor(String h) => switch (h) {
    'Healthy'  => AetherStatus.success,
    'Degraded' => AetherStatus.warning,
    'Critical' => AetherStatus.danger,
    _          => AetherAdaptive.tertiary,
  };

  String _healthLabel(String h) => switch (h) {
    'Healthy'  => 'Cluster Sağlıklı',
    'Degraded' => 'Cluster Bozuk',
    'Critical' => 'Cluster Kritik',
    _          => context.l10n.statusUnknown,
  };
}

// ── Node kartı ─────────────────────────────────────────────────

