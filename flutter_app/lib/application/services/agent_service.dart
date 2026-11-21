import 'dart:async';

import '../../agent/agent_models.dart';
import '../../src/rust/api/mekanzeka.dart' as rust;
import '../../state/agent_state.dart';

/// User-selected file attached to an agent message (local path or bytes).
class AgentMessageAttachment {
  const AgentMessageAttachment({
    required this.name,
    this.path,
    this.sizeBytes,
  });

  final String name;
  final String? path;
  final int? sizeBytes;

  String get label {
    if (sizeBytes == null) return name;
    final kb = sizeBytes! / 1024;
    if (kb < 1024) return '$name (${kb.toStringAsFixed(0)} KB)';
    return '$name (${(kb / 1024).toStringAsFixed(1)} MB)';
  }
}

/// Owns all agent session lifecycle including plan/tasks/activity/approvals.
abstract class AgentService {
  AgentWorkbenchState get state;
  Stream<AgentWorkbenchState> get changes;
  Future<AgentSessionState> newSession({String? title});

  /// Send a user message. Optional [attachments] are referenced in the
  /// objective so tools with workspace_read can locate them.
  /// Optional [capabilities] override the service default for this start.
  Future<void> sendMessage(
    String sessionId,
    String content, {
    List<AgentMessageAttachment> attachments = const [],
    List<String>? capabilities,
  });

  Future<void> stop(String sessionId);
  Future<void> approve(String approvalId);
  Future<void> reject(String approvalId);
  Future<void> setActiveSession(String? sessionId);

  /// Agent'ın dosya değişiklikleri (en yeni önce). Git'ten bağımsızdır.
  Future<List<AgentChangeRecord>> changeRecords({String? path});

  /// Hedef gönderilmeden önce sezgisel niyet özeti. Gösterilecek bir şey yoksa
  /// ya da hata olursa `null` (arayüz hedefi olduğu gibi gönderir).
  Future<IntentPreview?> previewIntent(String objective);

  /// Değişikliği geri alır. Dosya agent'tan sonra değiştiyse hata fırlatır.
  Future<void> revertChange(int seq);

  /// Önceki oturumlardan kalan çalıştırma geçmişini (kalıcı) oturum olarak
  /// geri yükler. Oturum zaten varsa bir şey yapmaz.
  Future<void> restoreSessions();

  // ── Legacy admin surfaces (AgentScreen / ApprovalsScreen) ─────────────
  Future<List<rust.AgentStatusResponse>> listAgents({int limit = 50});
  Future<rust.AgentStartResponse> startAgent({
    required String objective,
    int maxSteps = 10,
    int maxTokens = 4096,
    List<String> capabilities = const [],
  });
  Future<List<rust.PendingApproval>> listPendingApprovals();
  Future<List<rust.AuditEvent>> listAuditEvents(String executionId);

  void dispose();
}


class StubAgentService implements AgentService {
  AgentWorkbenchState _state = const AgentWorkbenchState();
  final _controller = StreamController<AgentWorkbenchState>.broadcast();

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
    final id = 'session-${DateTime.now().millisecondsSinceEpoch}';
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
  Future<void> sendMessage(
    String sessionId,
    String content, {
    List<AgentMessageAttachment> attachments = const [],
    List<String>? capabilities,
  }) async {
    final display = _composeDisplay(content, attachments);
    final sessions = _state.sessions.map((s) {
      if (s.id != sessionId) return s;
      final msg = AgentMessageState(
        id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
        role: 'user',
        content: display,
        timestamp: DateTime.now().toIso8601String(),
      );
      final tasks = [
        const AgentTaskNode(
            id: 't1',
            title: 'Analyze workspace',
            status: AgentTaskStatus.completed),
        const AgentTaskNode(
            id: 't2', title: 'Plan changes', status: AgentTaskStatus.running),
        const AgentTaskNode(
            id: 't3', title: 'Apply edits', status: AgentTaskStatus.pending),
        const AgentTaskNode(
            id: 't4', title: 'Verify', status: AgentTaskStatus.pending),
      ];
      return s.copyWith(
        messages: [...s.messages, msg],
        status: 'planning',
        intent: content,
        tasks: tasks,
        title: content.length > 40 ? '${content.substring(0, 40)}…' : content,
      );
    }).toList();
    _emit(_state.copyWith(sessions: sessions));
  }

  static String _composeDisplay(
    String content,
    List<AgentMessageAttachment> attachments,
  ) {
    if (attachments.isEmpty) return content;
    final buf = StringBuffer(content.trim());
    if (buf.isNotEmpty) buf.writeln();
    buf.writeln();
    buf.writeln('Ekler:');
    for (final a in attachments) {
      buf.writeln('• ${a.label}${a.path != null ? ' — ${a.path}' : ''}');
    }
    return buf.toString().trim();
  }

  @override
  Future<void> stop(String sessionId) async {
    final sessions = _state.sessions
        .map((s) => s.id == sessionId ? s.copyWith(status: 'cancelled') : s)
        .toList();
    _emit(_state.copyWith(sessions: sessions));
  }

  @override
  Future<void> approve(String approvalId) async {
    final sessions = _state.sessions.map((s) {
      final approvals = s.approvals
          .map((a) => a.id == approvalId
              ? a.copyWith(status: ApprovalStatus.approved)
              : a)
          .toList();
      return s.copyWith(approvals: approvals, clearApproval: true);
    }).toList();
    _emit(_state.copyWith(sessions: sessions));
  }

  @override
  Future<void> reject(String approvalId) async {
    final sessions = _state.sessions.map((s) {
      final approvals = s.approvals
          .map((a) => a.id == approvalId
              ? a.copyWith(status: ApprovalStatus.rejected)
              : a)
          .toList();
      return s.copyWith(approvals: approvals, clearApproval: true);
    }).toList();
    _emit(_state.copyWith(sessions: sessions));
  }

  @override
  Future<void> setActiveSession(String? sessionId) async {
    _emit(_state.copyWith(activeSessionId: sessionId));
  }

  @override
  Future<void> restoreSessions() async {}

  @override
  Future<List<AgentChangeRecord>> changeRecords({String? path}) async =>
      const [];

  @override
  Future<IntentPreview?> previewIntent(String objective) async => null;

  @override
  Future<void> revertChange(int seq) async {
    throw StateError('Stub servis: geri alma yok');
  }

  @override
  Future<List<rust.AgentStatusResponse>> listAgents({int limit = 50}) async => [];

  @override
  Future<rust.AgentStartResponse> startAgent({
    required String objective,
    int maxSteps = 10,
    int maxTokens = 4096,
    List<String> capabilities = const [],
  }) async =>
      throw UnsupportedError('StubAgentService.startAgent');

  @override
  Future<List<rust.PendingApproval>> listPendingApprovals() async => [];

  @override
  Future<List<rust.AuditEvent>> listAuditEvents(String executionId) async => [];

  @override
  void dispose() {

    _controller.close();
  }
}
