// AetherOS — Denetim görünümü (Workbench)
//
// Agent'ın "tam olarak ne yaptığı" kaydı + hash zincirinin bütünlük durumu.
// Zincir bozulmuşsa kayıtlar değiştirilmiş, silinmiş veya araya eklenmiş olabilir.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_error.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../design/aether_theme.dart';
import '../../widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';

part 'audit_view_integrity.dart';
part 'audit_view_events.dart';
part 'audit_view_anchor.dart';

/// Ekranda gösterilecek en yeni kayıt sayısı (performans).
const int kAuditViewLimit = 200;

typedef AuditLoader = Future<List<rust.AuditEvent>> Function();
typedef ChainVerifier = Future<rust.AuditChainStatus> Function();
typedef AnchorVerifier = Future<rust.AuditAnchorCheck> Function(String anchor);

class AuditView extends StatefulWidget {
  const AuditView({
    super.key,
    required this.loadEvents,
    required this.verifyChain,
    required this.verifyAnchor,
  });

  /// Injected from [AuditService] (composition root / sidebar).
  /// Tests pass stubs; production passes service methods.
  final AuditLoader loadEvents;
  final ChainVerifier verifyChain;
  final AnchorVerifier verifyAnchor;

  @override
  State<AuditView> createState() => _AuditViewState();
}

class _AuditSnapshot {
  const _AuditSnapshot(this.events, this.status);
  final List<rust.AuditEvent> events;
  final rust.AuditChainStatus status;
}

class _AuditViewState extends State<AuditView> {
  late Future<_AuditSnapshot> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AuditSnapshot> _load() async {
    final events = await widget.loadEvents();
    final status = await widget.verifyChain();
    return _AuditSnapshot(events, status);
  }

  void _refresh() => setState(() => _future = _load());

  void _openAnchorDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => _AnchorDialog(verify: widget.verifyAnchor),
    );
  }

  @override
  Widget build(BuildContext context) {

    return FutureBuilder<_AuditSnapshot>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const AetherLoadingView();
        }
        if (snap.hasError) {
          return AetherErrorView(
            title: context.l10n.auditLoadFailed,
            message: '${snap.error}',
            onRetry: _refresh,
          );
        }
        final data = snap.data!;
        final newestFirst = data.events.reversed.take(kAuditViewLimit).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _IntegrityBanner(
              status: data.status,
              onRefresh: _refresh,
              onVerifyAnchor: _openAnchorDialog,
            ),
            Expanded(
              child: newestFirst.isEmpty
                  ? AetherEmptyView(
                      icon: Icons.fact_check_outlined,
                      message: context.l10n.auditEmpty,
                    )
                  : ListView.builder(
                      itemCount: newestFirst.length,
                      itemBuilder: (_, i) =>
                          _EventTile(event: newestFirst[i]),
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ── Bütünlük özeti ───────────────────────────────────────────────────────

/// Bütünlük özeti metni (test edilebilir saf fonksiyon).
({String title, String detail, bool ok}) describeChain(
  rust.AuditChainStatus s, [
  AppLocalizations? l10n,
]) {
  if (!s.ok) {
    final idx = s.brokenIndex == null ? '' : '${s.brokenIndex! + 1}. sırada ';
    final id = s.brokenEventId == null
        ? ''
        : ' (olay ${s.brokenEventId!.substring(0, s.brokenEventId!.length < 8 ? s.brokenEventId!.length : 8)})';
    return (
      title: l10n?.chainBroken ?? 'Zincir bozuk',
      detail: '${idx}tutarsızlık$id. Kayıt değiştirilmiş, silinmiş veya '
          'araya eklenmiş olabilir.',
      ok: false,
    );
  }
  if (s.verified == 0) {
    return (
      title: s.legacy > 0
          ? 'Kayıtlar eski biçimde'
          : (l10n?.auditNothingToVerify ?? 'Henüz doğrulanacak kayıt yok'),
      detail: s.legacy > 0
          ? '${s.legacy} kayıt zincirden önce oluşturulmuş; doğrulanamaz.'
          : (l10n?.auditAsAgentRuns ?? 'Agent çalıştıkça kayıtlar zincirlenir.'),
      ok: true,
    );
  }
  return (
    title: l10n?.auditChainOk ?? 'Bütünlük doğrulandı',
    detail: '${s.verified} kayıt zincirli'
        '${s.legacy > 0 ? ' · ${s.legacy} eski kayıt doğrulanamaz' : ''}',
    ok: true,
  );
}
