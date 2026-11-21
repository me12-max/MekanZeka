// ============================================================
// flutter_app/lib/src/rust/api/mekanzeka.dart
//
// ⚡ STUB DEĞİL — Gerçek FRB bridge adapter'ı
//
// FRB codegen bu dosyaya DOKUNMAZ.
// Bu dosya bridge/api.dart'ı çağırır, BigInt↔int dönüşümlerini
// kapsüller ve tüm ekranların beklediği arayüzü sağlar.
// ============================================================

// ignore_for_file: unused_import, camel_case_types, inference_failure_on_untyped_parameter, strict_raw_type, argument_type_not_assignable
// Bridge map adaptörleri FRB dönüş tiplerine bağlı; strict-inference CI'da dynamic görür.

import 'dart:async';

import '../frb_generated.dart';
// FRB, Rust tarafındaki api/ alt modüllerini ayrı Dart dosyalarına böler;
// bridge_api.dart bunları tek yüzeyde toplayan barrel'dır (CI üretir).
import 'bridge_api.dart' as _bridge;
import 'rest/router.dart' as rest_router;
import '../bridge/types.dart' as _bt;
import '../metrics/runtime.dart' as _bm;

// ── Ekranların beklediği tipler (int tabanlı, değişmez) ──────

class TaskRequest {
  final String wasmModuleHash;
  final String entrypoint;
  final String priority;
  final int timeoutMs;
  final int maxRetries;

  const TaskRequest({
    required this.wasmModuleHash,
    required this.entrypoint,
    required this.priority,
    required this.timeoutMs,
    required this.maxRetries,
  });
}

class TaskStatusResponse {
  final String taskId;
  final String state;
  final int createdAt;
  final int updatedAt;
  final int attempts;
  final String? errorMessage;

  const TaskStatusResponse({
    required this.taskId,
    required this.state,
    required this.createdAt,
    required this.updatedAt,
    required this.attempts,
    this.errorMessage,
  });
}

class MetricsSnapshot {
  final int activeWorkers;
  final int queuedTasks;
  final int completedTasks;
  final int failedTasks;
  final int retriedTasks;

  const MetricsSnapshot({
    required this.activeWorkers,
    required this.queuedTasks,
    required this.completedTasks,
    required this.failedTasks,
    required this.retriedTasks,
  });
}

class RuntimeInfo {
  final String version;
  final bool isRunning;
  final String backend;
  final int workerCount;

  const RuntimeInfo({
    required this.version,
    required this.isRunning,
    required this.backend,
    required this.workerCount,
  });
}

class ModuleUploadResponse {
  final String hash;
  final int size;

  const ModuleUploadResponse({required this.hash, required this.size});
}

class LogRecord {
  final int timestampMs;
  final String level;
  final String? taskId;
  final String message;
  final String eventType;

  const LogRecord({
    required this.timestampMs,
    required this.level,
    this.taskId,
    required this.message,
    required this.eventType,
  });
}

// ── Gerçek bridge fonksiyonları ───────────────────────────────

Future<void> initializeRuntime({
  required String dbPath,
  required int workerCount,
}) => _bridge.initializeRuntime(dbPath: dbPath, workerCount: workerCount);

Future<bool> isRuntimeReady() => _bridge.isRuntimeReady();

Future<RuntimeInfo> getRuntimeInfo() async {
  final r = await _bridge.getRuntimeInfo();
  return RuntimeInfo(
    version: r.version,
    isRunning: r.isRunning,
    backend: r.backend,
    workerCount: r.workerCount, // u32 → int: doğrudan uyumlu
  );
}

Future<String> submitTask({required TaskRequest request}) => _bridge.submitTask(
  request: _bt.TaskRequest(
    wasmModuleHash: request.wasmModuleHash,
    entrypoint: request.entrypoint,
    priority: request.priority,
    timeoutMs: BigInt.from(request.timeoutMs), // int → BigInt (u64)
    maxRetries: request.maxRetries, // u32 → int: doğrudan uyumlu
  ),
);

Future<TaskStatusResponse> getTaskStatus({required String taskId}) async {
  final r = await _bridge.getTaskStatus(taskId: taskId);
  return TaskStatusResponse(
    taskId: r.taskId,
    state: r.state,
    createdAt: r.createdAt.toInt(), // PlatformInt64 → int
    updatedAt: r.updatedAt.toInt(),
    attempts: r.attempts,
    errorMessage: r.errorMessage,
  );
}

Future<List<TaskStatusResponse>> listTasks({required int limit}) async {
  final list = await _bridge.listTasks(limit: limit);
  return list
      .map(
        (r) => TaskStatusResponse(
          taskId: r.taskId,
          state: r.state,
          createdAt: r.createdAt.toInt(),
          updatedAt: r.updatedAt.toInt(),
          attempts: r.attempts,
          errorMessage: r.errorMessage,
        ),
      )
      .toList();
}

Future<ModuleUploadResponse> uploadWasmModule({
  required List<int> bytes,
}) async {
  final r = await _bridge.uploadWasmModule(bytes: bytes);
  return ModuleUploadResponse(
    hash: r.hash,
    size: r.size.toInt(), // BigInt (u64) → int
  );
}

/// WAT → WASM derle + ModuleStore'a kaydet.
/// FRB bridge'de compile_wat_to_wasm olarak tanımlı.
/// Codegen'den geçince _bridge.compileWatToWasm() direkt çağrılabilir.
Future<ModuleUploadResponse> compileWatToWasm({
  required String name,
  required String watSource,
  required String entrypoint,
  required int timeoutMs,
}) async {
  final r = await _bridge.compileWatToWasm(
    name: name,
    watSource: watSource,
    entrypoint: entrypoint,
    timeoutMs: BigInt.from(timeoutMs), // u64 → BigInt
  );
  return ModuleUploadResponse(hash: r.hash, size: r.size.toInt());
}

Future<MetricsSnapshot> getMetrics() async {
  final s = await _bridge.getMetrics();
  return MetricsSnapshot(
    activeWorkers: s.activeWorkers.toInt(), // BigInt (u64) → int
    queuedTasks: s.queuedTasks.toInt(),
    completedTasks: s.completedTasks.toInt(),
    failedTasks: s.failedTasks.toInt(),
    retriedTasks: s.retriedTasks.toInt(),
  );
}

// ── WASM modül kontrolü ───────────────────────────────────

Future<bool> checkModuleExists({required String hashHex}) =>
    _bridge.checkModuleExists(hashHex: hashHex);

// ── Task yeniden gönderme ─────────────────────────────────

Future<String> resubmitTask({required String taskId}) =>
    _bridge.resubmitTask(taskId: taskId);

// ── Task iptal ────────────────────────────────────────────

/// `true`: iptal edildi · `false`: task zaten bitmişti.
Future<bool> cancelTask({required String taskId}) =>
    _bridge.cancelTask(taskId: taskId);

// ── Agent script kaydı (WASM → agent aracı) ───────────────

/// Yüklenmiş bir WASM modülünü agent'ların çağırabileceği isimli araç olarak
/// kaydeder. Çalışması için agent'ta `wasm_execution` yetkisi gerekir.
Future<void> registerAgentScript({
  required String name,
  required String wasmModuleHashHex,
  required String entrypoint,
  required int timeoutMs,
}) async {
  await _bridge.registerAgentScript(
    name: name,
    wasmModuleHashHex: wasmModuleHashHex,
    entrypoint: entrypoint,
    timeoutMs: BigInt.from(timeoutMs), // u64 → BigInt
  );
}

/// Kayıtlı agent script (araç) adları.
Future<List<String>> listAgentScripts() async {
  final list = await _bridge.listAgentScripts();
  return List<String>.from(list);
}

// ── Log izleme ───────────────────────────────────────────

Future<List<LogRecord>> getRecentLogs({required int limit}) async {
  final list = await _bridge.getRecentLogs(limit: limit);
  return list
      .map(
        (e) => LogRecord(
          timestampMs: e.timestampMs.toInt(), // PlatformInt64 → int
          level: e.level,
          taskId: e.taskId,
          message: e.message,
          eventType: e.eventType,
        ),
      )
      .toList();
}

Future<List<LogRecord>> getTaskLogs({
  required String taskId,
  required int limit,
}) async {
  final list = await _bridge.getTaskLogs(taskId: taskId, limit: limit);
  return list
      .map(
        (e) => LogRecord(
          timestampMs: e.timestampMs.toInt(),
          level: e.level,
          taskId: e.taskId,
          message: e.message,
          eventType: e.eventType,
        ),
      )
      .toList();
}

// ── Agent tipleri ─────────────────────────────────────────────

class AgentStartResponse {
  final String executionId;
  final String agentId;
  final String status;

  const AgentStartResponse({
    required this.executionId,
    required this.agentId,
    required this.status,
  });
}

class AgentStatusResponse {
  final String executionId;
  final String agentId;
  final String objective;
  final String status; // running | completed | failed
  final String? error;
  final int startedAt; // ms epoch
  final int? finishedAt;
  final String? pendingApprovalId; // status == pending_approval ise dolu

  const AgentStatusResponse({
    required this.executionId,
    required this.agentId,
    required this.objective,
    required this.status,
    this.error,
    required this.startedAt,
    this.finishedAt,
    this.pendingApprovalId,
  });
}

// ── Workflow tipleri ──────────────────────────────────────────

class WorkflowStepRequest {
  final String id;
  final String name;
  final String kind;
  final String? entrypoint;
  final List<String> dependsOn;
  final bool retryable;

  const WorkflowStepRequest({
    required this.id,
    required this.name,
    required this.kind,
    this.entrypoint,
    this.dependsOn = const [],
    this.retryable = false,
  });
}

class WorkflowStartResponse {
  final String workflowId;
  final String name;
  final String status;

  const WorkflowStartResponse({
    required this.workflowId,
    required this.name,
    required this.status,
  });
}

class WorkflowStatusResponse {
  final String workflowId;
  final String name;
  final String status; // running | completed | failed
  final String? error;
  final int startedAt;
  final int? finishedAt;

  const WorkflowStatusResponse({
    required this.workflowId,
    required this.name,
    required this.status,
    this.error,
    required this.startedAt,
    this.finishedAt,
  });
}

// ── Cluster tipleri ───────────────────────────────────────────

class ClusterNode {
  final String nodeId;
  final String address;
  final bool healthy;
  final List<String> capabilities;
  final double cpuPercent;
  final int memoryMb;
  final int activeExecutions;

  const ClusterNode({
    required this.nodeId,
    required this.address,
    required this.healthy,
    required this.capabilities,
    required this.cpuPercent,
    required this.memoryMb,
    required this.activeExecutions,
  });
}

class ClusterStatusResponse {
  final String health; // Healthy | Degraded | Critical
  final int total;
  final int healthy;
  final bool hasQuorum;
  final String? leader;
  final List<ClusterNode> nodes;

  const ClusterStatusResponse({
    required this.health,
    required this.total,
    required this.healthy,
    required this.hasQuorum,
    this.leader,
    required this.nodes,
  });
}

class NodeRegistrationResponse {
  final String nodeId;
  final String address;
  final String status;

  const NodeRegistrationResponse({
    required this.nodeId,
    required this.address,
    required this.status,
  });
}

// ── Agent fonksiyonları ───────────────────────────────────────

/// `capabilities`: agent'a BAŞLANGIÇTA verilecek yetkiler (B11) —
/// "terminal_execution", "wasm_execution", … (bkz. core/agent_capabilities.dart).
/// Boş = yetkisiz. Rust, bilinmeyen bir ad için hata verir.
Future<AgentStartResponse> startAgent({
  required String objective,
  required int maxSteps,
  required int maxTokens,
  List<String> capabilities = const [],
}) async {
  final r = await _bridge.startAgent(
    objective: objective,
    maxSteps: BigInt.from(maxSteps), // usize → BigInt
    maxTokens: BigInt.from(maxTokens), // usize → BigInt
    capabilities: capabilities,
  );
  return AgentStartResponse(
    executionId: r.executionId,
    agentId: r.agentId,
    status: r.status,
  );
}

Future<AgentStatusResponse> getAgentStatus({
  required String executionId,
}) async {
  final r = await _bridge.getAgentStatus(executionId: executionId);
  return AgentStatusResponse(
    executionId: r.executionId,
    agentId: r.agentId,
    objective: r.objective,
    status: r.status,
    error: r.error,
    startedAt: r.startedAt.toInt(),
    finishedAt: r.finishedAt?.toInt(),
    pendingApprovalId: r.pendingApprovalId,
  );
}

Future<List<AgentStatusResponse>> listAgents({required int limit}) async {
  final list = await _bridge.listAgents(limit: BigInt.from(limit));
  return list
      .map(
        (r) => AgentStatusResponse(
          executionId: r.executionId,
          agentId: r.agentId,
          objective: r.objective,
          status: r.status,
          error: r.error,
          startedAt: r.startedAt.toInt(),
          finishedAt: r.finishedAt?.toInt(),
          pendingApprovalId: r.pendingApprovalId,
        ),
      )
      .toList();
}

// ── Workflow fonksiyonları ─────────────────────────────────────

Future<WorkflowStartResponse> startWorkflow({
  required String name,
  required List<WorkflowStepRequest> steps,
}) async {
  // FRB codegen WorkflowStepRequest'i rest::router'dan aldığı için
  // bridge'in beklediği tip zaten aynı — direkt map edilebilir
  // rest_router.WorkflowStepRequest = FRB'nin codegen'den ürettiği tip
  //
  // NOT: Rust tarafında alan adı `kind` (src/api/rest/router.rs).
  // `#[serde(rename = "type")]` SADECE JSON (REST) serileştirmesini
  // etkiler; Rust struct alanının kendi adını değiştirmez. FRB codegen
  // de Dart tarafına struct alanını birebir `kind` olarak aktarır — yani
  // burada 'type' Dart'ta reserved keyword olduğu için 'type_' üretildiği
  // varsayımı yanlıştı. Üretilen sınıfta 'type_' diye bir parametre yok.
  final bridgeSteps = steps
      .map(
        (s) => rest_router.WorkflowStepRequest(
          id: s.id,
          name: s.name,
          kind: s.kind,
          entrypoint: s.entrypoint,
          dependsOn: s.dependsOn,
          retryable: s.retryable,
        ),
      )
      .toList();

  final r = await _bridge.startWorkflow(name: name, steps: bridgeSteps);
  return WorkflowStartResponse(
    workflowId: r.workflowId,
    name: r.name,
    status: r.status,
  );
}

Future<WorkflowStatusResponse> getWorkflowStatus({
  required String workflowId,
}) async {
  final r = await _bridge.getWorkflowStatus(workflowId: workflowId);
  return WorkflowStatusResponse(
    workflowId: r.workflowId,
    name: r.name,
    status: r.status,
    error: r.error,
    startedAt: r.startedAt.toInt(),
    finishedAt: r.finishedAt?.toInt(),
  );
}

Future<List<WorkflowStatusResponse>> listWorkflows({required int limit}) async {
  final list = await _bridge.listWorkflows(limit: BigInt.from(limit));
  return list
      .map(
        (r) => WorkflowStatusResponse(
          workflowId: r.workflowId,
          name: r.name,
          status: r.status,
          error: r.error,
          startedAt: r.startedAt.toInt(),
          finishedAt: r.finishedAt?.toInt(),
        ),
      )
      .toList();
}

// ── Cluster fonksiyonları ─────────────────────────────────────

Future<ClusterStatusResponse> getClusterStatus() async {
  final r = await _bridge.getClusterStatus();
  return ClusterStatusResponse(
    health: r.health,
    total: r.total.toInt(),
    healthy: r.healthy.toInt(),
    hasQuorum: r.hasQuorum,
    leader: r.leader,
    nodes: r.nodes
        .map(
          (n) => ClusterNode(
            nodeId: n.nodeId,
            address: n.address,
            healthy: n.healthy,
            capabilities: List<String>.from(n.capabilities),
            cpuPercent: n.cpuPercent,
            memoryMb: n.memoryMb.toInt(),
            activeExecutions: n.activeExecutions.toInt(),
          ),
        )
        .toList(),
  );
}

Future<NodeRegistrationResponse> registerNode({
  required String address,
  required List<String> capabilities,
}) async {
  final r = await _bridge.registerNode(
    address: address,
    capabilities: capabilities,
  );
  return NodeRegistrationResponse(
    nodeId: r.nodeId,
    address: r.address,
    status: r.status,
  );
}

// ── AI Provider fonksiyonları ──────────────────────────────────
//
// Kullanıcı Ayarlar ekranında bir provider için API key (Anthropic/
// OpenAI/Gemini) ya da host (Ollama) girip kaydettiğinde çağrılır.
// Birden fazla provider yapılandırılmışsa hangisinin kullanılacağına
// setActiveAiProvider ile kullanıcı karar verir — otomatik fallback yok.

/// Bir AI provider'ı yapılandır ve aktif provider listesine ekle.
///
/// providerId: 'anthropic' | 'openai' | 'gemini' | 'ollama'
/// apiKey:     Anthropic/OpenAI/Gemini için zorunlu, Ollama'da kullanılmaz
/// baseUrl:    sadece Ollama için (örn. 'http://127.0.0.1:11434')
/// model:      opsiyonel — verilmezse provider'ın varsayılan modeli kullanılır
Future<void> configureAiProvider({
  required String providerId,
  String? apiKey,
  String? baseUrl,
  String? model,
}) async {
  await _bridge.configureAiProvider(
    providerId: providerId,
    apiKey: apiKey,
    baseUrl: baseUrl,
    model: model,
  );
}

/// Kayıtlı bir provider'ı kaldır (kullanıcı key'i sildiğinde).
Future<void> removeAiProvider({required String providerId}) async {
  await _bridge.removeAiProvider(providerId: providerId);
}

/// Birden fazla provider yapılandırılmışsa kullanılacak olanı seç.
Future<void> setActiveAiProvider({required String providerId}) async {
  await _bridge.setActiveAiProvider(providerId: providerId);
}

/// Şu an aktif olan provider id'si (hiçbiri aktif değilse null).
Future<String?> getActiveAiProvider() async {
  return _bridge.getActiveAiProvider();
}

/// Yapılandırılmış (kayıtlı) tüm provider id'leri.
Future<List<String>> listAiProviders() async {
  final list = await _bridge.listAiProviders();
  return List<String>.from(list);
}

/// Verilen Ollama sunucusunda yüklü (pull edilmiş) modelleri listele.
/// Ayarlar ekranındaki model dropdown'ını doldurmak için kullanılır.
Future<List<String>> listOllamaModels({required String baseUrl}) async {
  final list = await _bridge.listOllamaModels(baseUrl: baseUrl);
  return List<String>.from(list);
}

/// Kayıtlı bir provider'a küçük bir test isteği gönder, kısa bir
/// çıktı döner. Hata fırlatırsa key/host geçersiz demektir.
Future<String> testAiProvider({required String providerId}) async {
  return _bridge.testAiProvider(providerId: providerId);
}

/// Genel amaçlı, tek seferlik AI sohbet isteği — AKTİF provider üzerinden
/// çalışır. Hangi provider'ın yanıt vereceği kullanıcının Ayarlar'da
/// seçtiği aktif modele bağlıdır.
Future<String> aiChat({
  required String prompt,
  String? systemPrompt,
  int maxTokens = 1024,
}) async {
  return _bridge.aiChat(
    prompt: prompt,
    systemPrompt: systemPrompt,
    maxTokens: BigInt.from(maxTokens), // usize → BigInt
  );
}

// ── Bekleyen onaylar (B5) ────────────────────────────────────
//
// Rust: bridge::api::list_pending_approvals / respond_to_approval.
// SecurityGovernor "RequiresApproval" dediğinde agent duraklar ve burada
// görünür; kullanıcı onaylarsa kalan adımlarla devam eder, reddederse
// execution kalıcı olarak reddedilir. Onaylar uygulama yeniden
// başlatılsa da korunur ve ~60 dk sonra (TTL) otomatik reddedilir.

class PendingApproval {
  final String id;
  final String executionId;
  final String agentId;
  final String objective;
  final String toolName;
  final List<String> arguments;
  final String reason;

  /// Aracın bildirdiği sabit risk: "low" | "medium" | "high" (bilinmiyorsa boş).
  final String risk;
  final int createdAt; // ms epoch

  const PendingApproval({
    required this.id,
    required this.executionId,
    required this.agentId,
    required this.objective,
    required this.toolName,
    required this.arguments,
    required this.reason,
    this.risk = '',
    required this.createdAt,
  });
}

Future<List<PendingApproval>> listPendingApprovals() async {
  final list = await _bridge.listPendingApprovals();
  return list
      .map(
        (r) => PendingApproval(
          id: r.id,
          executionId: r.executionId,
          agentId: r.agentId,
          objective: r.objective,
          toolName: r.toolName,
          arguments: List<String>.from(r.arguments),
          reason: r.reason,
          risk: r.risk,
          createdAt: r.createdAt.toInt(),
        ),
      )
      .toList();
}

Future<void> respondToApproval({
  required String approvalId,
  required bool approved,
}) => _bridge.respondToApproval(approvalId: approvalId, approved: approved);

// ── Denetim kayıtları (Faz 2) ─────────────────────────────────
// Agent'ın ne yaptığının kaydı: güvenlik kararı, onay, çalışma sonucu.

class AuditEvent {
  final String id;
  final String agentId;
  final String executionId;
  final String kindLabel; // governor_decision | tool_invoked | ...
  final String summary; // okunabilir tek satır
  final String detailsJson; // tam, kayıpsız JSON
  final String hash; // zincir hash'i (SHA-256 hex); eski kayıtlarda boş
  final int createdAt; // ms epoch

  const AuditEvent({
    required this.id,
    required this.agentId,
    required this.executionId,
    required this.kindLabel,
    required this.summary,
    required this.detailsJson,
    this.hash = '',
    required this.createdAt,
  });
}

/// Denetim hash zincirinin bütünlük özeti (bellekteki pencere üzerinde).
class AuditChainStatus {
  final bool ok;
  final int verified; // zincir bağı doğrulanan olay
  final int legacy; // zincirden önceki, hash'siz eski kayıt
  final String? brokenEventId; // bozulma varsa ilk bozuk olay
  final int? brokenIndex; // bozulma varsa penceredeki sırası (0 tabanlı)
  final String headHash; // son olayın hash'i; olay yoksa boş

  const AuditChainStatus({
    required this.ok,
    required this.verified,
    required this.legacy,
    this.brokenEventId,
    this.brokenIndex,
    required this.headHash,
  });
}

/// Dışarıda saklanan bir çıpanın (eski zincir başı) zincirdeki durumu.
/// `state`: "invalid" | "found" | "not_found". `not_found` iki nedenden olabilir
/// ve ayırt edilemez: çıpa pencerenin dışına çıkacak kadar eski ya da kayıtlar
/// silinmiş/değiştirilmiş.
class AuditAnchorCheck {
  final String state;
  final int? position; // found: penceredeki sırası (0 tabanlı)
  final int eventsAfter; // found: çıpadan sonra eklenen olay
  final bool chainOk; // found: tüm zincir tutarlı mı
  final int windowEvents; // not_found: penceredeki olay sayısı
  final int? oldestCreatedAt; // not_found: en eski olay (ms epoch)

  const AuditAnchorCheck({
    required this.state,
    this.position,
    this.eventsAfter = 0,
    this.chainOk = false,
    this.windowEvents = 0,
    this.oldestCreatedAt,
  });
}

Future<AuditAnchorCheck> verifyAuditAnchor(String anchor) async {
  final r = await _bridge.verifyAuditAnchor(anchor: anchor);
  return AuditAnchorCheck(
    state: r.state,
    position: r.position,
    eventsAfter: r.eventsAfter,
    chainOk: r.chainOk,
    windowEvents: r.windowEvents,
    oldestCreatedAt: r.oldestCreatedAt?.toInt(),
  );
}

Future<AuditChainStatus> verifyAuditChain() async {
  final r = await _bridge.verifyAuditChain();
  return AuditChainStatus(
    ok: r.ok,
    verified: r.verified,
    legacy: r.legacy,
    brokenEventId: r.brokenEventId,
    brokenIndex: r.brokenIndex,
    headHash: r.headHash,
  );
}

Future<List<AuditEvent>> listAuditEvents({String? executionId}) async {
  final list = await _bridge.listAuditEvents(executionId: executionId);
  return list
      .map(
        (r) => AuditEvent(
          id: r.id,
          agentId: r.agentId,
          executionId: r.executionId,
          kindLabel: r.kindLabel,
          summary: r.summary,
          detailsJson: r.detailsJson,
          hash: r.hash,
          createdAt: r.createdAt.toInt(),
        ),
      )
      .toList();
}

// ── Kullanıcı terminali (Faz 2) ───────────────────────────────
// Kullanıcının yazdığı tek satır komut, agent'larla aynı politika
// motorundan geçer. İki aşama: önce karar, sonra (gerekirse onayla) çalıştır.

class TerminalCheck {
  final String verdict; // allow | ask | deny
  final String reason; // ask/deny için gerekçe
  final List<String> argv; // ayrıştırılmış komut
  const TerminalCheck({
    required this.verdict,
    required this.reason,
    required this.argv,
  });
}

class TerminalRunResult {
  final bool success;
  final String output; // başarıda stdout, başarısızlıkta kod + stderr
  final bool truncated;
  const TerminalRunResult({
    required this.success,
    required this.output,
    required this.truncated,
  });
}

/// Çalışma ortamının yetenekleri (terminal kipi, git arka ucu).
/// `terminalMode`: "process" (gerçek süreç + PTY) | "embedded" (yalnızca
/// uygulama içi komutlar; iOS / Android mağaza sürümü).
class EnvironmentCapabilities {
  final String terminalMode;
  final bool spawnsProcess;
  final bool pty;
  final List<String> builtinCommands;
  final String gitBackend;
  final bool gitWorktrees;
  const EnvironmentCapabilities({
    required this.terminalMode,
    required this.spawnsProcess,
    required this.pty,
    required this.builtinCommands,
    required this.gitBackend,
    required this.gitWorktrees,
  });

  bool get isEmbedded => terminalMode == 'embedded';
}

Future<EnvironmentCapabilities> environmentCapabilities() async {
  final r = await _bridge.environmentCapabilities();
  return EnvironmentCapabilities(
    terminalMode: r.terminalMode,
    spawnsProcess: r.spawnsProcess,
    pty: r.pty,
    builtinCommands: List<String>.from(r.builtinCommands),
    gitBackend: r.gitBackend,
    gitWorktrees: r.gitWorktrees,
  );
}

Future<TerminalCheck> terminalCheckCommand(String commandLine) async {
  final r = await _bridge.terminalCheckCommand(commandLine: commandLine);
  return TerminalCheck(
    verdict: r.verdict,
    reason: r.reason,
    argv: List<String>.from(r.argv),
  );
}

Future<TerminalRunResult> terminalRunCommand({
  required String commandLine,
  required bool confirmed,
}) async {
  final r = await _bridge.terminalRunCommand(
    commandLine: commandLine,
    confirmed: confirmed,
  );
  return TerminalRunResult(
    success: r.success,
    output: r.output,
    truncated: r.truncated,
  );
}

// ── Etkileşimli shell (yalnız masaüstü; mobilde Rust hata döner) ─────
// Rust `u64` oturum kimliği Dart'ta BigInt'tir; ekranlar `int` görür.

/// Shell oturumu açar. `confirmed` false ise Rust REDDEDER.
Future<int> terminalShellOpen({required bool confirmed}) async {
  final id = await _bridge.terminalShellOpen(confirmed: confirmed);
  return id.toInt();
}

/// Açık shell oturumunda TEK satır çalıştırır (politika Rust'ta uygulanır).
Future<TerminalRunResult> terminalShellRun({
  required int sessionId,
  required String commandLine,
  required bool confirmed,
}) async {
  final r = await _bridge.terminalShellRun(
    sessionId: BigInt.from(sessionId),
    commandLine: commandLine,
    confirmed: confirmed,
  );
  return TerminalRunResult(
    success: r.success,
    output: r.output,
    truncated: r.truncated,
  );
}

Future<void> terminalShellClose(int sessionId) =>
    _bridge.terminalShellClose(sessionId: BigInt.from(sessionId));

// ── Dosyalar ekranı (workspace) ───────────────────────────────
// Kullanıcının kendi dosya işlemleri. Workspace dışına çıkılamaz, .git
// değiştirilemez. Hatalar kullanıcıya gösterilecek Türkçe metindir;
// sürüm çakışması "conflict:" ile başlar (bkz. core/files_format.dart).

class WsItem {
  final String path; // workspace köküne göre ("belge/a.txt")
  final String name;
  final bool isDir;
  final int size; // bayt (klasör için 0)
  final bool hidden;
  const WsItem({
    required this.path,
    required this.name,
    required this.isDir,
    required this.size,
    required this.hidden,
  });
}

class WsFile {
  final String path;
  final String content;
  final int size;
  final String version; // kaydederken geri verilir (çakışma denetimi)
  final bool readonly;
  const WsFile({
    required this.path,
    required this.content,
    required this.size,
    required this.version,
    required this.readonly,
  });
}

WsFile _toWsFile(dynamic r) => WsFile(
  path: r.path as String,
  content: r.content as String,
  size: (r.size as dynamic).toInt() as int,
  version: r.version as String,
  readonly: r.readonly as bool,
);

Future<String> workspaceFilesRoot() => _bridge.workspaceFilesRoot();

Future<List<WsItem>> workspaceListDir(
  String dir, {
  bool includeHidden = false,
}) async {
  final items = await _bridge.workspaceListDir(
    dir: dir,
    includeHidden: includeHidden,
  );
  return [
    for (final i in items)
      WsItem(
        path: i.path,
        name: i.name,
        isDir: i.isDir,
        size: (i.size as dynamic).toInt() as int,
        hidden: i.hidden,
      ),
  ];
}

Future<WsFile> workspaceReadText(String path) async =>
    _toWsFile(await _bridge.workspaceReadText(path: path));

Future<WsFile> workspaceWriteText(
  String path,
  String content, {
  String? expectedVersion,
}) async => _toWsFile(
  await _bridge.workspaceWriteText(
    path: path,
    content: content,
    expectedVersion: expectedVersion,
  ),
);

Future<void> workspaceCreateEntry(String path, {required bool isDir}) =>
    _bridge.workspaceCreateEntry(path: path, isDir: isDir);

Future<void> workspaceRenameEntry(String from, String to) =>
    _bridge.workspaceRenameEntry(from: from, to: to);

Future<void> workspaceDeleteEntry(String path) =>
    _bridge.workspaceDeleteEntry(path: path);

Future<String> workspaceImportFile({
  required String sourcePath,
  required String destDir,
  required String fileName,
}) => _bridge.workspaceImportFile(
  sourcePath: sourcePath,
  destDir: destDir,
  fileName: fileName,
);

// ── Workspace search / watch / git ───────────────────────────
// Adapter layer (same pattern as workspaceListDir).
// Requires: flutter_rust_bridge_codegen generate after Rust bridge/api.rs symbols.

class WorkspaceSearchHitDto {
  final String path;
  final int line;
  final int column;
  final String preview;
  const WorkspaceSearchHitDto({
    required this.path,
    required this.line,
    required this.column,
    required this.preview,
  });
}

class WorkspaceWatchHitDto {
  final String kind;
  final String path;
  final String? oldPath;
  const WorkspaceWatchHitDto({
    required this.kind,
    required this.path,
    this.oldPath,
  });
}

class GitStatusItemDto {
  final String path;
  final String kind;
  final bool staged;
  final bool worktree;
  const GitStatusItemDto({
    required this.path,
    required this.kind,
    required this.staged,
    required this.worktree,
  });
}

class GitStatusDto {
  final String? branch;
  final int ahead;
  final int behind;
  final bool isGitRepo;
  final List<GitStatusItemDto> entries;
  const GitStatusDto({
    this.branch,
    required this.ahead,
    required this.behind,
    required this.isGitRepo,
    required this.entries,
  });
}

class GitDiffHunkDto {
  final String header;
  final List<String> lines;
  const GitDiffHunkDto({required this.header, required this.lines});
}

class GitDiffFileDto {
  final String path;
  final String? oldPath;
  final String status;
  final List<GitDiffHunkDto> hunks;
  const GitDiffFileDto({
    required this.path,
    this.oldPath,
    required this.status,
    required this.hunks,
  });
}

class GitDiffDto {
  final bool staged;
  final List<GitDiffFileDto> files;
  const GitDiffDto({required this.staged, required this.files});
}

Future<List<WorkspaceSearchHitDto>> workspaceSearch({
  required String query,
  bool caseSensitive = false,
  int maxResults = 200,
  bool regex = false,
}) async {
  final list = await _bridge.workspaceSearch(
    query: query,
    caseSensitive: caseSensitive,
    maxResults: BigInt.from(maxResults),
    regex: regex,
  );
  return [
    for (final m in list)
      WorkspaceSearchHitDto(
        path: m.path as String,
        line: (m.line as dynamic).toInt() as int,
        column: (m.column as dynamic).toInt() as int,
        preview: m.preview as String,
      ),
  ];
}

Future<void> workspaceWatchStart() => _bridge.workspaceWatchStart();

Future<List<WorkspaceWatchHitDto>> workspaceWatchDrain({
  int maxEvents = 64,
}) async {
  final list = await _bridge.workspaceWatchDrain(
    maxEvents: BigInt.from(maxEvents),
  );
  return [
    for (final e in list)
      WorkspaceWatchHitDto(
        kind: e.kind as String,
        path: e.path as String,
        oldPath: e.oldPath as String?,
      ),
  ];
}

Future<GitStatusDto> workspaceGitStatus() async {
  final r = await _bridge.workspaceGitStatus();
  return GitStatusDto(
    branch: r.branch as String?,
    ahead: (r.ahead as dynamic).toInt() as int,
    behind: (r.behind as dynamic).toInt() as int,
    isGitRepo: r.isGitRepo as bool,
    entries: [
      for (final e in (r.entries as List))
        GitStatusItemDto(
          path: e.path as String,
          kind: e.kind as String,
          staged: e.staged as bool,
          worktree: e.worktree as bool,
        ),
    ],
  );
}

Future<GitDiffDto> workspaceGitDiff({bool staged = false, String? path}) async {
  final r = await _bridge.workspaceGitDiff(staged: staged, path: path);
  return GitDiffDto(
    staged: r.staged as bool,
    files: [
      for (final f in (r.files as List))
        GitDiffFileDto(
          path: f.path as String,
          oldPath: f.oldPath as String?,
          status: f.status as String,
          hunks: [
            for (final h in (f.hunks as List))
              GitDiffHunkDto(
                header: h.header as String,
                lines: List<String>.from(h.lines as List),
              ),
          ],
        ),
    ],
  );
}

// ── Agent değişiklik günlüğü (Faz 3e) ─────────────────────────

class AgentChangeDto {
  final int seq;
  final int tsMs;
  final String tool;
  final String path;

  /// created | modified | deleted | renamed
  final String kind;
  final String? fromPath;
  final String? before;
  final String? after;
  final bool clipped;
  final bool reverted;
  final bool revertible;
  const AgentChangeDto({
    required this.seq,
    required this.tsMs,
    required this.tool,
    required this.path,
    required this.kind,
    this.fromPath,
    this.before,
    this.after,
    required this.clipped,
    required this.reverted,
    required this.revertible,
  });
}

Future<List<AgentChangeDto>> agentChanges({
  String? path,
  int limit = 50,
}) async {
  final list = await _bridge.agentChanges(
    path: path,
    limit: BigInt.from(limit),
  );
  return [
    for (final c in (list as List))
      AgentChangeDto(
        seq: (c.seq as dynamic).toInt() as int,
        tsMs: (c.tsMs as dynamic).toInt() as int,
        tool: c.tool as String,
        path: c.path as String,
        kind: c.kind as String,
        fromPath: c.fromPath as String?,
        before: c.before as String?,
        after: c.after as String?,
        clipped: c.clipped as bool,
        reverted: c.reverted as bool,
        revertible: c.revertible as bool,
      ),
  ];
}

Future<void> agentRevertChange(int seq) =>
    _bridge.agentRevertChange(seq: BigInt.from(seq));

// ── Problems (Faz 5) ──────────────────────────────────────────

class ProblemDto {
  final String path;
  final int line;
  final int column;
  final int endLine;
  final int endColumn;

  /// error | warning | info | hint
  final String severity;
  final String message;
  final String? source;
  final String? code;
  const ProblemDto({
    required this.path,
    required this.line,
    required this.column,
    required this.endLine,
    required this.endColumn,
    required this.severity,
    required this.message,
    this.source,
    this.code,
  });
}

Future<List<ProblemDto>> workspaceProblems(String path) async {
  final list = await _bridge.workspaceProblems(path: path);
  return [
    for (final p in (list as List))
      ProblemDto(
        path: p.path as String,
        line: (p.line as dynamic).toInt() as int,
        column: (p.column as dynamic).toInt() as int,
        endLine: (p.endLine as dynamic).toInt() as int,
        endColumn: (p.endColumn as dynamic).toInt() as int,
        severity: p.severity as String,
        message: p.message as String,
        source: p.source as String?,
        code: p.code as String?,
      ),
  ];
}

Future<List<ProblemDto>> workspaceProblemsText(
  String path,
  String content,
) async {
  final list = await _bridge.workspaceProblemsText(
    path: path,
    content: content,
  );
  return [
    for (final p in (list as List))
      ProblemDto(
        path: p.path as String,
        line: (p.line as dynamic).toInt() as int,
        column: (p.column as dynamic).toInt() as int,
        endLine: (p.endLine as dynamic).toInt() as int,
        endColumn: (p.endColumn as dynamic).toInt() as int,
        severity: p.severity as String,
        message: p.message as String,
        source: p.source as String?,
        code: p.code as String?,
      ),
  ];
}

// ── Niyet önizlemesi (Faz 3f) ─────────────────────────────────

class IntentPreviewDto {
  final String kind;
  final String risk;
  final List<String> goals;
  final List<String> constraints;
  final String? question;
  const IntentPreviewDto({
    required this.kind,
    required this.risk,
    required this.goals,
    required this.constraints,
    this.question,
  });
}

Future<IntentPreviewDto?> intentPreview(String objective) async {
  final r = await _bridge.intentPreview(objective: objective);
  if (r == null) return null;
  return IntentPreviewDto(
    kind: r.kind as String,
    risk: r.risk as String,
    goals: [for (final g in (r.goals as List)) g as String],
    constraints: [for (final c in (r.constraints as List)) c as String],
    question: r.question as String?,
  );
}

Future<void> workspaceGitStage(String path) =>
    _bridge.workspaceGitStage(path: path);

Future<void> workspaceGitUnstage(String path) =>
    _bridge.workspaceGitUnstage(path: path);

Future<void> workspaceGitCommit(String message) =>
    _bridge.workspaceGitCommit(message: message);

// ── Dil sunucusu kaydı (Faz 5c) ────────────────────────────────

class LspConfigDto {
  final String name;
  final String commandLine;
  final List<String> languages;
  const LspConfigDto({
    required this.name,
    required this.commandLine,
    required this.languages,
  });
}

class LspStartDto {
  final String name;
  final bool ok;
  final String detail;
  const LspStartDto({
    required this.name,
    required this.ok,
    required this.detail,
  });
}

Future<List<LspConfigDto>> lspConfigPreview() async {
  final list = await _bridge.lspConfigPreview();
  return [
    for (final c in (list as List))
      LspConfigDto(
        name: c.name as String,
        commandLine: c.commandLine as String,
        languages: [for (final l in (c.languages as List)) l as String],
      ),
  ];
}

Future<List<LspStartDto>> lspStart() async {
  final list = await _bridge.lspStart();
  return [
    for (final r in (list as List))
      LspStartDto(
        name: r.name as String,
        ok: r.ok as bool,
        detail: r.detail as String,
      ),
  ];
}

Future<void> lspStop() => _bridge.lspStop();

class LspLocationDto {
  final String path;
  final int line;
  final int column;
  const LspLocationDto({
    required this.path,
    required this.line,
    required this.column,
  });
}

class LspCompletionDto {
  final String label;
  final String? detail;
  final String? insertText;
  const LspCompletionDto({required this.label, this.detail, this.insertText});
}

Future<String?> lspHover(String path, String content, int line, int column) =>
    _bridge.lspHover(path: path, content: content, line: line, column: column);

Future<List<LspLocationDto>> lspDefinition(
  String path,
  String content,
  int line,
  int column,
) async {
  final list = await _bridge.lspDefinition(
    path: path,
    content: content,
    line: line,
    column: column,
  );
  return [
    for (final l in (list as List))
      LspLocationDto(
        path: l.path as String,
        line: (l.line as dynamic).toInt() as int,
        column: (l.column as dynamic).toInt() as int,
      ),
  ];
}

Future<List<LspCompletionDto>> lspCompletion(
  String path,
  String content,
  int line,
  int column,
) async {
  final list = await _bridge.lspCompletion(
    path: path,
    content: content,
    line: line,
    column: column,
  );
  return [
    for (final c in (list as List))
      LspCompletionDto(
        label: c.label as String,
        detail: c.detail as String?,
        insertText: c.insertText as String?,
      ),
  ];
}
