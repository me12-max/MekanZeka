// MekanZeka — Agent Panel (Workbench secondary sidebar).
// Uses [AgentService] only. Sub-widgets live in part files below.

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../agent/agent_models.dart';
import '../../../agent/approval_bulk.dart';
import '../../../agent/capability_hints.dart';
import '../../../core/agent_capabilities.dart';
import '../../../core/agent_capability_selection.dart';
import '../../../application/service_scope.dart';
import '../../../application/services/agent_service.dart';
import '../../../application/services/diff_stats.dart';
import '../../../application/services/line_diff.dart';
import '../../../core/app_error.dart';
import '../../../core/app_log.dart';
import '../../../state/agent_state.dart';
import '../../../state/app_state.dart';
import '../../design/mekan_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../localized_labels.dart';

part 'agent_panel_chrome.dart';
part 'agent_panel_chat.dart';
part 'agent_panel_plan.dart';
part 'agent_panel_changes.dart';
part 'agent_panel_approvals.dart';
part 'agent_panel_composer.dart';
part 'agent_panel_intent.dart';

enum _AgentTab { chat, plan, changes, approvals }

class AgentPanel extends StatefulWidget {
  const AgentPanel({
    super.key,
    required this.state,
    required this.agentService,
  });

  final AppState state;
  final AgentService agentService;

  @override
  State<AgentPanel> createState() => _AgentPanelState();
}

class _AgentPanelState extends State<AgentPanel> {
  _AgentTab _tab = _AgentTab.chat;
  // Panel kapanıp açılınca (State yeniden kurulunca) seçim kaybolmasın.
  final Set<String> _caps = AgentCapabilitySelection.shared;
  bool _showCaps = false;

  AgentService get _svc => widget.agentService;
  AgentSessionState? get _session => widget.state.agent.activeSession;

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final pendingApprovals = session?.approvals
            .where((a) => a.status == ApprovalStatus.pending)
            .length ??
        0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(
          session: session,
          onNew: () => _svc.newSession(title: context.l10n.newSession),
          onStop: session != null ? () => _svc.stop(session.id) : null,
        ),
        if (session != null) ...[
          _StatusStrip(session: session),
          _TabBar(
            tab: _tab,
            pendingApprovals: pendingApprovals,
            onSelect: (tab) => setState(() => _tab = tab),
          ),
        ],
        Expanded(
          child: session == null
              ? _EmptySession(onNew: () => _svc.newSession())
              : switch (_tab) {
                  _AgentTab.chat => _ChatPane(session: session),
                  _AgentTab.plan => _PlanPane(session: session),
                  _AgentTab.changes => _ChangesPane(session: session),
                  _AgentTab.approvals => _ApprovalsPane(
                      session: session,
                      onApprove: (id) => _svc.approve(id),
                      onReject: (id) => _svc.reject(id),
                    ),
                },
        ),
        _CapabilityStrip(
          expanded: _showCaps,
          selected: _caps,
          onToggleExpand: () => setState(() => _showCaps = !_showCaps),
          onToggleCap: (id, on) {
            setState(() {
              if (on) {
                _caps.add(id);
              } else {
                _caps.remove(id);
              }
            });
          },
        ),
        _Composer(
          previewIntent: _svc.previewIntent,
          // Hata/iptal sonrası da yazılabilir: her mesaj yeni bir çalıştırma
          // başlatır; kilitlemek kullanıcıyı yeni oturum açmaya zorluyordu.
          enabled: session != null,
          onSubmit: (text, attachments) async {
            final id = session?.id;
            if (id == null) return false;
            var objective = text.trim();
            if (objective.isEmpty && attachments.isEmpty) return false;
            // Gerekli yetki kapalıysa (ör. silme) göndermeden önce sor.
            final missing = missingCapabilitiesFor(objective, _caps);
            if (missing.isNotEmpty) {
              final decision = await _showMissingCapsDialog(this.context, missing);
              if (decision == null || !mounted) return false;
              if (decision) setState(() => _caps.addAll(missing));
            }
            // Belirsizlik varsa göndermeden önce sor (yalnızca ipucu; fail-open).
            final preview =
                objective.isEmpty ? null : await _svc.previewIntent(objective);
            if (!mounted) return false;
            if (preview != null && preview.hasQuestion) {
              final choice = await _showClarifyDialog(this.context, preview);
              if (choice == null || !mounted) return false;
              if (choice.answer.isNotEmpty) {
                objective =
                    '$objective\n\n${this.context.l10n.agentClarificationLabel}: ${choice.answer}';
              }
            }
            // Önceki davranış korunur: oturum çalışırken composer bloklanmaz.
            _svc
                .sendMessage(
                  id,
                  objective,
                  attachments: attachments,
                  capabilities: normalizeCapabilities(_caps),
                )
                .ignore();
            if (_tab != _AgentTab.chat && mounted) {
              setState(() => _tab = _AgentTab.chat);
            }
            return true;
          },
        ),
      ],
    );
  }
}
