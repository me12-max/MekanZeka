// ============================================================
// flutter_app/lib/screens/approvals_screen.dart
//
// B5 / Faz 1c — Bekleyen Onaylar
//
// SecurityGovernor bir çağrıya "RequiresApproval" dediğinde agent
// duraklar. Bu ekran o çağrıları KOMUTUN KENDİSİYLE (argümanlar dahil)
// gösterir; kullanıcı onaylar ya da reddeder.
//   • Onayla  → çağrı çalışır, agent kalan adımlarla devam eder.
//               (Yanlışlıkla dokunmaya karşı onay penceresi var.)
//   • Reddet  → execution kalıcı olarak reddedilir, hiçbir şey çalışmaz.
// Onaylar uygulama kapansa da korunur; ~60 dk sonra otomatik reddedilir.
//
// Not: Kesin yasaklı komutlar (ör. `sh -c`) buraya HİÇ düşmez — politika
// onları baştan reddeder.
// ============================================================

import 'package:flutter/material.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/mekan_theme.dart';
import '../../../core/approval_format.dart';
import '../../../core/lifecycle_poller.dart';
import '../../../src/rust/api/mekanzeka.dart' as rust;

import '../../../ui/widgets/mekan_state_views.dart';
import '../../../l10n/app_localizations.dart';
class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  List<rust.PendingApproval> _items = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};
  late final LifecyclePoller _poller;

  @override
  void initState() {
    super.initState();
    _poller = LifecyclePoller(
      interval: const Duration(seconds: 3),
      onTick: () => _load(silent: true),
    );
    // initState içinde InheritedWidget'a (ServiceScope) erişilemez; ilk
    // yoklama çerçeve çizildikten sonra başlar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _poller.start();
    });
  }

  @override
  void dispose() {
    _poller.stop();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final items = await ServiceScope.of(context).agent.listPendingApprovals();
      // En eski önce: ilk bekleyen en üstte.
      items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (!mounted) return;
      setState(() {
        _items = items;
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

  Future<void> _respond(rust.PendingApproval item, bool approved) async {
    if (_busy.contains(item.id)) return;

    if (approved) {
      final ok = await _confirmApprove(item);
      if (ok != true || !mounted) return;
    }
    // await'lerden önce al: sonrasında context kullanılmaz.
    final agent = ServiceScope.of(context).agent;

    setState(() {
      _busy.add(item.id);
      // Optimistic: hide card immediately so it cannot "return" on next poll race.
      _items = _items.where((e) => e.id != item.id).toList();
    });
    try {
      if (approved) {
        await agent.approve(item.id);
      } else {
        await agent.reject(item.id);
      }
      if (!mounted) return;
      final t = MekanThemeTokens.of(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(approved
            ? 'Onaylandı — agent devam ediyor.'
            : 'Reddedildi — hiçbir şey çalıştırılmadı.'),
        backgroundColor: t.accent,
      ));
    } catch (e) {
      if (!mounted) return;
      final isLight = Theme.of(context).brightness == Brightness.light;
      final danger =
          isLight ? MekanLightStatus.danger : MekanStatus.danger;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(userFacingError(e, context.l10n)),
        backgroundColor: danger,
      ));
      // Restore list from server if respond failed.
      await _load(silent: true);
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
      // Delayed refresh so backend can drop the pending row.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) await _load(silent: true);
    }
  }

  Future<bool?> _confirmApprove(rust.PendingApproval item) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MekanThemeTokens.of(context).panel,
        title: Text(context.l10n.runCommandTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CommandBox(text: commandLine(item.toolName, item.arguments)),
            const SizedBox(height: MekanSpacing.md),
            Text(
              context.l10n.runCommandBody,
              style: TextStyle(color: MekanThemeTokens.of(context).textSecondary, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.dialogDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.runAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    final t = MekanThemeTokens.of(context);
    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        title: Text(context.l10n.pendingApprovals),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: context.l10n.refresh,
            onPressed: () => _load(),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const MekanLoadingView();
    }

    if (_error != null && _items.isEmpty) {
      return MekanErrorView(
        title: context.l10n.errorGeneric,
        message: _error,
        onRetry: () => _load(),
      );
    }

    if (_items.isEmpty) {
      return MekanEmptyView(
        icon: Icons.verified_user_outlined,
        title: context.l10n.noPendingApprovals,
        message: context.l10n.approvalsEmptyHint,
        actionLabel: context.l10n.refresh,
        onAction: () => _load(),
      );
    }

    final children = <Widget>[];

    if (_error != null) {
      // Stale data + soft warning banner (list still usable)
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: MekanSpacing.md),
        child: Text(
          context.l10n.listRefreshFailed('$_error'),
          style: TextStyle(
            color: Theme.of(context).brightness == Brightness.light
                ? MekanLightStatus.warning
                : MekanStatus.warning,
            fontSize: 12,
          ),
        ),
      ));
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in _items) {
      children.add(_ApprovalCard(
        item: item,
        nowMs: now,
        busy: _busy.contains(item.id),
        onApprove: () => _respond(item, true),
        onReject: () => _respond(item, false),
      ));
      children.add(const SizedBox(height: MekanSpacing.md));
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(MekanSpacing.lg),
        children: children,
      ),
    );
  }
}

// ── Kart ──────────────────────────────────────────────────────

class _ApprovalCard extends StatelessWidget {
  final rust.PendingApproval item;
  final int nowMs;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _ApprovalCard({
    required this.item,
    required this.nowMs,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = remainingLabel(item.createdAt, nowMs);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MekanSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.gpp_maybe_outlined,
                  color: (Theme.of(context).brightness == Brightness.light ? MekanLightStatus.warning : MekanStatus.warning), size: 20),
              const SizedBox(width: MekanSpacing.sm),
              Expanded(
                child: Text(
                  item.objective.isEmpty ? '(hedef belirtilmemiş)' : item.objective,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: MekanThemeTokens.of(context).textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
              ),
            ]),
            const SizedBox(height: MekanSpacing.xs),
            Text(
              [
                ageLabel(item.createdAt, nowMs),
                if (remaining != null) remaining else 'süresi doluyor',
              ].join(' · '),
              style: TextStyle(color: MekanThemeTokens.of(context).textTertiary, fontSize: 11),
            ),
            const SizedBox(height: MekanSpacing.md),
            _CommandBox(text: commandLine(item.toolName, item.arguments)),
            const SizedBox(height: MekanSpacing.sm),
            Text(
              item.reason,
              style: TextStyle(color: MekanThemeTokens.of(context).textSecondary, fontSize: 12),
            ),
            const SizedBox(height: MekanSpacing.lg),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: (Theme.of(context).brightness == Brightness.light ? MekanLightStatus.danger : MekanStatus.danger),
                    side: BorderSide(color: (Theme.of(context).brightness == Brightness.light ? MekanLightStatus.danger : MekanStatus.danger)),
                  ),
                  onPressed: busy ? null : onReject,
                  icon: const Icon(Icons.close),
                  label: Text(context.l10n.reject),
                ),
              ),
              const SizedBox(width: MekanSpacing.md),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: (Theme.of(context).brightness == Brightness.light ? MekanLightStatus.success : MekanStatus.success)),
                  onPressed: busy ? null : onApprove,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(context.l10n.approve),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Komutu monospace, seçilebilir ve kaydırılabilir kutuda gösterir
/// (uzun komutlar kırpılmaz — onaylamadan önce TAMAMI görülmeli).
class _CommandBox extends StatelessWidget {
  final String text;
  const _CommandBox({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 160),
      padding: const EdgeInsets.all(MekanSpacing.md),
      decoration: BoxDecoration(
        color: MekanThemeTokens.of(context).elevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: MekanThemeTokens.of(context).border),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          text,
          style: TextStyle(
            color: MekanThemeTokens.of(context).textPrimary,
            fontFamily: 'monospace',
            fontSize: 12.5,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
