// ============================================================
// flutter_app/lib/api/aetheros_api.dart
//
// Rust bridge üzerindeki tüm Dart çağrılarını tek yerde toplar.
// Ekranlar doğrudan frb_generated'ı değil, bu sınıfı çağırır.
//
// KULLANIM (herhangi bir ekranda):
//   final taskId = await AetherApi.submitTask(...);
//   final status = await AetherApi.getTaskStatus(taskId);
//   final metrics = await AetherApi.getMetrics();
// ============================================================

import 'package:aetheros_app/src/rust/api/aetheros.dart' as rust;

class AetherApi {
  AetherApi._();

  // ── Runtime ───────────────────────────────────────────

  static Future<bool> isReady() async {
    return rust.isRuntimeReady();
  }

  static Future<rust.RuntimeInfo> getRuntimeInfo() async {
    return rust.getRuntimeInfo();
  }

  // ── Task yönetimi ──────────────────────────────────────

  /// Task gönder. Başarılıysa task_id döner.
  static Future<String> submitTask({
    required String entrypoint,
    String wasmModuleHash = '',
    String priority = 'normal',
    int timeoutMs = 30000,
    int maxRetries = 3,
  }) async {
    return rust.submitTask(
      request: rust.TaskRequest(
        wasmModuleHash: wasmModuleHash,
        entrypoint: entrypoint,
        priority: priority,
        timeoutMs: timeoutMs,
        maxRetries: maxRetries,
      ),
    );
  }

  /// Task durumunu sorgula.
  static Future<rust.TaskStatusResponse> getTaskStatus(
    String taskId,
  ) async {
    return rust.getTaskStatus(taskId: taskId);
  }

  /// Son N task'ı listele.
  static Future<List<rust.TaskStatusResponse>> listTasks({
    int limit = 50,
  }) async {
    return rust.listTasks(limit: limit);
  }

  // ── Modül yönetimi ─────────────────────────────────────

  /// WASM binary yükle → SHA-256 hash döner.
  static Future<rust.ModuleUploadResponse> uploadWasmModule({
    required List<int> bytes,
  }) async {
    return rust.uploadWasmModule(bytes: bytes);
  }

  /// Eski isim — geriye dönük uyumluluk için korundu.
  static Future<rust.ModuleUploadResponse> uploadModule(
    List<int> bytes,
  ) async {
    return rust.uploadWasmModule(bytes: bytes);
  }

  /// Modülün runtime'da hazır olup olmadığını kontrol et.
  ///
  /// Fix #1 sonrası startup'ta sled'den yüklenir.
  /// Yine de eski oturumdan kalan meta-data'yı doğrulamak için
  /// WasmModuleScreen açılışında her modül için çağrılır.
  static Future<bool> checkModuleExists(String hashHex) async {
    return rust.checkModuleExists(hashHex: hashHex);
  }

  /// WAT (WebAssembly Text Format) kaynak kodunu derle → WASM binary →
  /// ModuleStore'a kaydet. Script editörünün "Derle & Yükle" butonu için.
  ///
  /// Başarı: ModuleUploadResponse { hash, size }
  /// Hata:   WAT sözdizimi hatası mesajı (kullanıcıya gösterilebilir)
  static Future<rust.ModuleUploadResponse> compileWatToWasm({
    required String name,
    required String watSource,
    required String entrypoint,
    int timeoutMs = 30000,
  }) async {
    // NOT: Bu metod FRB codegen'den geçtikten sonra
    // _bridge.compileWatToWasm() çağrısı aktif olacak.
    // Şimdilik adaptör katmanı üzerinden çağrılıyor.
    return rust.compileWatToWasm(
      name:       name,
      watSource:  watSource,
      entrypoint: entrypoint,
      timeoutMs:  timeoutMs,
    );
  }

  /// Mevcut bir task'ı yeni UUID ile yeniden kuyruğa ekle.
  ///
  /// "Yeniden Dene" butonu için — orijinal ayarlar (hash,
  /// entrypoint, priority) korunur, sadece id yenilenir.
  static Future<String> resubmitTask(String taskId) async {
    return rust.resubmitTask(taskId: taskId);
  }

  /// Task'ı iptal et. `true`: iptal edildi · `false`: zaten bitmişti.
  static Future<bool> cancelTask(String taskId) async {
    return rust.cancelTask(taskId: taskId);
  }

  // ── Agent script kaydı ─────────────────────────────────

  /// Yüklü WASM modülünü agent aracı olarak kaydet.
  static Future<void> registerAgentScript({
    required String name,
    required String wasmModuleHashHex,
    required String entrypoint,
    int timeoutMs = 30000,
  }) {
    return rust.registerAgentScript(
      name: name,
      wasmModuleHashHex: wasmModuleHashHex,
      entrypoint: entrypoint,
      timeoutMs: timeoutMs,
    );
  }

  /// Kayıtlı agent script adları.
  static Future<List<String>> listAgentScripts() => rust.listAgentScripts();

  // ── Log izleme ─────────────────────────────────────────

  /// Son `limit` kadar log entry döndür (yeniden eskiye).
  ///
  /// LogScreen 2 saniyede bir bu fonksiyonu polling ile çeker.
  /// limit: 0 → varsayılan 100.
  static Future<List<rust.LogRecord>> getRecentLogs({int limit = 100}) async {
    return rust.getRecentLogs(limit: limit);
  }

  /// Belirli bir task'a ait log entry'leri döndür.
  ///
  /// Task detay modalındaki "Loglar" sekmesi için.
  static Future<List<rust.LogRecord>> getTaskLogs(
    String taskId, {
    int limit = 50,
  }) async {
    return rust.getTaskLogs(taskId: taskId, limit: limit);
  }


  // ── Agent ──────────────────────────────────────────────

  /// Agent başlat → execution_id döner.
  static Future<rust.AgentStartResponse> startAgent({
    required String objective,
    int maxSteps  = 20,
    int maxTokens = 32768,
    List<String> capabilities = const [],
  }) async {
    return rust.startAgent(
      objective: objective,
      maxSteps:  maxSteps,
      maxTokens: maxTokens,
      capabilities: capabilities,
    );
  }

  /// Agent execution durumunu sorgula.
  static Future<rust.AgentStatusResponse> getAgentStatus(
    String executionId,
  ) async {
    return rust.getAgentStatus(executionId: executionId);
  }

  /// Tüm agent execution'larını listele.
  static Future<List<rust.AgentStatusResponse>> listAgents({
    int limit = 50,
  }) async {
    return rust.listAgents(limit: limit);
  }

  // ── Bekleyen onaylar (B5) ─────────────────────────────────

  /// Onay bekleyen (duraklatılmış) çağrılar. Süresi dolanlar Rust
  /// tarafında temizlenir ve listede görünmez.
  static Future<List<rust.PendingApproval>> listPendingApprovals() async {
    return rust.listPendingApprovals();
  }

  /// Bir execution'ın denetim kayıtları (en eski önce). Komut, güvenlik
  /// kararı, onay ve çalışma sonucunu içerir.
  static Future<List<rust.AuditEvent>> listAuditEvents(String executionId) async {
    return rust.listAuditEvents(executionId: executionId);
  }

  /// Terminal/git yetenekleri: arayüz buna göre PTY, worktree vb. eylemleri
  /// gösterir veya gizler (iOS / Android mağaza sürümü "embedded" kipindedir).
  static Future<rust.EnvironmentCapabilities> environmentCapabilities() async {
    return rust.environmentCapabilities();
  }

  /// Kullanıcı terminali: komutu ÇALIŞTIRMADAN politika kararını al.
  static Future<rust.TerminalCheck> terminalCheck(String commandLine) async {
    return rust.terminalCheckCommand(commandLine);
  }

  /// Kullanıcı terminali: komutu çalıştır. `ask` kararında `confirmed: true`
  /// olmadan Rust komutu çalıştırmaz.
  static Future<rust.TerminalRunResult> terminalRun(
    String commandLine, {
    required bool confirmed,
  }) async {
    return rust.terminalRunCommand(
        commandLine: commandLine, confirmed: confirmed);
  }

  /// Etkileşimli shell (masaüstü). `confirmed: true` olmadan Rust açmaz.
  static Future<int> terminalShellOpen({required bool confirmed}) =>
      rust.terminalShellOpen(confirmed: confirmed);

  static Future<rust.TerminalRunResult> terminalShellRun(
    int sessionId,
    String commandLine, {
    required bool confirmed,
  }) =>
      rust.terminalShellRun(
        sessionId: sessionId,
        commandLine: commandLine,
        confirmed: confirmed,
      );

  static Future<void> terminalShellClose(int sessionId) =>
      rust.terminalShellClose(sessionId);

  // ── Dosyalar (workspace) ──────────────────────────────

  static Future<String> workspaceRoot() => rust.workspaceFilesRoot();

  static Future<List<rust.WsItem>> listDir(String dir,
          {bool includeHidden = false}) =>
      rust.workspaceListDir(dir, includeHidden: includeHidden);

  static Future<rust.WsFile> readFile(String path) =>
      rust.workspaceReadText(path);

  static Future<rust.WsFile> writeFile(String path, String content,
          {String? expectedVersion}) =>
      rust.workspaceWriteText(path, content, expectedVersion: expectedVersion);

  static Future<void> createEntry(String path, {required bool isDir}) =>
      rust.workspaceCreateEntry(path, isDir: isDir);

  static Future<void> renameEntry(String from, String to) =>
      rust.workspaceRenameEntry(from, to);

  static Future<void> deleteEntry(String path) =>
      rust.workspaceDeleteEntry(path);

  static Future<String> importFile({
    required String sourcePath,
    required String destDir,
    required String fileName,
  }) =>
      rust.workspaceImportFile(
          sourcePath: sourcePath, destDir: destDir, fileName: fileName);

  /// Tüm execution'ların denetim kayıtları.
  static Future<List<rust.AuditEvent>> listAllAuditEvents() async {
    return rust.listAuditEvents();
  }

  /// Denetim hash zincirinin bütünlüğünü doğrula.
  static Future<rust.AuditChainStatus> verifyAuditChain() async {
    return rust.verifyAuditChain();
  }

  /// Dışarıda saklanan bir zincir başı (çıpa) hâlâ zincirde mi?
  static Future<rust.AuditAnchorCheck> verifyAuditAnchor(String anchor) async {
    return rust.verifyAuditAnchor(anchor);
  }

  /// `approved: true` → çağrı çalışır, agent devam eder.
  /// `approved: false` → execution kalıcı olarak reddedilir.
  static Future<void> respondToApproval({
    required String approvalId,
    required bool approved,
  }) async {
    return rust.respondToApproval(approvalId: approvalId, approved: approved);
  }

  // ── Workflow ────────────────────────────────────────────

  /// Workflow gönder → workflow_id döner.
  static Future<rust.WorkflowStartResponse> startWorkflow({
    required String name,
    List<rust.WorkflowStepRequest> steps = const [],
  }) async {
    return rust.startWorkflow(name: name, steps: steps);
  }

  /// Workflow execution durumunu sorgula.
  static Future<rust.WorkflowStatusResponse> getWorkflowStatus(
    String workflowId,
  ) async {
    return rust.getWorkflowStatus(workflowId: workflowId);
  }

  /// Tüm workflow execution'larını listele.
  static Future<List<rust.WorkflowStatusResponse>> listWorkflows({
    int limit = 50,
  }) async {
    return rust.listWorkflows(limit: limit);
  }

  // ── Cluster / Remote ─────────────────────────────────

  /// Cluster node listesini getir.
  static Future<rust.ClusterStatusResponse> getClusterStatus() async {
    return rust.getClusterStatus();
  }

  /// Cluster'a yeni node kaydet.
  static Future<rust.NodeRegistrationResponse> registerNode({
    required String address,
    List<String> capabilities = const ['wasm'],
  }) async {
    return rust.registerNode(
      address:      address,
      capabilities: capabilities,
    );
  }

  // ── Metrikler ──────────────────────────────────────────

  static Future<rust.MetricsSnapshot> getMetrics() async {
    return rust.getMetrics();
  }

  // ── Workspace search / watch / git (workspace_core) ────────

  static Future<List<rust.WorkspaceSearchHitDto>> workspaceSearch(
    String query, {
    bool caseSensitive = false,
    int maxResults = 200,
    bool regex = false,
  }) =>
      rust.workspaceSearch(
        query: query,
        caseSensitive: caseSensitive,
        maxResults: maxResults,
        regex: regex,
      );

  static Future<void> workspaceWatchStart() => rust.workspaceWatchStart();

  static Future<List<rust.WorkspaceWatchHitDto>> workspaceWatchDrain(
          {int maxEvents = 64}) =>
      rust.workspaceWatchDrain(maxEvents: maxEvents);

  static Future<rust.GitStatusDto> gitStatus() => rust.workspaceGitStatus();

  static Future<rust.GitDiffDto> gitDiff({bool staged = false, String? path}) =>
      rust.workspaceGitDiff(staged: staged, path: path);

  static Future<void> gitStage(String path) => rust.workspaceGitStage(path);

  static Future<void> gitUnstage(String path) => rust.workspaceGitUnstage(path);

  static Future<void> gitCommit(String message) =>
      rust.workspaceGitCommit(message);

  // ── Agent değişiklik günlüğü ───────────────────────────
  static Future<List<rust.AgentChangeDto>> agentChanges(
          {String? path, int limit = 50}) =>
      rust.agentChanges(path: path, limit: limit);

  static Future<void> agentRevertChange(int seq) =>
      rust.agentRevertChange(seq);

  // ── Problems ───────────────────────────────────────────
  static Future<List<rust.ProblemDto>> workspaceProblems(String path) =>
      rust.workspaceProblems(path);

  static Future<List<rust.ProblemDto>> workspaceProblemsText(
          String path, String content) =>
      rust.workspaceProblemsText(path, content);

  // ── Dil sunucusu kaydı ─────────────────────────────────
  static Future<List<rust.LspConfigDto>> lspConfigPreview() =>
      rust.lspConfigPreview();

  static Future<List<rust.LspStartDto>> lspStart() => rust.lspStart();

  static Future<void> lspStop() => rust.lspStop();

  static Future<String?> lspHover(
          String path, String content, int line, int column) =>
      rust.lspHover(path, content, line, column);

  static Future<List<rust.LspLocationDto>> lspDefinition(
          String path, String content, int line, int column) =>
      rust.lspDefinition(path, content, line, column);

  static Future<List<rust.LspCompletionDto>> lspCompletion(
          String path, String content, int line, int column) =>
      rust.lspCompletion(path, content, line, column);

  // ── Niyet önizlemesi ───────────────────────────────────
  static Future<rust.IntentPreviewDto?> intentPreview(String objective) =>
      rust.intentPreview(objective);
}
