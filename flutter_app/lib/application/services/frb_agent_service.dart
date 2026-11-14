import 'dart:async';

import '../../agent/agent_models.dart';
import '../../api/aetheros_api.dart';
import '../../core/agent_capabilities.dart';
import '../../core/agent_context.dart';
import '../../core/app_log.dart';
import '../../core/github_connection.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import '../../state/agent_state.dart';
import 'agent_audit_format.dart';
import 'agent_audit_projection.dart';
import 'agent_wasm_attachments.dart';
import 'attachment_naming.dart';
import 'agent_service.dart';

/// Agent Workbench backend via existing AetherApi → FRB → Rust agent runtime.
///
/// Flow:
///   User message → startAgent(objective)
///   Poll getAgentStatus + listPendingApprovals + listAuditEvents
///   Approve/Reject → respondToApproval
///
/// No second bridge. Security decisions stay in Rust.


class FrbAgentService implements AgentService {
  FrbAgentService({
    this.maxSteps = 25,
    this.maxTokens = 4096,
    this.defaultCapabilities = kDefaultWorkbenchCapabilities,
    this.pollInterval = const Duration(milliseconds: 800),
    AgentWasmRegistrar? wasmRegistrar,
  }) : _wasm = wasmRegistrar ?? AgentWasmRegistrar();

  final int maxSteps;
  final int maxTokens;
  final List<String> defaultCapabilities;
  final Duration pollInterval;
  final AgentWasmRegistrar _wasm;

  AgentWorkbenchState _state = const AgentWorkbenchState();
  final _controller = StreamController<AgentWorkbenchState>.broadcast();
  // Tek paylaşılan zamanlayıcı: aktif tüm execution'lar aynı turda,
  // tek bir listPendingApprovals çağrısıyla güncellenir.
  final _active = <String>{};
  final _pollInFlight = <String>{};
  Timer? _ticker;
  bool _roundInFlight = false;
  Future<List<rust.PendingApproval>>? _approvalsInFlight;

  @override
  AgentWorkbenchState get state => _state;

  @override
  Stream<AgentWorkbenchState> get changes => _controller.stream;

  void _emit(AgentWorkbenchState next) {
    _state = next;
    if (!_controller.isClosed) _controller.add(next);
  }

  @override
  Future<AgentSessionState> newSession({String? title}) async {
    AppLog.breadcrumb('agent.newSession');
    final id = 'local-${DateTime.now().millisecondsSinceEpoch}';
    final session = AgentSessionState(
      id: id,
      title: title ?? 'New Session',
      status: 'idle',
      createdAt: DateTime.now().toIso8601String(),
    );
    _emit(_state.copyWith(
      sessions: [..._state.sessions, session],
      activeSessionId: id,
    ));
    return session;
  }

  @override
  Future<void> setActiveSession(String? sessionId) async {
    _emit(_state.copyWith(activeSessionId: sessionId));
  }

  /// Rust'ta kalıcı çalıştırma geçmişinden oturumları kurar (en eski → en yeni),
  /// sonra her biri için durum + denetim kaydı (özet cevap dahil) çekilir.
  @override
  Future<void> restoreSessions({int limit = 20}) async {
    if (_state.sessions.isNotEmpty) return;
    try {
      final list = await AetherApi.listAgents(limit: limit);
      if (list.isEmpty) return;
      // Rust en yeniyi başa koyar; oturum listesi eski → yeni sıralıdır.
      final restored = <AgentSessionState>[
        for (final a in list.reversed)
          () {
            final created =
                DateTime.fromMillisecondsSinceEpoch(a.startedAt).toIso8601String();
            final parsed = parseObjective(a.objective);
            return AgentSessionState(
              id: a.executionId,
              title: sessionTitleFromObjective(a.objective),
              status: a.status,
              intent: parsed.text.isEmpty ? null : parsed.text,
              createdAt: created,
              messages: [
                AgentMessageState(
                  id: 'restored-${a.executionId}',
                  role: 'user',
                  content: objectiveToDisplay(a.objective),
                  timestamp: created,
                ),
              ],
              tasks: _mapTasks(a.status),
              pendingApprovalId: a.pendingApprovalId,
            );
          }(),
      ];
      _emit(_state.copyWith(
        sessions: restored,
        activeSessionId: restored.last.id,
      ));
      final approvals = await _pendingApprovals();
      await Future.wait([
        for (final s in restored) _pollOne(s.id, approvals),
      ]);
      // Hâlâ çalışan / onay bekleyen oturumlar canlı izlenmeye devam etsin.
      const terminal = {'completed', 'failed', 'denied', 'cancelled'};
      for (final s in _state.sessions) {
        if (!terminal.contains(s.status)) _startPoll(s.id);
      }
    } catch (e, st) {
      AppLog.warn('[FrbAgentService] oturumlar geri yüklenemedi', e, st);
    }
  }

  /// Start Rust agent with [content] as objective.
  @override
  Future<void> sendMessage(
    String sessionId,
    String content, {
    List<AgentMessageAttachment> attachments = const [],
    List<String>? capabilities,
  }) async {
    AppLog.breadcrumb('agent.sendMessage');
    final text = content.trim();
    if (text.isEmpty && attachments.isEmpty) return;

    // Kullanıcıya yalnızca kendi metni + dosya adları gösterilir; dahili
    // dosya yolları (cache/file_picker/...) yalnızca Rust'a giden objective'de.
    final display = [
      if (text.isNotEmpty) text,
      for (final a in attachments) '📎 ${a.name}',
    ].join('\n');

    // Yeni mesaj eklenmeden ÖNCEKİ konuşma → objective'e bağlam olarak girer.
    final conversationContext = buildConversationContext(
      _sessionById(sessionId)?.messages ?? const <AgentMessageState>[],
    );

    final sessions = _state.sessions.map((s) {
      if (s.id != sessionId) return s;
      final msg = AgentMessageState(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        role: 'user',
        content: display,
        timestamp: DateTime.now().toIso8601String(),
      );
      final titleSrc = text.isNotEmpty ? text : (attachments.isNotEmpty ? attachments.first.name : 'Mesaj');
      return s.copyWith(
        messages: [...s.messages, msg],
        intent: text.isNotEmpty ? text : titleSrc,
        status: 'starting',
        title: titleSrc.length > 48 ? '${titleSrc.substring(0, 48)}…' : titleSrc,
        tasks: [
          const AgentTaskNode(
            id: 'plan',
            title: 'Plan',
            status: AgentTaskStatus.running,
          ),
          const AgentTaskNode(id: 'execute', title: 'Execute tools'),
          const AgentTaskNode(id: 'verify', title: 'Verify'),
        ],
      );
    }).toList();
    _emit(_state.copyWith(sessions: sessions));

    final caps = normalizeCapabilities(
      capabilities ?? defaultCapabilities,
    );

    try {
      // Dosya seçici cache'i workspace dışında: agent'ın workspace araçları
      // orayı okuyamaz. Önce workspace'e kopyala, objective'e göreli yolu yaz.
      final staged = await _stageAttachments(attachments);
      // .wasm ekleri agent aracı olarak kaydedilir; aksi halde agent dosyayı
      // yalnızca metin olarak görür ve çalıştıramaz.
      final wasmResults = await _wasm.registerAll(attachments);
      final registeredAny = wasmResults.any((r) => r.tool != null);
      final objective = appendConversationContext(
        appendGithubHint(
          appendWasmToolNotes(
            _buildObjective(text, staged),
            wasmResults,
          ),
          buildGithubHint(GithubConnection.repo),
        ),
        conversationContext,
      );
      final started = await AetherApi.startAgent(
        objective: objective,
        maxSteps: maxSteps,
        maxTokens: maxTokens,
        capabilities: registeredAny
            ? normalizeCapabilities({...caps, 'wasm_execution'})
            : caps,
      );

      // Re-key session id to execution id so polls align with Rust.
      final updated = _state.sessions.map((s) {
        if (s.id != sessionId) return s;
        return s.copyWith(
          id: started.executionId,
          status: started.status.isEmpty ? 'running' : started.status,
        );
      }).toList();

      final active = _state.activeSessionId == sessionId
          ? started.executionId
          : _state.activeSessionId;

      _emit(_state.copyWith(sessions: updated, activeSessionId: active));
      _startPoll(started.executionId);
    } catch (e) {
      _patchSession(sessionId, (s) => s.copyWith(
            status: 'failed',
            messages: [
              ...s.messages,
              AgentMessageState(
                id: 'err-${DateTime.now().millisecondsSinceEpoch}',
                role: 'system',
                content: 'Failed to start agent: $e',
              ),
            ],
          ));
    }
  }

  static const _attachmentDir = 'attachments';

  Future<List<AgentMessageAttachment>> _stageAttachments(
    List<AgentMessageAttachment> items,
  ) async {
    final out = <AgentMessageAttachment>[];
    for (final a in items) {
      final src = a.path;
      if (src == null || src.isEmpty) {
        out.add(a);
        continue;
      }
      out.add(AgentMessageAttachment(
        name: a.name,
        path: await _importAttachment(src, a.name),
        sizeBytes: a.sizeBytes,
      ));
    }
    return out;
  }

  /// Workspace-göreli yeni yol; başarısızsa `null`. Ad çakışırsa bir kez
  /// zaman damgalı adla yeniden dener (import mevcut dosyanın üstüne yazmaz).
  Future<String?> _importAttachment(String src, String name) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final fileName = attempt == 0
          ? name
          : withTimestampSuffix(name, DateTime.now().millisecondsSinceEpoch);
      try {
        return await AetherApi.importFile(
          sourcePath: src,
          destDir: _attachmentDir,
          fileName: fileName,
        );
      } catch (e, st) {
        AppLog.warn('Ek dosya workspace\'e alınamadı: $fileName', e, st);
      }
    }
    return null;
  }

  String _buildObjective(
    String text,
    List<AgentMessageAttachment> attachments,
  ) {
    if (attachments.isEmpty) return text;
    final buf = StringBuffer();
    if (text.isNotEmpty) {
      buf.writeln(text);
      buf.writeln();
    }
    buf.writeln(
      'Attached files (copied into the workspace; read them with workspace tools using these relative paths):',
    );
    for (final a in attachments) {
      if (a.path != null && a.path!.isNotEmpty) {
        buf.writeln('- ${a.name}: ${a.path}');
      } else {
        buf.writeln('- ${a.name} (could not be copied into the workspace)');
      }
    }
    return buf.toString().trim();
  }

  void _startPoll(String executionId) {
    _active.add(executionId);
    _ticker ??= Timer.periodic(pollInterval, (_) => unawaited(_pollAll()));
    // Immediate first tick
    unawaited(_pollAll());
  }

  void _stopPoll(String executionId) {
    _active.remove(executionId);
    if (_active.isEmpty) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  /// Eşzamanlı çağrıları tek köprü çağrısında birleştirir.
  Future<List<rust.PendingApproval>> _pendingApprovals() {
    final inFlight = _approvalsInFlight;
    if (inFlight != null) return inFlight;
    final next = AetherApi.listPendingApprovals();
    _approvalsInFlight = next;
    return next.whenComplete(() => _approvalsInFlight = null);
  }

  /// Bir tur: onayları BİR kez çek, tüm aktif execution'ları paralel güncelle.
  Future<void> _pollAll() async {
    if (_roundInFlight || _active.isEmpty) return;
    _roundInFlight = true;
    try {
      final approvals = await _pendingApprovals();
      await Future.wait([
        for (final id in List<String>.of(_active)) _pollOne(id, approvals),
      ]);
    } catch (e, st) {
      // Geçici hata: son bilinen oturum durumu korunur.
      AppLog.warn('[FrbAgentService] poll turu başarısız', e, st);
    } finally {
      _roundInFlight = false;
    }
  }

  /// Tek execution'ı hemen güncelle (approve/reject sonrası).
  Future<void> _pollOnce(String executionId) async {
    try {
      await _pollOne(executionId, await _pendingApprovals());
    } catch (e, st) {
      AppLog.warn('[FrbAgentService] poll $executionId', e, st);
    }
  }

  /// Denetim kayıtlarından araç etkinliği, gerçek plan adımları, dosya
  /// değişiklikleri ve (varsa) agent'ın nihai özeti (bkz. [projectAudit]).
  /// Denetim okunamazsa `null`: çağıran son bilinen durumu korur.
  Future<AgentAuditProjection?> _loadProjection(String executionId) async {
    try {
      final audit = await AetherApi.listAuditEvents(executionId);
      return projectAudit([
        for (final e in audit)
          AuditRecord(
            id: e.id,
            kindLabel: e.kindLabel,
            summary: e.summary,
            detailsJson: e.detailsJson,
          ),
      ]);
    } catch (e, st) {
      // Audit is optional enrichment; session poll continues without it.
      AppLog.fine('[FrbAgentService] listAuditEvents', e, st);
      return null;
    }
  }

  Future<void> _pollOne(
    String executionId,
    List<rust.PendingApproval> allApprovals,
  ) async {
    if (_pollInFlight.contains(executionId)) return;
    _pollInFlight.add(executionId);
    try {
      // status ve audit birbirinden bağımsız: paralel.
      final statusF = AetherApi.getAgentStatus(executionId);
      final projectionF = _loadProjection(executionId);
      final status = await statusF;
      final loaded = await projectionF;
      final activity = loaded?.activity ?? const <AgentToolActivity>[];
      final summary = loaded?.summary;

      final related = allApprovals
          .where((a) => a.executionId == executionId)
          .map((a) => AgentApproval(
                id: a.id,
                title: a.toolName,
                description: approvalDescription(
                  a.reason,
                  a.arguments,
                  toolName: a.toolName,
                ),
                // Aracın bildirdiği sabit risk ("low|medium|high"); eski kayıtlarda
                // boş → kart satırı gizler.
                risk: a.risk,
                status: ApprovalStatus.pending,
              ))
          .toList();

      final errText = status.error?.trim();
      final current = _sessionById(executionId);
      // Gerçek adımlar denetimden. Denetim geçici okunamadıysa mevcut adımlar
      // korunur (titreme yok); hiç adım yoksa kaba durum eşlemesi.
      final List<AgentTaskNode> taskStatus;
      if (loaded != null) {
        taskStatus = buildPlanTasks(loaded.steps, status.status);
      } else if (current != null && current.tasks.isNotEmpty) {
        taskStatus = current.tasks;
      } else {
        taskStatus = _mapTasks(status.status);
      }
      final changes = loaded?.changes;
      final done = status.status == 'completed' ||
          status.status == 'failed' ||
          status.status == 'denied' ||
          status.status == 'cancelled';

      // Hiçbir şey değişmediyse emit etme: gereksiz rebuild/persist yok.
      // Denetim okunamadıysa (loaded == null) etkinlik karşılaştırması mevcut
      // listeyle yapılır; aksi halde her turda boşuna yayın olurdu.
      final unchanged = current != null &&
          _unchanged(
            current,
            status,
            related,
            loaded == null ? current.activity : activity,
            taskStatus,
            changes,
          );
      if (!unchanged) {
        _patchSession(executionId, (s) {
          return s.copyWith(
            status: status.status,
            tasks: taskStatus,
            activity: loaded == null ? s.activity : activity,
            changes: changes ?? s.changes,
            approvals: related, // always trust server pending list (empty clears UI)
            pendingApprovalId: status.pendingApprovalId,
            messages: [
              ...s.messages,
              if (errText != null &&
                  errText.isNotEmpty &&
                  !s.messages.any((m) => m.content == errText))
                AgentMessageState(
                  id: 'err-$executionId',
                  role: 'system',
                  content: errText,
                ),
              if (status.status == 'completed' &&
                  !s.messages.any((m) => m.id == 'done-$executionId'))
                AgentMessageState(
                  id: 'done-$executionId',
                  role: 'system',
                  content: completionNote(activity, summary: summary),
                ),
            ],
          );
        });
      }

      if (done) _stopPoll(executionId);
    } catch (e, st) {
      // Transient poll errors: keep last known session state, log for diagnosis.
      AppLog.warn('[FrbAgentService] poll $executionId', e, st);
    } finally {
      _pollInFlight.remove(executionId);
    }
  }

  AgentSessionState? _sessionById(String id) {
    for (final s in _state.sessions) {
      if (s.id == id) return s;
    }
    return null;
  }

  bool _unchanged(
    AgentSessionState s,
    rust.AgentStatusResponse status,
    List<AgentApproval> related,
    List<AgentToolActivity> activity,
    List<AgentTaskNode> tasks,
    List<AgentChangeEntry>? changes,
  ) {
    if (s.status != status.status) return false;
    if (s.pendingApprovalId != status.pendingApprovalId) return false;
    if (s.approvals.length != related.length) return false;
    for (var i = 0; i < related.length; i++) {
      if (s.approvals[i].id != related[i].id ||
          s.approvals[i].status != related[i].status) {
        return false;
      }
    }
    if (activity.isNotEmpty || s.activity.isNotEmpty) {
      if (s.activity.length != activity.length) return false;
      for (var i = 0; i < activity.length; i++) {
        if (s.activity[i].id != activity[i].id ||
            s.activity[i].status != activity[i].status) {
          return false;
        }
      }
    }
    if (s.tasks.length != tasks.length) return false;
    for (var i = 0; i < tasks.length; i++) {
      if (s.tasks[i].id != tasks[i].id ||
          s.tasks[i].status != tasks[i].status) {
        return false;
      }
    }
    if (changes != null) {
      if (s.changes.length != changes.length) return false;
      for (var i = 0; i < changes.length; i++) {
        if (s.changes[i].path != changes[i].path ||
            s.changes[i].kind != changes[i].kind) {
          return false;
        }
      }
    }
    final err = status.error?.trim();
    if (err != null &&
        err.isNotEmpty &&
        !s.messages.any((m) => m.content == err)) {
      return false;
    }
    if (status.status == 'completed' &&
        !s.messages.any((m) => m.id.startsWith('done-'))) {
      return false;
    }
    return true;
  }

  List<AgentTaskNode> _mapTasks(String status) {
    switch (status) {
      case 'completed':
        return const [
          AgentTaskNode(
              id: 'plan', title: 'Plan', status: AgentTaskStatus.completed),
          AgentTaskNode(
              id: 'execute',
              title: 'Execute tools',
              status: AgentTaskStatus.completed),
          AgentTaskNode(
              id: 'verify', title: 'Verify', status: AgentTaskStatus.completed),
        ];
      case 'failed':
        return const [
          AgentTaskNode(
              id: 'plan', title: 'Plan', status: AgentTaskStatus.completed),
          AgentTaskNode(
              id: 'execute',
              title: 'Execute tools',
              status: AgentTaskStatus.failed),
          AgentTaskNode(
              id: 'verify', title: 'Verify', status: AgentTaskStatus.skipped),
        ];
      case 'pending_approval':
        return const [
          AgentTaskNode(
              id: 'plan', title: 'Plan', status: AgentTaskStatus.completed),
          AgentTaskNode(
              id: 'execute',
              title: 'Execute tools',
              status: AgentTaskStatus.running),
          AgentTaskNode(id: 'verify', title: 'Verify'),
        ];
      default:
        return const [
          AgentTaskNode(
              id: 'plan', title: 'Plan', status: AgentTaskStatus.completed),
          AgentTaskNode(
              id: 'execute',
              title: 'Execute tools',
              status: AgentTaskStatus.running),
          AgentTaskNode(id: 'verify', title: 'Verify'),
        ];
    }
  }

  void _patchSession(
    String id,
    AgentSessionState Function(AgentSessionState) fn,
  ) {
    final sessions = _state.sessions.map((s) => s.id == id ? fn(s) : s).toList();
    _emit(_state.copyWith(sessions: sessions));
  }


  @override
  Future<void> stop(String sessionId) async {
    _stopPoll(sessionId);
    // Zaten bitmiş (tamamlandı/hata/reddedildi) oturumu "iptal" yapma:
    // ■ düğmesine sonradan dokunmak sonucu yanlış gösteriyordu.
    const finished = {'completed', 'failed', 'denied', 'cancelled'};
    _patchSession(
      sessionId,
      (s) => finished.contains(s.status) ? s : s.copyWith(status: 'cancelled'),
    );
  }

  @override
  Future<List<AgentChangeRecord>> changeRecords({String? path}) async {
    final list = await AetherApi.agentChanges(path: path, limit: 50);
    return [
      for (final c in list)
        AgentChangeRecord(
          seq: c.seq,
          path: c.path,
          kind: c.kind,
          tool: c.tool,
          fromPath: c.fromPath,
          before: c.before,
          after: c.after,
          clipped: c.clipped,
          reverted: c.reverted,
          revertible: c.revertible,
        ),
    ];
  }

  @override
  Future<IntentPreview?> previewIntent(String objective) async {
    try {
      final r = await AetherApi.intentPreview(objective);
      if (r == null) return null;
      return IntentPreview(
        kind: r.kind,
        risk: r.risk,
        goals: r.goals,
        constraints: r.constraints,
        question: r.question,
      );
    } catch (e, st) {
      AppLog.fine('Niyet önizlemesi alınamadı (hedef olduğu gibi gider)', e, st);
      return null; // fail-open: ipucu alınamazsa hedef olduğu gibi gider
    }
  }

  @override
  Future<void> revertChange(int seq) => AetherApi.agentRevertChange(seq);

  @override
  Future<void> approve(String approvalId) async {
    _markApprovalLocal(approvalId, ApprovalStatus.approved);
    try {
      await AetherApi.respondToApproval(approvalId: approvalId, approved: true);
    } catch (e) {
      AppLog.warn('[FrbAgentService] approve', e);
      rethrow;
    }
    for (final s in _state.sessions) {
      if (s.pendingApprovalId == approvalId ||
          s.approvals.any((a) => a.id == approvalId)) {
        _startPoll(s.id);
      }
    }
    final active = _state.activeSessionId;
    if (active != null) await _pollOnce(active);
  }

  @override
  Future<void> reject(String approvalId) async {
    _markApprovalLocal(approvalId, ApprovalStatus.rejected);
    try {
      await AetherApi.respondToApproval(approvalId: approvalId, approved: false);
    } catch (e) {
      AppLog.warn('[FrbAgentService] reject', e);
      rethrow;
    }
    final active = _state.activeSessionId;
    if (active != null) await _pollOnce(active);
  }

  void _markApprovalLocal(String approvalId, ApprovalStatus status) {
    final sessions = _state.sessions.map((s) {
      final has = s.pendingApprovalId == approvalId ||
          s.approvals.any((a) => a.id == approvalId);
      if (!has) return s;
      final cleaned = [
        for (final a in s.approvals)
          if (a.id == approvalId) a.copyWith(status: status)
          else if (a.status == ApprovalStatus.pending) a
      ];
      return s.copyWith(approvals: cleaned, clearApproval: true);
    }).toList();
    _emit(_state.copyWith(sessions: sessions));
  }

  @override
  Future<List<rust.AgentStatusResponse>> listAgents({int limit = 50}) =>
      AetherApi.listAgents(limit: limit);

  @override
  Future<rust.AgentStartResponse> startAgent({
    required String objective,
    int maxSteps = 10,
    int maxTokens = 4096,
    List<String> capabilities = const [],
  }) async {
    AppLog.breadcrumb('agent.start');
    return AetherApi.startAgent(
      objective: objective,
      maxSteps: maxSteps,
      maxTokens: maxTokens,
      capabilities: capabilities,
    );
  }

  @override
  Future<List<rust.PendingApproval>> listPendingApprovals() =>
      AetherApi.listPendingApprovals();

  @override
  Future<List<rust.AuditEvent>> listAuditEvents(String executionId) =>
      AetherApi.listAuditEvents(executionId);

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    _active.clear();
    _controller.close();
  }
}
